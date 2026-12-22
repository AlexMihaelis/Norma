using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Norma.Api.Features.Auth.Email;

namespace Norma.Api.Tests.Auth;

/// <summary>
/// Интеграционные тесты аутентификации: регистрация по коду из письма, вход,
/// защищённый эндпоинт. Работают с общим контейнером и чистой базой перед тестом.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class AuthTests
{
    private readonly PostgresFixture database;

    public AuthTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Register_returns_token_and_me_returns_user()
    {
        var connectionString = await MigrateAsync();
        var sender = new CapturingEmailSender();
        await using var app = await StartApiAsync(connectionString, sender);

        using var register = await RegistrationFlow.RegisterAsync(
            app,
            sender,
            "miha@example.com",
            "correct-horse-battery-1");

        Assert.Equal(HttpStatusCode.Created, register.StatusCode);

        var auth = await register.Content.ReadFromJsonAsync<AuthPayload>();

        Assert.NotNull(auth);
        Assert.False(string.IsNullOrWhiteSpace(auth.Token));
        Assert.Equal("miha@example.com", auth.Email);

        using var request = new HttpRequestMessage(HttpMethod.Get, "/api/v1/me");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", auth.Token);

        using var me = await app.Client.SendAsync(request);

        Assert.Equal(HttpStatusCode.OK, me.StatusCode);

        var profile = await me.Content.ReadFromJsonAsync<MePayload>();

        Assert.NotNull(profile);
        Assert.Equal(auth.UserId, profile.UserId);
        Assert.Equal("miha@example.com", profile.Email);
    }

    [Fact]
    public async Task Duplicate_email_cannot_request_code()
    {
        var connectionString = await MigrateAsync();
        var sender = new CapturingEmailSender();
        await using var app = await StartApiAsync(connectionString, sender);

        using var first = await RegistrationFlow.RegisterAsync(
            app,
            sender,
            "miha@example.com",
            "correct-horse-battery-1");

        Assert.Equal(HttpStatusCode.Created, first.StatusCode);

        // Регистр не важен: email нормализуется к нижнему регистру.
        using var second = await RegistrationFlow.RequestCodeAsync(app, "Miha@Example.com");

        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
    }

    [Fact]
    public async Task Login_with_wrong_password_returns_unauthorized()
    {
        var connectionString = await MigrateAsync();
        var sender = new CapturingEmailSender();
        await using var app = await StartApiAsync(connectionString, sender);

        using var register = await RegistrationFlow.RegisterAsync(
            app,
            sender,
            "miha@example.com",
            "correct-horse-battery-1");

        Assert.Equal(HttpStatusCode.Created, register.StatusCode);

        using var login = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/login",
            new { email = "miha@example.com", password = "wrong-password" });

        Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
    }

    [Fact]
    public async Task Login_with_correct_password_returns_token()
    {
        var connectionString = await MigrateAsync();
        var sender = new CapturingEmailSender();
        await using var app = await StartApiAsync(connectionString, sender);

        using var register = await RegistrationFlow.RegisterAsync(
            app,
            sender,
            "miha@example.com",
            "correct-horse-battery-1");

        Assert.Equal(HttpStatusCode.Created, register.StatusCode);

        using var login = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/login",
            new { email = "miha@example.com", password = "correct-horse-battery-1" });

        Assert.Equal(HttpStatusCode.OK, login.StatusCode);

        var auth = await login.Content.ReadFromJsonAsync<AuthPayload>();

        Assert.NotNull(auth);
        Assert.False(string.IsNullOrWhiteSpace(auth.Token));
    }

    [Fact]
    public async Task Me_without_token_returns_unauthorized()
    {
        var connectionString = await MigrateAsync();
        var sender = new CapturingEmailSender();
        await using var app = await StartApiAsync(connectionString, sender);

        using var response = await app.Client.GetAsync("/api/v1/me");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task Register_rejects_short_password()
    {
        var connectionString = await MigrateAsync();
        var sender = new CapturingEmailSender();
        await using var app = await StartApiAsync(connectionString, sender);

        using var response = await RegistrationFlow.RegisterAsync(
            app,
            sender,
            "miha@example.com",
            "short");

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    private static Task<ApiApp> StartApiAsync(string connectionString, CapturingEmailSender sender) =>
        ApiApp.StartAsync(builder =>
        {
            builder.Configuration.AddInMemoryCollection(
                new Dictionary<string, string?>
                {
                    ["ConnectionStrings:Norma"] = connectionString,
                });

            builder.Services.AddSingleton<IEmailSender>(sender);
        });

    /// <summary>Чистые таблицы и строка подключения: тест не зависит от предыдущего.</summary>
    private async Task<string> MigrateAsync()
    {
        await database.ResetAsync();

        return database.ConnectionString;
    }

    private sealed record AuthPayload(Guid UserId, string Email, string Token);

    private sealed record MePayload(Guid UserId, string Email);
}
