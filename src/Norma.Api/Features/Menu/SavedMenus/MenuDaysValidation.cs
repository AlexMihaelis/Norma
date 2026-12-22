using Norma.Api.Data.Entities;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Проверка дней меню, которые пришли с клиента: их используют и сохранение в
/// историю, и предварительный расчёт прогресса. Ошибки складываются в словарь в
/// формате ValidationProblem - клиент показывает их рядом с полями.
/// </summary>
internal static class MenuDaysValidation
{
    public static Dictionary<string, string[]> Validate(IReadOnlyList<MenuDayResponse>? days)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        if (days is null || days.Count is < 1 or > 7)
        {
            errors["days"] = ["Меню сохраняется на 1-7 дней."];
            return errors;
        }

        var numbers = new HashSet<int>();

        foreach (var day in days)
        {
            if (day.DayNumber < 1 || day.DayNumber > days.Count || !numbers.Add(day.DayNumber))
            {
                errors["days"] = ["Дни меню должны идти с 1 по выбранное количество без повторов."];
                return errors;
            }

            foreach (var item in day.Meals)
            {
                if (!Enum.TryParse<MealKind>(item.Meal, ignoreCase: true, out _))
                {
                    errors["days"] = [$"Неизвестный прием пищи: {item.Meal}."];
                    return errors;
                }

                if (!Guid.TryParse(item.RecipeId, out _))
                {
                    errors["days"] = ["У блюда потерялся идентификатор источника."];
                    return errors;
                }

                if (item.Grams is < 1 or > 5000)
                {
                    errors["days"] = ["Граммовка блюда должна быть от 1 до 5000."];
                    return errors;
                }
            }
        }

        return errors;
    }
}
