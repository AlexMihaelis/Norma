using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;
using Norma.Api.Features.Foods;
using Norma.Core.Menu;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Срез «меню на день или неделю»: собирает блюда из рецептов пользователя под
/// его цель по КБЖУ, отсекает аллергены и возвращает дни, список покупок и
/// честную оценку, уложилось ли меню в коридор.
/// </summary>
public static class GenerateMenuEndpoint
{
    private const int DefaultDays = 1;

    public static IEndpointRouteBuilder MapMenu(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menu", Handle)
            .WithName("GenerateMenu")
            .RequireAuthorization();

        endpoints
            .MapGet("/menu/allergens", ListAllergens)
            .WithName("MenuAllergens")
            .RequireAuthorization();

        endpoints
            .MapGet("/menu/foods", ListFoods)
            .WithName("MenuFoods")
            .RequireAuthorization();

        endpoints
            .MapPost("/menu/custom", CustomMenuEndpoint.Handle)
            .WithName("BuildCustomMenu")
            .RequireAuthorization();

        return endpoints;
    }

    private static Ok<MenuAllergenListResponse> ListAllergens() =>
        TypedResults.Ok(new MenuAllergenListResponse(
            AllergenCatalog.Supported
                .Select(item => new MenuAllergenResponse(item.Code, item.Title))
                .ToList()));

    private static async Task<Ok<MenuFoodListResponse>> ListFoods(
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var foods = await db.Foods
            .AsNoTracking()
            .Include(food => food.Names)
            .OrderBy(food => food.Id)
            .Take(500)
            .ToListAsync(cancellationToken);

        var items = foods
            .OrderBy(FoodName, StringComparer.OrdinalIgnoreCase)
            .Select(FoodSummary.FromFood)
            .ToList();

        return TypedResults.Ok(new MenuFoodListResponse(items));
    }

    private static string FoodName(Food food) =>
        food.Names.FirstOrDefault(name => name.IsPrimary)?.Name
        ?? food.Names.FirstOrDefault()?.Name
        ?? "Продукт";

    private static async Task<Results<Ok<MenuResponse>, ValidationProblem, UnauthorizedHttpResult>> Handle(
        GenerateMenuRequest? request,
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
        var days = request?.Days ?? DefaultDays;

        if (days is < MenuMath.MinDays or > MenuMath.MaxDays)
        {
            errors["days"] = [$"Меню составляется на {MenuMath.MinDays}-{MenuMath.MaxDays} дней."];
        }

        var allergens = new List<string>();

        foreach (var raw in request?.Allergens ?? [])
        {
            var code = raw?.Trim().ToLowerInvariant();

            if (string.IsNullOrWhiteSpace(code))
            {
                continue;
            }

            if (!AllergenCatalog.IsSupported(code))
            {
                errors["allergens"] = [$"Неизвестный аллерген: {raw}."];
                break;
            }

            if (!allergens.Contains(code, StringComparer.Ordinal))
            {
                allergens.Add(code);
            }
        }

        var meals = new List<MenuMeal>();

        if (request?.Meals is { } mealValues)
        {
            foreach (var raw in mealValues)
            {
                if (!Enum.TryParse<MenuMeal>(raw, ignoreCase: true, out var meal) || !Enum.IsDefined(meal))
                {
                    errors["meals"] = [$"Неизвестный прием пищи: {raw}."];
                    break;
                }

                if (!meals.Contains(meal))
                {
                    meals.Add(meal);
                }
            }

            if (meals.Count == 0)
            {
                errors["meals"] = ["Выбери хотя бы один прием пищи."];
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

        var result = MenuMath.Generate(new MenuRequest(
            recipes,
            target.Target!,
            days,
            allergens,
            request?.Seed ?? 0,
            meals.Count > 0 ? meals : null));

        return TypedResults.Ok(MenuResponseMapper.ToResponse(result));
    }
}
