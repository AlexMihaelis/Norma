using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Прогресс по меню: блюдо считается съеденным, если в дневнике на тот же день и
/// прием есть позиция с тем же продуктом или рецептом и похожей граммовкой.
/// Допуск в граммах - 15 г или 15% (что больше), чтобы небольшие отклонения не
/// ломали прогресс.
/// </summary>
internal static class MenuProgressCalculator
{
    /// <summary>
    /// Прогресс по сохранённому меню: дни берутся из снимка, дата первого дня -
    /// дата сохранения.
    /// </summary>
    public static Task<MenuProgressResponse> ComputeAsync(
        NormaDbContext db,
        Guid userId,
        SavedMenu menu,
        CancellationToken cancellationToken) =>
        ComputeAsync(db, userId, SavedMenuStore.Days(menu), menu.StartDate, cancellationToken);

    /// <summary>
    /// Прогресс по любым дням: так его можно посчитать и для меню, которое ещё не
    /// сохранено, - тогда первый день совпадает с сегодняшним.
    /// </summary>
    public static async Task<MenuProgressResponse> ComputeAsync(
        NormaDbContext db,
        Guid userId,
        IReadOnlyList<MenuDayResponse> days,
        DateOnly startDate,
        CancellationToken cancellationToken)
    {
        if (days.Count == 0)
        {
            return new MenuProgressResponse(0, 0, 0, []);
        }

        var from = startDate;
        var to = from.AddDays(days.Count - 1);

        var entries = await db.MealItems
            .AsNoTracking()
            .Where(item =>
                item.Meal != null
                && item.Meal.UserId == userId
                && item.Meal.Date >= from
                && item.Meal.Date <= to)
            .Select(item => new DiaryLine(
                item.Id,
                item.Meal!.Date,
                item.Meal.Kind,
                item.FoodId,
                item.RecipeId,
                item.Quantity))
            .ToListAsync(cancellationToken);

        var used = new HashSet<Guid>();
        var fixedMeals = new List<MenuFixedMealResponse>();
        var total = 0;
        var matched = 0;

        foreach (var day in days)
        {
            var date = from.AddDays(day.DayNumber - 1);

            foreach (var group in day.Meals.GroupBy(item => item.Meal))
            {
                if (!Enum.TryParse<MealKind>(group.Key, ignoreCase: true, out var kind))
                {
                    continue;
                }

                var all = true;

                foreach (var item in group)
                {
                    total += 1;

                    if (TryMatch(item, date, kind, entries, used) is Guid id)
                    {
                        used.Add(id);
                        matched += 1;
                    }
                    else
                    {
                        all = false;
                    }
                }

                fixedMeals.Add(new MenuFixedMealResponse(day.DayNumber, group.Key, all));
            }
        }

        var percent = total == 0 ? 0 : (int)Math.Round(matched * 100.0 / total);

        return new MenuProgressResponse(percent, matched, total, fixedMeals);
    }

    private static Guid? TryMatch(
        MenuMealResponse item,
        DateOnly date,
        MealKind kind,
        IReadOnlyList<DiaryLine> entries,
        HashSet<Guid> used)
    {
        if (!Guid.TryParse(item.RecipeId, out var sourceId))
        {
            return null;
        }

        var tolerance = Math.Max(15, item.Grams * 0.15);

        var match = entries.FirstOrDefault(entry =>
            !used.Contains(entry.Id)
            && entry.Date == date
            && entry.Kind == kind
            && (entry.RecipeId == sourceId || entry.FoodId == sourceId)
            && Math.Abs(entry.Quantity - item.Grams) <= tolerance);

        return match?.Id;
    }

    private sealed record DiaryLine(
        Guid Id,
        DateOnly Date,
        MealKind Kind,
        Guid? FoodId,
        Guid? RecipeId,
        double Quantity);
}
