namespace Norma.Api.Features.Auth.Email;

/// <summary>
/// Настройки исходящей почты. В Development по умолчанию выключены: код пишется
/// в лог, чтобы поток регистрации можно было пройти без SMTP-сервера.
/// </summary>
public sealed record EmailOptions
{
    public const string SectionName = "Email";

    /// <summary>Включает настоящую отправку. В продакшене должен быть включён.</summary>
    public bool Enabled { get; init; }

    public string Host { get; init; } = "localhost";

    /// <summary>Порт Mailpit для локального стенда; у боевых провайдеров обычно 587.</summary>
    public int Port { get; init; } = 1025;

    /// <summary>STARTTLS. Для Mailpit не нужен, для внешнего SMTP почти всегда да.</summary>
    public bool UseSsl { get; init; }

    public string? User { get; init; }

    public string? Password { get; init; }

    public string From { get; init; } = "no-reply@norma.local";

    public string FromName { get; init; } = "Норма";
}
