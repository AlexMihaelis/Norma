using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Norma.Api.Features.Auth.Email;

namespace Norma.Api.Tests.Auth;

/// <summary>
/// Подтверждение почты при регистрации: код из письма, его срок и попытки,
/// лимит повторной отправки и билет на создание аккаунта.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class RegistrationTests
{
    private const string Email = "miha@example.com";
    private const string Password = "correct-horse-battery-1";

    private readonly PostgresFixture database;
    private readonly CapturingEmailSender sender = new();

    public RegistrationTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Register_without_ticket_is_rejected()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        using var empty = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/register",
            new { ticket = "", password = Password, passwordConfirm = Password });

        Assert.Equal(HttpStatusCode.BadRequest, empty.StatusCode);

        using var invented = await RegisterTicketAsync(app, "not-a-real-ticket", Password);

        Assert.Equal(HttpStatusCode.BadRequest, invented.StatusCode);
    }

    [Fact]
    public async Task Code_from_another_email_is_rejected()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        using var request = await RegistrationFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, request.StatusCode);

        using var verify = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/register/verify",
            new { email = "other@example.com", code = sender.CodeFor(Email) });

        Assert.Equal(HttpStatusCode.BadRequest, verify.StatusCode);
    }

    [Fact]
    public async Task Expired_code_is_rejected()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        using var request = await RegistrationFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, request.StatusCode);

        clock.Advance(TimeSpan.FromMinutes(11));

        using var verify = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/register/verify",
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

        using var request = await RegistrationFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, request.StatusCode);

        var code = sender.CodeFor(Email);

        // Код всегда из диапазона 100000-999999, поэтому «000000» не совпадёт.
        using var first = await VerifyAsync(app, "000000");

        Assert.Equal(HttpStatusCode.BadRequest, first.StatusCode);
        Assert.Contains("Осталось попыток: 4", await first.Content.ReadAsStringAsync(), StringComparison.Ordinal);

        for (var attempt = 0; attempt < 4; attempt++)
        {
            using var wrong = await VerifyAsync(app, "000000");
            Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);
        }

        using var correct = await VerifyAsync(app, code);

        Assert.Equal(HttpStatusCode.BadRequest, correct.StatusCode);
        Assert.Contains("Попытки закончились", await correct.Content.ReadAsStringAsync(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Resend_is_limited_and_replaces_code()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        using var first = await RegistrationFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, first.StatusCode);

        var firstCode = sender.CodeFor(Email);

        using var tooSoon = await RegistrationFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.TooManyRequests, tooSoon.StatusCode);
        Assert.NotNull(tooSoon.Headers.RetryAfter);

        clock.Advance(TimeSpan.FromMinutes(3));

        using var second = await RegistrationFlow.RequestCodeAsync(app, Email);
        Assert.Equal(HttpStatusCode.NoContent, second.StatusCode);
        Assert.Equal(2, sender.Attempts);

        using var replaced = await VerifyAsync(app, firstCode);
        Assert.Equal(HttpStatusCode.BadRequest, replaced.StatusCode);

        var ticket = await RegistrationFlow.VerifyAsync(app, Email, sender.CodeFor(Email));

        Assert.False(string.IsNullOrWhiteSpace(ticket));
    }

    [Fact]
    public async Task Ticket_is_single_use()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        var ticket = await RegistrationFlow.ConfirmAsync(app, sender, Email);

        using var first = await RegisterTicketAsync(app, ticket, Password);
        Assert.Equal(HttpStatusCode.Created, first.StatusCode);

        using var replay = await RegisterTicketAsync(app, ticket, Password);

        Assert.Equal(HttpStatusCode.BadRequest, replay.StatusCode);
    }

    [Fact]
    public async Task Ticket_expires()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        var ticket = await RegistrationFlow.ConfirmAsync(app, sender, Email);

        clock.Advance(TimeSpan.FromMinutes(16));

        using var response = await RegisterTicketAsync(app, ticket, Password);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains("устарело", await response.Content.ReadAsStringAsync(), StringComparison.Ordinal);
    }

    [Fact]
    public async Task Weak_password_does_not_create_account()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        var ticket = await RegistrationFlow.ConfirmAsync(app, sender, Email);

        // В «password» нет цифры - правила пароля не пропускают.
        using var response = await RegisterTicketAsync(app, ticket, "password");

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);

        using var login = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/login",
            new { email = Email, password = "password" });

        Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
    }

    [Fact]
    public async Task Send_failure_clears_request_so_retry_is_immediate()
    {
        var connectionString = await MigrateAsync();
        var clock = new TestClock();
        await using var app = await StartApiAsync(connectionString, clock);

        sender.Failure = new InvalidOperationException("SMTP недоступен");

        using var failed = await RegistrationFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.BadGateway, failed.StatusCode);

        // Заявку убрали, поэтому повтор не упирается в трёхминутный лимит.
        sender.Failure = null;

        using var retry = await RegistrationFlow.RequestCodeAsync(app, Email);

        Assert.Equal(HttpStatusCode.NoContent, retry.StatusCode);
    }

    private static Task<HttpResponseMessage> RegisterTicketAsync(
        ApiApp app,
        string ticket,
        string password) =>
        app.Client.PostAsJsonAsync(
            "/api/v1/auth/register",
            new { ticket, password, passwordConfirm = password });

    private static Task<HttpResponseMessage> VerifyAsync(ApiApp app, string code) =>
        app.Client.PostAsJsonAsync(
            "/api/v1/auth/register/verify",
            new { email = Email, code });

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
