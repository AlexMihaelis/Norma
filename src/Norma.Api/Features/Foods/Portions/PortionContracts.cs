namespace Norma.Api.Features.Foods.Portions;

/// <summary>Порция продукта: «яйцо» = 55 г (или мл для жидкостей).</summary>
public sealed record PortionResponse(Guid Id, Guid FoodId, string Name, double Amount);

/// <summary>Список порций продукта у текущего пользователя.</summary>
public sealed record PortionListResponse(IReadOnlyList<PortionResponse> Items);

/// <summary>Новая порция: имя и сколько граммов/миллилитров в ней.</summary>
public sealed record AddPortionRequest(string? Name, double? Amount);
