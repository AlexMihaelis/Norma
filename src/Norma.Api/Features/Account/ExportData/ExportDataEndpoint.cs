using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;
using Norma.Api.Features.Foods;
using Norma.Core.Activity;
using Norma.Core.Energy;

namespace Norma.Api.Features.Account.ExportData;

/// <summary>Снимок профиля без служебных полей.</summary>
public sealed record ProfileExport(
    Sex? Sex,
    DateOnly? BirthDate,
    double? HeightCm,
    ActivityLevel? Activity,
    Goal? Goal,
    double? TargetWeightKg,
    double? KgPerWeek);

public sealed record WeightExport(DateOnly Date, double Kg);

public sealed record BodyExport(DateOnly Date, BodyMeasurementKind Kind, double Cm);

public sealed record WaterExport(DateOnly Date, int Ml);

public sealed record ActivityExport(DateOnly Date, ActivityKind Kind, int Minutes, int Kcal);

public sealed record MealItemExport(string Name, string Kind, double Quantity, FoodUnit Unit);

public sealed record MealExport(DateOnly Date, MealKind Kind, IReadOnlyList<MealItemExport> Items);

public sealed record RecipeIngredientExport(string Name, double Grams);

public sealed record RecipeExport(
    string Name,
    string? Instructions,
    int? CookingMinutes,
    bool IsFavorite,
    IReadOnlyList<RecipeIngredientExport> Ingredients);

public sealed record FavoriteExport(string Name);

/// <summary>
/// Всё, что пользователь накопил: профиль, вес, вода, активность, дневник,
/// рецепты и избранное. Один JSON - чтобы данные можно было забрать с собой.
/// </summary>
public sealed record ExportResponse(
    DateTimeOffset ExportedAt,
    string Email,
    string? Nickname,
    ProfileExport? Profile,
    IReadOnlyList<WeightExport> Weights,
    IReadOnlyList<BodyExport> BodyMeasurements,
    IReadOnlyList<WaterExport> Water,
    IReadOnlyList<ActivityExport> Activity,
    IReadOnlyList<MealExport> Diary,
    IReadOnlyList<RecipeExport> Recipes,
    IReadOnlyList<FavoriteExport> FavoriteFoods);

/// <summary>Срез «выгрузить мои данные»: GET /me/export отдает один JSON.</summary>
public static class ExportDataEndpoint
{
    public static IEndpointRouteBuilder MapExportData(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/me/export", Handle)
            .WithName("ExportData")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<ExportResponse>, UnauthorizedHttpResult>> Handle(
        ClaimsPrincipal principal,
        NormaDbContext db,
        TimeProvider clock,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var user = await db.Users
            .AsNoTracking()
            .FirstAsync(candidate => candidate.Id == userId.Value, cancellationToken);

        var profile = await db.UserProfiles
            .AsNoTracking()
            .FirstOrDefaultAsync(candidate => candidate.UserId == userId.Value, cancellationToken);

        var weights = await db.WeightMeasurements
            .AsNoTracking()
            .Where(item => item.UserId == userId.Value)
            .OrderBy(item => item.Date)
            .ThenBy(item => item.CreatedAt)
            .Select(item => new WeightExport(item.Date, item.Kg))
            .ToListAsync(cancellationToken);

        var body = await db.BodyMeasurements
            .AsNoTracking()
            .Where(item => item.UserId == userId.Value)
            .OrderBy(item => item.Date)
            .ThenBy(item => item.CreatedAt)
            .Select(item => new BodyExport(item.Date, item.Kind, item.Cm))
            .ToListAsync(cancellationToken);

        var water = await db.WaterIntakes
            .AsNoTracking()
            .Where(item => item.UserId == userId.Value)
            .OrderBy(item => item.Date)
            .ThenBy(item => item.CreatedAt)
            .Select(item => new WaterExport(item.Date, item.Ml))
            .ToListAsync(cancellationToken);

        var activity = await db.ActivityRecords
            .AsNoTracking()
            .Where(item => item.UserId == userId.Value)
            .OrderBy(item => item.Date)
            .ThenBy(item => item.CreatedAt)
            .Select(item => new ActivityExport(item.Date, item.Kind, item.Minutes, item.Kcal))
            .ToListAsync(cancellationToken);

        var meals = await db.Meals
            .AsNoTracking()
            .AsSplitQuery()
            .Where(item => item.UserId == userId.Value)
            .Include(item => item.Items)
            .ThenInclude(item => item.Food)
            .ThenInclude(food => food!.Names)
            .Include(item => item.Items)
            .ThenInclude(item => item.Recipe)
            .OrderBy(item => item.Date)
            .ThenBy(item => item.Kind)
            .ToListAsync(cancellationToken);

        var recipes = await db.Recipes
            .AsNoTracking()
            .AsSplitQuery()
            .Where(item => item.UserId == userId.Value)
            .Include(item => item.Ingredients)
            .ThenInclude(item => item.Food)
            .ThenInclude(food => food!.Names)
            .OrderBy(item => item.CreatedAt)
            .ToListAsync(cancellationToken);

        var favorites = await db.FavoriteFoods
            .AsNoTracking()
            .Where(item => item.UserId == userId.Value)
            .Include(item => item.Food)
            .ThenInclude(food => food!.Names)
            .OrderBy(item => item.CreatedAt)
            .ToListAsync(cancellationToken);

        var diary = meals
            .Select(meal => new MealExport(
                meal.Date,
                meal.Kind,
                meal.Items
                    .OrderBy(item => item.CreatedAt)
                    .Select(item => new MealItemExport(
                        item.Food is not null
                            ? FoodDisplay.PrimaryName(item.Food)
                            : item.Recipe?.Name ?? "удаленный продукт",
                        item.Food is not null ? "Food" : "Recipe",
                        item.Quantity,
                        item.Unit))
                    .ToList()))
            .ToList();

        var recipeList = recipes
            .Select(recipe => new RecipeExport(
                recipe.Name,
                recipe.Instructions,
                recipe.CookingMinutes,
                recipe.IsFavorite,
                recipe.Ingredients
                    .OrderBy(item => item.Grams)
                    .Select(item => new RecipeIngredientExport(
                        FoodDisplay.PrimaryName(item.Food!),
                        item.Grams))
                    .ToList()))
            .ToList();

        var favoriteList = favorites
            .Where(item => item.Food is not null)
            .Select(item => new FavoriteExport(FoodDisplay.PrimaryName(item.Food!)))
            .ToList();

        var profileExport = profile is null
            ? null
            : new ProfileExport(
                profile.Sex,
                profile.BirthDate,
                profile.HeightCm,
                profile.Activity,
                profile.Goal,
                profile.TargetWeightKg,
                profile.KgPerWeek);

        return TypedResults.Ok(new ExportResponse(
            clock.GetUtcNow(),
            user.Email,
            user.Nickname,
            profileExport,
            weights,
            body,
            water,
            activity,
            diary,
            recipeList,
            favoriteList));
    }
}
