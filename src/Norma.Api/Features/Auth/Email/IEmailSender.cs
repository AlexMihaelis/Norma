namespace Norma.Api.Features.Auth.Email;

/// <summary>
/// Отправка письма с кодом подтверждения. Интерфейс отдельный, чтобы тесты
/// подменяли отправку и читали код, не поднимая SMTP.
/// </summary>
public interface IEmailSender
{
    Task SendVerificationCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken);

    Task SendPasswordResetCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken);
}
