using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;
using Norma.Core.Energy;
using Norma.Core.Menu;
using Norma.Core.Nutrition;
using Norma.Core.Recipes;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Срез «меню на день или неделю»: собирает блюда из рецептов пользователя под
/// его цель по КБЖУ, отсекает аллергены и возвращает дни, список покупок и
/// честную оценку, уложилось ли меню в коридор.
/// </summary>
public static class GenerateMenuEndpoint
{
    private const int DefaultDays = 1;
    private const double DefaultKgPerWeek = 0.25;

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

        return endpoints;
    }

    private static Ok<MenuAllergenListResponse> ListAllergens() =>
        TypedResults.Ok(new MenuAllergenListResponse(
            AllergenCatalog.Supported
                .Select(item => new MenuAllergenResponse(item.Code, item.Title))
                .ToList()));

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

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var target = await ReadTargetAsync(db, http, clock, userId.Value, cancellationToken);

        if (target.Errors.Count > 0)
        {
            return TypedResults.ValidationProblem(target.Errors, title: "Профиль не заполнен");
        }

        var recipes = await db.Recipes
            .AsNoTracking()
            .AsSplitQuery()
            .Include(recipe => recipe.Ingredients)
            .ThenInclude(ingredient => ingredient.Food)
            .ThenInclude(food => food!.Names)
            .Include(recipe => recipe.Tags)
            .Where(recipe => recipe.UserId == userId.Value)
            .ToListAsync(cancellationToken);

        var candidates = new List<MenuRecipe>();

        foreach (var recipe in recipes)
        {
            var menuRecipe = ToMenuRecipe(recipe);

            if (menuRecipe is not null)
            {
                candidates.Add(menuRecipe);
            }
        }

        var result = MenuMath.Generate(new MenuRequest(
            candidates,
            target.Target!,
            days,
            allergens));

        return TypedResults.Ok(ToResponse(result));
    }

    private static async Task<TargetReadResult> ReadTargetAsync(
        NormaDbContext db,
        HttpContext http,
        TimeProvider clock,
        Guid userId,
        CancellationToken cancellationToken)
    {
        var profile = await db.UserProfiles
            .AsNoTracking()
            .FirstOrDefaultAsync(candidate => candidate.UserId == userId, cancellationToken);

        var weightKg = await db.WeightMeasurements
            .Where(measurement => measurement.UserId == userId)
            .OrderByDescending(measurement => measurement.Date)
            .ThenByDescending(measurement => measurement.CreatedAt)
            .Select(measurement => (double?)measurement.Kg)
            .FirstOrDefaultAsync(cancellationToken);

        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        if (profile?.Sex is null)
        {
            errors["sex"] = ["Укажите пол в профиле."];
        }

        if (profile?.BirthDate is null)
        {
            errors["birthDate"] = ["Укажите дату рождения в профиле."];
        }

        if (profile?.HeightCm is null)
        {
            errors["heightCm"] = ["Укажите рост в профиле."];
        }

        if (profile?.Activity is null)
        {
            errors["activity"] = ["Укажите уровень активности в профиле."];
        }

        if (profile?.Goal is null)
        {
            errors["goal"] = ["Укажите цель по весу в профиле."];
        }

        if (weightKg is null)
        {
            errors["weight"] = ["Запишите вес - цель по калориям считается от последнего замера."];
        }

        if (errors.Count > 0)
        {
            return new TargetReadResult(null, errors);
        }

        var today = UserTime.Today(http, clock);
        var coreProfile = ProfileBuilder.From(
            profile!.Sex!.Value,
            profile.BirthDate!.Value,
            today,
            profile.HeightCm!.Value,
            weightKg!.Value,
            profile.Activity!.Value);

        var plan = EnergyMath.Plan(coreProfile, profile.Goal!.Value, profile.KgPerWeek ?? DefaultKgPerWeek);

        return new TargetReadResult(
            new MenuTarget(plan.TargetKcal, plan.Macros.ProteinG, plan.Macros.FatG, plan.Macros.CarbsG),
            errors);
    }

    private static MenuRecipe? ToMenuRecipe(Recipe recipe)
    {
        if (recipe.Ingredients.Count == 0)
        {
            return null;
        }

        var ingredients = new List<RecipeIngredient>();

        foreach (var ingredient in recipe.Ingredients)
        {
            if (ingredient.Food is null || ingredient.Grams <= 0)
            {
                return null;
            }

            ingredients.Add(ingredient);
        }

        RecipeTotals totals;

        try
        {
            totals = RecipeMath.Compute(ingredients.Select(ingredient => new RecipeLine(
                new NutritionValues(
                    ingredient.Food!.KcalPer100g,
                    ingredient.Food.ProteinPer100g,
                    ingredient.Food.FatPer100g,
                    ingredient.Food.CarbsPer100g),
                ingredient.Grams)));
        }
        catch (ArgumentException)
        {
            return null;
        }

        var per100 = HasManual(recipe)
            ? new NutritionValues(
                recipe.ManualKcalPer100g!.Value,
                recipe.ManualProteinPer100g!.Value,
                recipe.ManualFatPer100g!.Value,
                recipe.ManualCarbsPer100g!.Value)
            : totals.Per100;

        var (allergens, unknown) = AllergenCatalog.Resolve(ingredients);

        var tags = recipe.Tags
            .Select(link => Enum.TryParse<RecipeTag>(link.Tag, ignoreCase: true, out var tag) && Enum.IsDefined(tag)
                ? (RecipeTag?)tag
                : null)
            .Where(tag => tag is not null)
            .Select(tag => tag!.Value)
            .Distinct()
            .ToList();

        var lines = ingredients
            .Select(ingredient => new MenuIngredient(
                ingredient.FoodId,
                PrimaryName(ingredient.Food!),
                ingredient.Grams,
                ingredient.Food!.BaseUnit == FoodUnit.Milliliter))
            .ToList();

        return new MenuRecipe(
            recipe.Id,
            recipe.Name,
            totals.Grams,
            per100.Kcal,
            per100.Protein,
            per100.Fat,
            per100.Carbs,
            tags,
            allergens,
            unknown,
            lines);
    }

    private static bool HasManual(Recipe recipe) =>
        recipe.ManualKcalPer100g is not null
        && recipe.ManualProteinPer100g is not null
        && recipe.ManualFatPer100g is not null
        && recipe.ManualCarbsPer100g is not null;

    private static string PrimaryName(Food food) =>
        food.Names.FirstOrDefault(name => name.IsPrimary)?.Name
        ?? food.Names.FirstOrDefault()?.Name
        ?? "Продукт";

    private static MenuResponse ToResponse(MenuResult result) =>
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
                            entry.Dish.RecipeId.ToString(),
                            entry.Dish.Name,
                            Math.Round(entry.Dish.Grams),
                            Math.Round(entry.Dish.Kcal),
                            Math.Round(entry.Dish.ProteinG),
                            Math.Round(entry.Dish.FatG),
                            Math.Round(entry.Dish.CarbsG)))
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

    private sealed record TargetReadResult(MenuTarget? Target, Dictionary<string, string[]> Errors);
}
