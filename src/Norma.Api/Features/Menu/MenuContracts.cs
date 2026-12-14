namespace Norma.Api.Features.Menu;

/// <summary>Запрос генерации меню: на сколько дней и какие аллергены исключить.</summary>
public sealed record GenerateMenuRequest(int? Days, IReadOnlyList<string>? Allergens);

/// <summary>Блюдо в дне меню.</summary>
public sealed record MenuMealResponse(
    string Meal,
    string RecipeId,
    string RecipeName,
    double Grams,
    double Kcal,
    double ProteinG,
    double FatG,
    double CarbsG);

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
