using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Norma.Api.Features.Auth.Email;

namespace Norma.Api.Tests.Auth;

/// <summary>
/// Сброс пароля по коду из письма: заявка, срок и попытки кода, лимит повторной
/// отправки, одноразовый билет и смена пароля. Работают с общим контейнером и
/// чистой базой перед тестом.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class PasswordResetTests
{
    private const string Email = "miha@example.com";
    private const string OldPassword = "correct-horse-battery-1";
    private const string NewPassword = "new-horse-battery-2";

    private readonly PostgresFixture database;
    private readonly CapturingEmailSender sender = new();

    public PasswordResetTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Unknown_email_cannot_request_code()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        using var response = await PasswordResetFlow.RequestCodeAsync(app, "nobody@example.com");

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
        Assert.Contains("не найден", await response.Content.ReadAsStringAsync(), StringComparison.Ordinal);
        Assert.Equal(0, sender.ResetAttempts);
    }

    [Fact]
    public async Task Reset_changes_password_and_old_one_stops_working()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        var ticket = await PasswordResetFlow.ConfirmAsync(app, sender, Email);

        using var reset = await PasswordResetFlow.ResetAsync(app, ticket, NewPassword);

        Assert.Equal(HttpStatusCode.NoContent, reset.StatusCode);

        using var oldLogin = await LoginAsync(app, OldPassword);

        Assert.Equal(HttpStatusCode.Unauthorized, oldLogin.StatusCode);

        using var newLogin = await LoginAsync(app, NewPassword);

        Assert.Equal(HttpStatusCode.OK, newLogin.StatusCode);
    }

    [Fact]
    public async Task Resend_is_limited_and_replaces_code()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        using var first = await PasswordResetFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, first.StatusCode);

        var firstCode = sender.CodeFor(Email);

        using var tooSoon = await PasswordResetFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.TooManyRequests, tooSoon.StatusCode);
        Assert.NotNull(tooSoon.Headers.RetryAfter);

        clock.Advance(TimeSpan.FromMinutes(3));

        using var second = await PasswordResetFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.NoContent, second.StatusCode);
        Assert.Equal(2, sender.ResetAttempts);

        using var replaced = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/password/verify",
            new { email = Email, code = firstCode });

        Assert.Equal(HttpStatusCode.BadRequest, replaced.StatusCode);

        var ticket = await PasswordResetFlow.VerifyAsync(app, Email, sender.CodeFor(Email));

        Assert.False(string.IsNullOrWhiteSpace(ticket));
    }

    [Fact]
    public async Task Expired_code_is_rejected()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        using var request = await PasswordResetFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, request.StatusCode);

        clock.Advance(TimeSpan.FromMinutes(11));

        using var verify = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/password/verify",
            new { email = Email, code = sender.CodeFor(Email) });

        Assert.Equal(HttpStatusCode.BadRequest, verify.StatusCode);
        Assert.Contains("устарел", await verify.Content.ReadAsStringAsync(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Wrong_code_spends_attempts()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        using var request = await PasswordResetFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, request.StatusCode);

        var code = sender.CodeFor(Email);

        for (var attempt = 0; attempt < 5; attempt++)
        {
            using var wrong = await app.Client.PostAsJsonAsync(
                "/api/v1/auth/password/verify",
                new { email = Email, code = "000000" });

            Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);
        }

        using var correct = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/password/verify",
            new { email = Email, code });

        Assert.Equal(HttpStatusCode.BadRequest, correct.StatusCode);
        Assert.Contains("Попытки закончились", await correct.Content.ReadAsStringAsync(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Ticket_is_single_use()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        var ticket = await PasswordResetFlow.ConfirmAsync(app, sender, Email);

        using var first = await PasswordResetFlow.ResetAsync(app, ticket, NewPassword);
        Assert.Equal(HttpStatusCode.NoContent, first.StatusCode);

        using var replay = await PasswordResetFlow.ResetAsync(app, ticket, "another-horse-3");

        Assert.Equal(HttpStatusCode.BadRequest, replay.StatusCode);
    }

    [Fact]
    public async Task Ticket_expires()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        var ticket = await PasswordResetFlow.ConfirmAsync(app, sender, Email);

        clock.Advance(TimeSpan.FromMinutes(16));

        using var response = await PasswordResetFlow.ResetAsync(app, ticket, NewPassword);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains("устарело", await response.Content.ReadAsStringAsync(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Weak_password_does_not_change_password()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        var ticket = await PasswordResetFlow.ConfirmAsync(app, sender, Email);

        // В «password» нет цифры - правила пароля не пропускают.
        using var reset = await PasswordResetFlow.ResetAsync(app, ticket, "password");

        Assert.Equal(HttpStatusCode.BadRequest, reset.StatusCode);

        using var login = await LoginAsync(app, OldPassword);

        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
    }

    [Fact]
    public async Task Send_failure_clears_request_so_retry_is_immediate()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        await RegisterAsync(app);

        sender.Failure = new InvalidOperationException("SMTP недоступен");

        using var failed = await PasswordResetFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.BadGateway, failed.StatusCode);

        // Заявку убрали, поэтому повтор не упирается в трёхминутный лимит.
        sender.Failure = null;

        using var retry = await PasswordResetFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.NoContent, retry.StatusCode);
    }

    private async Task RegisterAsync(ApiApp app)
    {
        using var register = await RegistrationFlow.RegisterAsync(app, sender, Email, OldPassword);

        Assert.Equal(HttpStatusCode.Created, register.StatusCode);
    }

    private static Task<HttpResponseMessage> LoginAsync(ApiApp app, string password) =>
        app.Client.PostAsJsonAsync("/api/v1/auth/login", new { email = Email, password });

    private Task<ApiApp> StartApiAsync(string connectionString, TestClock clock) =>
        ApiApp.StartAsync(builder =>
        {
            builder.Configuration.AddInMemoryCollection(
                new Dictionary<string, string?>
                {
                    ["ConnectionStrings:Norma"] = connectionString,
                });

            builder.Services.AddSingleton<IEmailSender>(sender);
            builder.Services.AddSingleton<TimeProvider>(clock);
        });

    /// <summary>Чистые таблицы и строка подключения: тест не зависит от предыдущего.</summary>
    private async Task<string> MigrateAsync()
    {
        await database.ResetAsync();

        return database.ConnectionString;
    }
}
