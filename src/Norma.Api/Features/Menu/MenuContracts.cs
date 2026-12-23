using Norma.Api.Features.Foods;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Запрос генерации меню: на сколько дней, какие аллергены исключить, какие
/// приемы нужны и seed для пересборки. Без <c>Meals</c> берутся все шесть.
/// </summary>
public sealed record GenerateMenuRequest(
    int? Days,
    IReadOnlyList<string>? Allergens,
    int? Seed = null,
    IReadOnlyList<string>? Meals = null);

/// <summary>Одно блюдо своего меню: прием, тип (рецепт или продукт) и id источника.</summary>
public sealed record CustomMenuMealRequest(string? Meal, string? Kind, Guid? SourceId);

/// <summary>День своего меню.</summary>
public sealed record CustomMenuDayRequest(int? DayNumber, IReadOnlyList<CustomMenuMealRequest>? Meals);

/// <summary>Своё меню: дни и выбранные блюда.</summary>
public sealed record CustomMenuRequest(int? Days, IReadOnlyList<CustomMenuDayRequest>? Plan);

/// <summary>Справочник продуктов для ручного меню.</summary>
public sealed record MenuFoodListResponse(IReadOnlyList<FoodSummary> Items);

/// <summary>Блюдо в дне меню.</summary>
public sealed record MenuMealResponse(
    string Meal,
    string RecipeId,
    string RecipeName,
    double Grams,
    double Kcal,
    double ProteinG,
    double FatG,
    double CarbsG,
    string Unit);

/// <summary>День меню с итогами по КБЖУ.</summary>
public sealed record MenuDayResponse(
    int DayNumber,
    IReadOnlyList<MenuMealResponse> Meals,
    double Kcal,
    double ProteinG,
    double FatG,
    double CarbsG);

/// <summary>Строка списка покупок.</summary>
public sealed record MenuShoppingItemResponse(string FoodId, string Name, double Grams, string Unit);

/// <summary>Готовое меню дня или недели.</summary>
public sealed record MenuResponse(
    bool FitsCorridor,
    bool MeetsVariety,
    string? Message,
    IReadOnlyList<MenuDayResponse> Days,
    IReadOnlyList<MenuShoppingItemResponse> ShoppingList,
    double AverageKcal,
    double AverageProteinG,
    double AverageFatG,
    double AverageCarbsG,
    int DistinctRecipes,
    int VarietyTarget);

/// <summary>Поддерживаемый аллерген для чекбоксов на экране меню.</summary>
public sealed record MenuAllergenResponse(string Code, string Title);

/// <summary>Список аллергенов.</summary>
public sealed record MenuAllergenListResponse(IReadOnlyList<MenuAllergenResponse> Items);

/// <summary>Тело сохранения меню: снимок дней, которые сейчас видит пользователь.</summary>
public sealed record SaveMenuRequest(IReadOnlyList<MenuDayResponse>? Days);

/// <summary>Зафиксированный прием: все блюда приема совпали с дневником.</summary>
public sealed record MenuFixedMealResponse(int DayNumber, string Meal, bool Fixed);

/// <summary>Прогресс по меню: сколько блюд уже попало в дневник.</summary>
public sealed record MenuProgressResponse(
    int Percent,
    int MatchedItems,
    int TotalItems,
    IReadOnlyList<MenuFixedMealResponse> Meals);

/// <summary>Сохранённое меню целиком: дни, автор и прогресс.</summary>
public sealed record SavedMenuResponse(
    Guid Id,
    string Title,
    DateOnly StartDate,
    int DaysCount,
    IReadOnlyList<MenuDayResponse> Days,
    bool IsOwn,
    string? AuthorName,
    bool HasShareLink,
    MenuProgressResponse Progress);

/// <summary>Строка истории меню.</summary>
public sealed record SavedMenuSummary(
    Guid Id,
    string Title,
    DateOnly StartDate,
    int DaysCount,
    double AverageKcal,
    bool HasShareLink,
    DateTimeOffset CreatedAt);

/// <summary>История меню пользователя.</summary>
public sealed record SavedMenuListResponse(IReadOnlyList<SavedMenuSummary> Items);

/// <summary>Ответ на выдачу ссылки меню.</summary>
public sealed record MenuShareResponse(string Token);

/// <summary>
/// Предварительный прогресс: дни меню, которого еще нет в истории. Без StartDate
/// первый день считается сегодняшним, как при сохранении.
/// </summary>
public sealed record MenuProgressRequest(
    IReadOnlyList<MenuDayResponse>? Days,
    DateOnly? StartDate = null);

/// <summary>Блюдо при фиксации: id источника и граммовка (по умолчанию из меню).</summary>
public sealed record FixMenuMealItemRequest(Guid? SourceId, double? Grams);

/// <summary>Прием при фиксации целого дня: тип приема и его блюда.</summary>
public sealed record FixMenuDayMealRequest(
    string? Meal,
    IReadOnlyList<FixMenuMealItemRequest>? Items);

/// <summary>
/// Фиксация целого дня (рациона) меню в дневник. Если Meals не передан, блюда
/// и граммовки берутся из меню; если передан - из запроса.
/// </summary>
public sealed record FixMenuDayRequest(
    int? DayNumber,
    IReadOnlyList<FixMenuDayMealRequest>? Meals = null);

/// <summary>Фиксация приема меню в дневник.</summary>
public sealed record FixMenuMealRequest(
    int? DayNumber,
    string? Meal,
    IReadOnlyList<FixMenuMealItemRequest>? Items);

