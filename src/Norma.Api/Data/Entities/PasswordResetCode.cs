namespace Norma.Api.Data.Entities;

/// <summary>
/// Заявка на сброс пароля: подтверждённый кодом email и короткий билет на смену
/// пароля. Строка живёт только до смены пароля - после успешного сброса удаляется
/// вместе с билетом, поэтому повторно им не воспользоваться.
/// </summary>
public sealed class PasswordResetCode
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

    /// <summary>Билет на смену пароля; пусто, пока код не подтверждён.</summary>
    public string? TicketHash { get; set; }

    public DateTimeOffset? TicketExpiresAt { get; set; }
}
