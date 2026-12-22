namespace Norma.Api.Features.Auth.Email;

/// <summary>
/// Заглушка для разработки: письмо никуда не уходит, код пишется в лог.
/// Так поток регистрации и сброса пароля проходится без SMTP и без чужого ящика.
/// </summary>
public sealed class LoggingVerificationEmailSender(
    ILogger<LoggingVerificationEmailSender> logger) : IEmailSender
{
    public Task SendVerificationCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken)
    {
        logger.LogWarning(
            "Email:Enabled=false - письмо на {Email} не отправлено. Код подтверждения: {Code} (действует {Minutes} мин).",
            email,
            code,
            validMinutes);

        return Task.CompletedTask;
    }

    public Task SendPasswordResetCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken)
    {
        logger.LogWarning(
            "Email:Enabled=false - письмо на {Email} не отправлено. Код сброса пароля: {Code} (действует {Minutes} мин).",
            email,
            code,
            validMinutes);

        return Task.CompletedTask;
    }
}
