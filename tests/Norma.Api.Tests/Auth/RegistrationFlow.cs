using System.Net;
using System.Net.Http.Json;

namespace Norma.Api.Tests.Auth;

/// <summary>
/// Шаги регистрации через HTTP: код на почту, проверка кода, создание пароля.
/// Хелпер держит тесты короткими и не прячет коды ответов там, где они важны.
/// </summary>
internal static class RegistrationFlow
{
    /// <summary>
    /// Пароль по умолчанию для тестов: подходит под политику (8+ символов,
    /// латинские буквы и цифра), поэтому тестам о нём не надо думать.
    /// </summary>
    public const string DefaultPassword = "correct-horse-battery-1";

    public static Task<HttpResponseMessage> RequestCodeAsync(ApiApp app, string email) =>
        app.Client.PostAsJsonAsync("/api/v1/auth/register/code", new { email });

    public static async Task<string> VerifyAsync(ApiApp app, string email, string code)
    {
        using var verify = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/register/verify",
            new { email, code });

        Assert.Equal(HttpStatusCode.OK, verify.StatusCode);

        var payload = await verify.Content.ReadFromJsonAsync<TicketPayload>();

        Assert.NotNull(payload);

        return payload.Ticket;
    }

    /// <summary>Полный путь до билета: код запрошен, письмо прочитано, код подтверждён.</summary>
    public static async Task<string> ConfirmAsync(ApiApp app, CapturingEmailSender sender, string email)
    {
        using var request = await RequestCodeAsync(app, email);

        Assert.Equal(HttpStatusCode.NoContent, request.StatusCode);

        return await VerifyAsync(app, email, sender.CodeFor(email));
    }

    /// <summary>Регистрация целиком; ответ финального шага возвращаем как есть.</summary>
    public static async Task<HttpResponseMessage> RegisterAsync(
        ApiApp app,
        CapturingEmailSender sender,
        string email,
        string password)
    {
        var ticket = await ConfirmAsync(app, sender, email);

        return await app.Client.PostAsJsonAsync(
            "/api/v1/auth/register",
            new { ticket, password, passwordConfirm = password });
    }

    /// <summary>
    /// То же самое почтой приложения: аккаунт появляется только после кода с
    /// email, поэтому «просто зарегистрировать пользователя» - это три запроса.
    /// </summary>
    public static Task<HttpResponseMessage> RegisterAsync(ApiApp app, string email) =>
        RegisterAsync(app, app.EmailSender, email, DefaultPassword);

    public sealed record TicketPayload(string Email, string Ticket);
}
