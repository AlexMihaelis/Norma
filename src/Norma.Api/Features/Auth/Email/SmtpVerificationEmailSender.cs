using System.Net;
using System.Net.Mail;
using System.Text;

namespace Norma.Api.Features.Auth.Email;

/// <summary>
/// Настоящая отправка через SMTP. Для локального стенда подойдёт Mailpit
/// (порт 1025, без авторизации), для боевого - SMTP провайдера с UseSsl.
/// </summary>
public sealed class SmtpVerificationEmailSender(
    EmailOptions options,
    ILogger<SmtpVerificationEmailSender> logger) : IEmailSender
{
    public Task SendVerificationCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken) =>
        SendAsync(
            email,
            "Код подтверждения - Норма",
            $"Код для регистрации в Норме: {code}{Environment.NewLine}{Environment.NewLine}"
            + $"Он действует {validMinutes} минут. Если ты не регистрировалась - просто проигнорируй это письмо.",
            cancellationToken);

    public Task SendPasswordResetCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken) =>
        SendAsync(
            email,
            "Новый пароль - Норма",
            $"Код для смены пароля в Норме: {code}{Environment.NewLine}{Environment.NewLine}"
            + $"Он действует {validMinutes} минут. Если ты не просила сбросить пароль - просто проигнорируй это письмо.",
            cancellationToken);

    private async Task SendAsync(
        string email,
        string subject,
        string body,
        CancellationToken cancellationToken)
    {
        using var message = new MailMessage
        {
            From = new MailAddress(options.From, options.FromName),
            Subject = subject,
            Body = body,
            IsBodyHtml = false,
            BodyEncoding = Encoding.UTF8,
            SubjectEncoding = Encoding.UTF8,
        };

        message.To.Add(email);

        using var client = new SmtpClient(options.Host, options.Port)
        {
            EnableSsl = options.UseSsl,
            Timeout = 10_000,
            DeliveryMethod = SmtpDeliveryMethod.Network,
        };

        if (!string.IsNullOrWhiteSpace(options.User))
        {
            client.UseDefaultCredentials = false;
            client.Credentials = new NetworkCredential(options.User, options.Password);
        }

        await client.SendMailAsync(message, cancellationToken);

        logger.LogInformation("Код подтверждения отправлен на {Email}.", email);
    }
}
