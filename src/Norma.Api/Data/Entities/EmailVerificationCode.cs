namespace Norma.Api.Data.Entities;

/// <summary>
/// Заявка на регистрацию: подтверждённый кодом email и короткий билет на
/// создание аккаунта. Пока код не подтверждён, пользователя в <c>users</c> нет -
/// это избавляет от неподтверждённых аккаунтов и от флага «email подтверждён».
/// </summary>
public sealed class EmailVerificationCode
{
    public Guid Id { get; set; }

    /// <summary>Email в нижнем регистре, как хранится у пользователя.</summary>
    public string Email { get; set; } = string.Empty;

    /// <summary>HMAC от шестизначного кода: сам код в базе не лежит.</summary>
    public string CodeHash { get; set; } = string.Empty;

    public DateTimeOffset SentAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    /// <summary>Сколько ошибочных вводов ещё принимаем, прежде чем требовать новый код.</summary>
    public int AttemptsLeft { get; set; }

    /// <summary>Билет на финальный шаг регистрации; пусто, пока код не подтверждён.</summary>
    public string? TicketHash { get; set; }

    public DateTimeOffset? TicketExpiresAt { get; set; }
}
