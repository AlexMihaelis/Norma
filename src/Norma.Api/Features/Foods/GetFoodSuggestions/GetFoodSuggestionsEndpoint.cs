using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Foods.GetFoodSuggestions;

/// <summary>
/// Срез «что предложить в окне добавления еды»: продукты, которые пользователь
/// уже записывал в дневник (сначала самые свежие), а если история пуста - базовый
/// набор каталога. Окно добавления не должно быть пустым даже у нового аккаунта.
/// </summary>
public static class GetFoodSuggestionsEndpoint
{
    /// <summary>Сколько позиций показывать в блоке подсказок.</summary>
    private const int Limit = 10;

    public static IEndpointRouteBuilder MapFoodSuggestions(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/foods/suggestions", Handle)
            .WithName("GetFoodSuggestions")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<FoodSuggestionsResponse>, UnauthorizedHttpResult>> Handle(
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        // Свежие продукты из личного дневника: группируем позиции по продукту и
        // берем те, что записывали последними.
        var recentIds = await db.MealItems
            .Where(item => item.FoodId != null && item.Meal != null && item.Meal.UserId == userId)
            .GroupBy(item => item.FoodId!.Value)
            .Select(group => new { FoodId = group.Key, Last = group.Max(item => item.CreatedAt) })
            .OrderByDescending(entry => entry.Last)
            .Take(Limit)
            .Select(entry => entry.FoodId)
            .ToListAsync(cancellationToken);

        if (recentIds.Count > 0)
        {
            var foods = await db.Foods
                .AsNoTracking()
                .Where(food => recentIds.Contains(food.Id))
                .Include(food => food.Names)
                .ToListAsync(cancellationToken);

            // Порядок задает история, а не база: свежие - первыми.
            var ordered = recentIds
                .Select(id => foods.FirstOrDefault(food => food.Id == id))
                .Where(food => food is not null)
                .Select(food => FoodSummary.FromFood(food!))
                .ToList();

            return TypedResults.Ok(new FoodSuggestionsResponse(ordered, true));
        }

        // Дневник пуст: показываем стартовый набор, чтобы было с чего начать.
        var catalog = await db.Foods
            .AsNoTracking()
            .Where(food => food.Source == FoodSource.Seed)
            .Include(food => food.Names)
            .ToListAsync(cancellationToken);

        var items = catalog
            .OrderBy(FoodDisplay.PrimaryName)
            .Take(Limit)
            .Select(FoodSummary.FromFood)
            .ToList();

        return TypedResults.Ok(new FoodSuggestionsResponse(items, false));
    }
}

/// <summary>
/// Подсказки для окна добавления: продукты и признак, взяты ли они из истории
/// (<c>true</c>) или это стартовый набор каталога (<c>false</c>).
/// </summary>
public sealed record FoodSuggestionsResponse(IReadOnlyList<FoodSummary> Items, bool FromHistory);
