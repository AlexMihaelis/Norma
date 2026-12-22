using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Diary;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Общая запись блюд меню в дневник: используется и фиксацией приема, и фиксацией
/// целого рациона (дня). Здесь сосредоточены все проверки - какое блюдо из какого
/// дня и приема, какая граммовка и можно ли писать в этот день.
/// </summary>
internal static class MenuFixWriter
{
    /// <summary>Блюдо к записи: id источника и граммовка (null - взять из меню).</summary>
    public readonly record struct FixLine(Guid SourceId, double? Grams);

    /// <summary>
    /// Дописывает блюда приема в дневник на дату дня меню. Пустой словарь ошибок
    /// означает успех: все позиции сохранены.
    /// </summary>
    public static async Task<Dictionary<string, string[]>> WriteMealAsync(
        NormaDbContext db,
        Guid userId,
        SavedMenu menu,
        int dayNumber,
        string meal,
        IReadOnlyList<FixLine> requested,
        DateOnly today,
        DateTimeOffset now,
        CancellationToken cancellationToken)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);
        var days = SavedMenuStore.Days(menu);
        var day = days.FirstOrDefault(item => item.DayNumber == dayNumber);

        if (day is null)
        {
            errors["dayNumber"] = ["Такого дня в меню нет."];
            return errors;
        }

        if (!Enum.TryParse<MealKind>(meal, ignoreCase: true, out var kind) || !Enum.IsDefined(kind))
        {
            errors["meal"] = ["Неизвестный прием пищи."];
            return errors;
        }

        if (requested.Count == 0)
        {
            errors["items"] = ["В приеме нет блюд - фиксировать нечего."];
            return errors;
        }

        var menuItems = day.Meals
            .Where(item => string.Equals(item.Meal, meal, StringComparison.OrdinalIgnoreCase))
            .ToList();

        var selected = new List<(Guid SourceId, double Grams)>();

        foreach (var item in requested)
        {
            var known = menuItems.FirstOrDefault(candidate =>
                Guid.TryParse(candidate.RecipeId, out var menuSource) && menuSource == item.SourceId);

            if (known is null)
            {
                errors["items"] = ["Блюдо не из этого приема меню."];
                continue;
            }

            var grams = item.Grams ?? known.Grams;

            if (grams is < 1 or > 5000)
            {
                errors["items"] = ["Граммовка должна быть от 1 до 5000."];
                continue;
            }

            selected.Add((item.SourceId, Math.Round(grams, 1)));
        }

        if (errors.Count > 0)
        {
            return errors;
        }

        var date = menu.StartDate.AddDays(dayNumber - 1);

        if (date > today)
        {
            errors["dayNumber"] = ["Нельзя зафиксировать будущий день - он еще не наступил."];
            return errors;
        }

        var sourceIds = selected.Select(item => item.SourceId).Distinct().ToList();

        var recipeIds = await db.Recipes
            .AsNoTracking()
            .Where(recipe =>
                sourceIds.Contains(recipe.Id)
                && (recipe.UserId == userId || recipe.IsPublic))
            .Select(recipe => recipe.Id)
            .ToListAsync(cancellationToken);

        var foodIds = await db.Foods
            .AsNoTracking()
            .Where(food => sourceIds.Contains(food.Id) && !recipeIds.Contains(food.Id))
            .Select(food => new { food.Id, food.BaseUnit })
            .ToListAsync(cancellationToken);

        var foodUnits = foodIds.ToDictionary(food => food.Id, food => food.BaseUnit);
        var knownIds = recipeIds.Concat(foodUnits.Keys).ToHashSet();

        if (selected.Any(item => !knownIds.Contains(item.SourceId)))
        {
            errors["items"] = ["Одно из блюд больше недоступно: рецепт удален или стал приватным."];
            return errors;
        }

        var mealEntity = await DiaryMeals.GetOrCreateAsync(
            db,
            userId,
            date,
            kind,
            now,
            cancellationToken);

        foreach (var (sourceId, grams) in selected)
        {
            var isRecipe = recipeIds.Contains(sourceId);

            db.MealItems.Add(new MealItem
            {
                Id = Guid.NewGuid(),
                MealId = mealEntity.Id,
                RecipeId = isRecipe ? sourceId : null,
                FoodId = isRecipe ? null : sourceId,
                Quantity = grams,
                Unit = isRecipe ? FoodUnit.Gram : foodUnits[sourceId],
                CreatedAt = now,
            });
        }

        return errors;
    }
}
