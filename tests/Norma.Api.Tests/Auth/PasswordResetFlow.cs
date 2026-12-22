using System.Net;
using System.Net.Http.Json;

namespace Norma.Api.Tests.Auth;

/// <summary>
/// Шаги сброса пароля через HTTP: код на почту, проверка кода, новый пароль.
/// Хелпер держит тесты короткими и не прячет коды ответов там, где они важны.
/// </summary>
internal static class PasswordResetFlow
{
    public static Task<HttpResponseMessage> RequestCodeAsync(ApiApp app, string email) =>
        app.Client.PostAsJsonAsync("/api/v1/auth/password/code", new { email });

    public static async Task<string> VerifyAsync(ApiApp app, string email, string code)
    {
        using var verify = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/password/verify",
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

    /// <summary>Смена пароля по готовому билету; ответ финального шага как есть.</summary>
    public static Task<HttpResponseMessage> ResetAsync(ApiApp app, string ticket, string password) =>
        app.Client.PostAsJsonAsync(
            "/api/v1/auth/password/reset",
            new { ticket, password, passwordConfirm = password });

    public sealed record TicketPayload(string Email, string Ticket);
}
