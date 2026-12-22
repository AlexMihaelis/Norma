using System.Collections.Concurrent;
using Norma.Api.Features.Auth.Email;

namespace Norma.Api.Tests.Auth;

/// <summary>
/// Подменная почта: запоминает код по адресу, чтобы тест мог его ввести.
/// Пишет, сколько раз просили отправить письмо, - так проверяется лимит повторной
/// отправки, - и умеет падать, изображая недоступный SMTP.
/// </summary>
internal sealed class CapturingEmailSender : IEmailSender
{
    private readonly ConcurrentDictionary<string, string> codes = new(StringComparer.Ordinal);

    private int attempts;
    private int resetAttempts;

    public int Attempts => Volatile.Read(ref attempts);

    public int ResetAttempts => Volatile.Read(ref resetAttempts);

    /// <summary>Если задано, отправка падает: проверяем ответ 502 и очистку заявки.</summary>
    public Exception? Failure { get; set; }

    public Task SendVerificationCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken) =>
        Store(ref attempts, email, code);

    public Task SendPasswordResetCodeAsync(
        string email,
        string code,
        int validMinutes,
        CancellationToken cancellationToken) =>
        Store(ref resetAttempts, email, code);

    public string CodeFor(string email) => codes[email.ToLowerInvariant()];

    private Task Store(ref int counter, string email, string code)
    {
        Interlocked.Increment(ref counter);

        if (Failure is not null)
        {
            throw Failure;
        }

        codes[email.ToLowerInvariant()] = code;

        return Task.CompletedTask;
    }
}
