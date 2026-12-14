using Norma.Core.Menu;

namespace Norma.Api.Features.Menu;

/// <summary>Преобразование результата ядра в ответ API: одна форма для рекомендаций и своего меню.</summary>
internal static class MenuResponseMapper
{
    public static MenuResponse ToResponse(MenuResult result) =>
        new(
            result.FitsCorridor,
            result.MeetsVariety,
            result.Message,
            result.Days
                .Select(day => new MenuDayResponse(
                    day.DayNumber,
                    day.Meals
                        .Select(entry => new MenuMealResponse(
                            entry.Meal.ToString(),
                            entry.Dish.SourceId.ToString(),
                            entry.Dish.Name,
                            Math.Round(entry.Dish.Grams),
                            Math.Round(entry.Dish.Kcal),
                            Math.Round(entry.Dish.ProteinG),
                            Math.Round(entry.Dish.FatG),
                            Math.Round(entry.Dish.CarbsG),
                            entry.Dish.IsLiquid ? "Milliliter" : "Gram"))
                        .ToList(),
                    Math.Round(day.Kcal),
                    Math.Round(day.ProteinG),
                    Math.Round(day.FatG),
                    Math.Round(day.CarbsG)))
                .ToList(),
            result.ShoppingList
                .Select(item => new MenuShoppingItemResponse(
                    item.FoodId.ToString(),
                    item.Name,
                    item.Grams,
                    item.IsLiquid ? "Milliliter" : "Gram"))
                .ToList(),
            Math.Round(result.AverageKcal),
            Math.Round(result.AverageProteinG),
            Math.Round(result.AverageFatG),
            Math.Round(result.AverageCarbsG),
            result.DistinctRecipes,
            result.VarietyTarget);
}
