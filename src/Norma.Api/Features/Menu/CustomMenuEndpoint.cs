using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;
using Norma.Core.Menu;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Срез «своё меню»: пользователь сам выбирает рецепты и продукты на приемы, а
/// сервер считает порции, итоги, коридор и список покупок теми же правилами,
/// что и рекомендации.
/// </summary>
public static class CustomMenuEndpoint
{
    private static readonly MenuMeal[] Meals =
    [
        MenuMeal.Breakfast,
        MenuMeal.MorningSnack,
        MenuMeal.Lunch,
        MenuMeal.AfternoonSnack,
        MenuMeal.Dinner,
        MenuMeal.EveningSnack,
    ];

    public static async Task<Results<Ok<MenuResponse>, ValidationProblem, UnauthorizedHttpResult>> Handle(
        CustomMenuRequest? request,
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

        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);
        var days = request?.Days ?? 1;

        if (days is < MenuMath.MinDays or > MenuMath.MaxDays)
        {
            errors["days"] = [$"Меню составляется на {MenuMath.MinDays}-{MenuMath.MaxDays} дней."];
        }

        var plan = request?.Plan;

        if (plan is null || plan.Count != days)
        {
            errors["plan"] = ["Пришло неверное количество дней меню."];
        }

        var draftDays = new List<MenuDraftDay>();
        var selectedRecipeIds = new HashSet<Guid>();
        var selectedFoodIds = new HashSet<Guid>();

        if (errors.Count == 0 && plan is not null)
        {
            var dayNumbers = new HashSet<int>();

            foreach (var day in plan)
            {
                if (day.DayNumber is not int dayNumber
                    || dayNumber is < 1
                    || dayNumber > days
                    || !dayNumbers.Add(dayNumber))
                {
                    errors["plan"] = ["Дни меню должны идти с 1 по выбранное количество без повторов."];
                    break;
                }

                var selections = new List<(MenuMeal Meal, string Kind, Guid SourceId)>();
                var filled = new HashSet<MenuMeal>();

                foreach (var item in day.Meals ?? [])
                {
                    if (!Enum.TryParse<MenuMeal>(item.Meal, ignoreCase: true, out var meal)
                        || !Enum.IsDefined(meal))
                    {
                        errors["plan"] = [$"Неизвестный прием пищи: {item.Meal}."];
                        break;
                    }

                    var kind = string.IsNullOrWhiteSpace(item.Kind)
                        ? "recipe"
                        : item.Kind.Trim().ToLowerInvariant();

                    if (kind is not ("recipe" or "food"))
                    {
                        errors["plan"] = [$"Неизвестный тип блюда: {item.Kind}."];
                        break;
                    }

                    if (item.SourceId is not Guid sourceId || sourceId == Guid.Empty)
                    {
                        errors["plan"] = ["У каждого блюда должен быть выбран рецепт или продукт."];
                        break;
                    }

                    if (selections.Any(existing =>
                        existing.Meal == meal && existing.Kind == kind && existing.SourceId == sourceId))
                    {
                        errors["plan"] = ["Одно и то же блюдо дважды в приеме не нужно."];
                        break;
                    }

                    filled.Add(meal);
                    selections.Add((meal, kind, sourceId));

                    if (kind == "recipe")
                    {
                        selectedRecipeIds.Add(sourceId);
                    }
                    else
                    {
                        selectedFoodIds.Add(sourceId);
                    }
                }

                if (errors.Count > 0)
                {
                    break;
                }

                var missing = Meals.Where(meal => !filled.Contains(meal)).ToList();

                if (missing.Count > 0)
                {
                    errors["plan"] = ["Заполни все приемы: завтрак, утренний перекус, обед, дневной перекус, ужин и вечерний перекус."];
                    break;
                }

                draftDays.Add(new MenuDraftDay(
                    dayNumber,
                    selections.Select(item => new MenuDraftMeal(item.Meal, item.SourceId)).ToList()));
            }
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var target = await MenuTargetReader.ReadAsync(db, http, clock, userId.Value, cancellationToken);

        if (target.Errors.Count > 0)
        {
            return TypedResults.ValidationProblem(target.Errors, title: "Профиль не заполнен");
        }

        var recipes = await MenuRecipeLoader.LoadAsync(db, userId.Value, cancellationToken);
        var knownRecipeIds = recipes.Select(recipe => recipe.Id).ToHashSet();

        if (selectedRecipeIds.Any(id => !knownRecipeIds.Contains(id)))
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["plan"] = ["Один из выбранных рецептов не найден."],
            });
        }

        var foods = await db.Foods
            .AsNoTracking()
            .Include(food => food.Names)
            .Where(food => selectedFoodIds.Contains(food.Id))
            .ToListAsync(cancellationToken);

        if (foods.Count != selectedFoodIds.Count)
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["plan"] = ["Один из выбранных продуктов не найден."],
            });
        }

        // Продукт в меню ведет себя как маленький рецепт из самого себя: его
        // порция фиксирована (100 г или 200 мл), а список покупок получает сам
        // продукт с той же граммовкой.
        var candidates = recipes
            .Concat(foods.Select(FoodAsRecipe))
            .ToList();

        var result = MenuMath.BuildDraft(new MenuDraftRequest(candidates, target.Target!, draftDays));

        return TypedResults.Ok(MenuResponseMapper.ToResponse(result));
    }

    private static MenuRecipe FoodAsRecipe(Food food)
    {
        var name = food.Names.FirstOrDefault(item => item.IsPrimary)?.Name
            ?? food.Names.FirstOrDefault()?.Name
            ?? "Продукт";

        var portion = food.BaseUnit == FoodUnit.Milliliter ? 200.0 : 100.0;

        return new MenuRecipe(
            food.Id,
            name,
            portion,
            food.KcalPer100g,
            food.ProteinPer100g,
            food.FatPer100g,
            food.CarbsPer100g,
            [],
            [],
            AllergensUnknown: false,
            [new MenuIngredient(food.Id, name, portion, food.BaseUnit == FoodUnit.Milliliter)],
            IsLiquid: food.BaseUnit == FoodUnit.Milliliter,
            IsPortionFixed: true);
    }
}
