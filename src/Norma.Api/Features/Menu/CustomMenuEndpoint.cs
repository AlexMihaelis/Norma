using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Norma.Api.Data;
using Norma.Api.Features.Auth;
using Norma.Core.Menu;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Срез «своё меню»: пользователь сам выбирает рецепты на приемы, а сервер
/// считает порции, итоги, коридор и список покупок теми же правилами, что и
/// рекомендации.
/// </summary>
public static class CustomMenuEndpoint
{
    private static readonly MenuMeal[] Meals =
        [MenuMeal.Breakfast, MenuMeal.Lunch, MenuMeal.Dinner, MenuMeal.Snack];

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

                var meals = new List<MenuDraftMeal>();
                var filled = new HashSet<MenuMeal>();

                foreach (var item in day.Meals ?? [])
                {
                    if (!Enum.TryParse<MenuMeal>(item.Meal, ignoreCase: true, out var meal)
                        || !Enum.IsDefined(meal))
                    {
                        errors["plan"] = [$"Неизвестный прием пищи: {item.Meal}."];
                        break;
                    }

                    if (item.RecipeId is not Guid recipeId || recipeId == Guid.Empty)
                    {
                        errors["plan"] = ["У каждого блюда должен быть выбран рецепт."];
                        break;
                    }

                    if (meals.Any(existing => existing.Meal == meal && existing.RecipeId == recipeId))
                    {
                        errors["plan"] = ["Одно и то же блюдо дважды в приеме не нужно."];
                        break;
                    }

                    // В прием можно добавить несколько блюд: блины, йогурт и кофе.
                    filled.Add(meal);
                    meals.Add(new MenuDraftMeal(meal, recipeId));
                }

                if (errors.Count > 0)
                {
                    break;
                }

                var missing = Meals.Where(meal => !filled.Contains(meal)).ToList();

                if (missing.Count > 0)
                {
                    errors["plan"] = ["Заполни все приемы: завтрак, обед, ужин и перекус."];
                    break;
                }

                draftDays.Add(new MenuDraftDay(dayNumber, meals));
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
        var knownIds = recipes.Select(recipe => recipe.Id).ToHashSet();

        if (draftDays.SelectMany(day => day.Meals).Any(item => !knownIds.Contains(item.RecipeId)))
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["plan"] = ["Один из выбранных рецептов не найден."],
            });
        }

        var result = MenuMath.BuildDraft(new MenuDraftRequest(recipes, target.Target!, draftDays));

        return TypedResults.Ok(MenuResponseMapper.ToResponse(result));
    }
}
