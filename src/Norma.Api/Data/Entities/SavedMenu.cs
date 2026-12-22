namespace Norma.Api.Data.Entities;

/// <summary>
/// Сохранённое меню: снимок дней и блюд на момент сохранения. Хранится целиком,
/// чтобы история не менялась задним числом, если рецепт поправили или удалили.
/// </summary>
public sealed class SavedMenu
{
    public Guid Id { get; set; }

    public Guid UserId { get; set; }

    public string Title { get; set; } = string.Empty;

    /// <summary>Первый день меню; остальные дни идут подряд.</summary>
    public DateOnly StartDate { get; set; }

    public int DaysCount { get; set; }

    /// <summary>Средние калории на день - для списка истории.</summary>
    public double AverageKcal { get; set; }

    /// <summary>Снимок дней меню в JSON: дни, приемы, блюда и граммовки.</summary>
    public string Data { get; set; } = string.Empty;

    /// <summary>Токен ссылки «поделиться»; null, если ссылку не выдавали.</summary>
    public string? ShareToken { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public User? User { get; set; }
}
