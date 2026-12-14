using Norma.Api.Features.Foods;

namespace Norma.Api.Features.Menu;

/// <summary>Запрос генерации меню: на сколько дней, какие аллергены исключить и seed для пересборки.</summary>
public sealed record GenerateMenuRequest(int? Days, IReadOnlyList<string>? Allergens, int? Seed = null);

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
