namespace Norma.Api.Data.Entities;

/// <summary>
/// Порция продукта, заданная пользователем: «яйцо = 55 г», «ломтик = 30 г».
/// Хранится в базовой единице продукта (граммы или миллилитры), поэтому
/// дневник по-прежнему считает КБЖУ от количества.
/// </summary>
public sealed class FoodPortion
{
    public Guid Id { get; set; }

    public Guid UserId { get; set; }

    public Guid FoodId { get; set; }

    public string Name { get; set; } = string.Empty;

    /// <summary>Сколько граммов или миллилитров в одной порции.</summary>
    public double Amount { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public User? User { get; set; }

    public Food? Food { get; set; }
}
