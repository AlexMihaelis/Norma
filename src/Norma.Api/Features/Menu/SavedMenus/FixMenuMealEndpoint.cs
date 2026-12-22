using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;
using Norma.Api.Features.Diary;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Фиксация приема меню в дневник: блюда и граммовки берутся из меню, но
/// человек может их поправить. Запись идёт на дату этого дня меню; будущие дни
/// фиксировать нельзя.
/// </summary>
public static class FixMenuMealEndpoint
{
    public static IEndpointRouteBuilder MapFixMenuMeal(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menus/{id:guid}/fix", Handle)
            .WithName("FixMenuMeal")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<SavedMenuResponse>, ValidationProblem, NotFound, UnauthorizedHttpResult>> Handle(
        Guid id,
        FixMenuMealRequest? request,
        ClaimsPrincipal principal,
        NormaDbContext db,
        HttpContext http,
        TimeProvider clock,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var menu = await db.SavedMenus
            .AsNoTracking()
            .Include(candidate => candidate.User)
            .FirstOrDefaultAsync(
                candidate => candidate.Id == id && candidate.UserId == userId,
                cancellationToken);

        if (menu is null)
        {
            return TypedResults.NotFound();
        }

        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);
        var dayNumber = request?.DayNumber ?? 0;
        var mealValue = request?.Meal?.Trim() ?? string.Empty;

        var days = SavedMenuStore.Days(menu);
        var day = days.FirstOrDefault(item => item.DayNumber == dayNumber);

        if (day is null)
        {
            errors["dayNumber"] = ["Такого дня в меню нет."];
        }

        if (!Enum.TryParse<MealKind>(mealValue, ignoreCase: true, out var kind)
            || !Enum.IsDefined(kind))
        {
            errors["meal"] = ["Неизвестный прием пищи."];
        }

        var requested = request?.Items?.ToList() ?? [];

        if (requested.Count == 0)
        {
            errors["items"] = ["В приеме нет блюд - фиксировать нечего."];
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var menuItems = day!.Meals
            .Where(item => string.Equals(item.Meal, mealValue, StringComparison.OrdinalIgnoreCase))
            .ToList();

        var selected = new List<(Guid SourceId, double Grams)>();

        foreach (var item in requested)
        {
            if (item.SourceId is not Guid sourceId)
            {
                errors["items"] = ["У блюда потерялся идентификатор."];
                continue;
            }

            var known = menuItems.FirstOrDefault(candidate =>
                Guid.TryParse(candidate.RecipeId, out var menuSource) && menuSource == sourceId);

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

            selected.Add((sourceId, Math.Round(grams, 1)));
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var date = menu.StartDate.AddDays(dayNumber - 1);

        if (date > UserTime.Today(http, clock))
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["dayNumber"] = ["Нельзя зафиксировать будущий день - он еще не наступил."],
            });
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
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["items"] = ["Одно из блюд больше недоступно: рецепт удален или стал приватным."],
            });
        }

        var now = clock.GetUtcNow();
        var meal = await DiaryMeals.GetOrCreateAsync(
            db,
            userId.Value,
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
                MealId = meal.Id,
                RecipeId = isRecipe ? sourceId : null,
                FoodId = isRecipe ? null : sourceId,
                Quantity = grams,
                Unit = isRecipe ? FoodUnit.Gram : foodUnits[sourceId],
                CreatedAt = now,
            });
        }

        await db.SaveChangesAsync(cancellationToken);

        var progress = await MenuProgressCalculator.ComputeAsync(
            db,
            userId.Value,
            menu,
            cancellationToken);

        return TypedResults.Ok(SavedMenuMapping.ToResponse(menu, userId.Value, progress));
    }
}
