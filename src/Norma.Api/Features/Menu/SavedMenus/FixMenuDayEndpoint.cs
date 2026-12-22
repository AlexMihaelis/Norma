using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Фиксация целого рациона: все блюда дня меню уходят в дневник одной кнопкой.
/// Так удобнее, чем жать «Зафиксировать» у каждого приема по отдельности.
/// </summary>
/// <remarks>
/// Будущие дни не фиксируются, пустой день - 400. Запись атомарная: либо все
/// приемы дня попали в дневник, либо ничего.
/// </remarks>
public static class FixMenuDayEndpoint
{
    public static IEndpointRouteBuilder MapFixMenuDay(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menus/{id:guid}/fix-day", Handle)
            .WithName("FixMenuDay")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<SavedMenuResponse>, ValidationProblem, NotFound, UnauthorizedHttpResult>> Handle(
        Guid id,
        FixMenuDayRequest? request,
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

        var dayNumber = request?.DayNumber ?? 0;
        var days = SavedMenuStore.Days(menu);
        var day = days.FirstOrDefault(item => item.DayNumber == dayNumber);

        if (day is null)
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["dayNumber"] = ["Такого дня в меню нет."],
            });
        }

        if (day.Meals.Count == 0)
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["dayNumber"] = ["В этом дне нет блюд - фиксировать нечего."],
            });
        }

        var today = UserTime.Today(http, clock);
        var now = clock.GetUtcNow();

        foreach (var group in day.Meals.GroupBy(item => item.Meal))
        {
            var lines = new List<MenuFixWriter.FixLine>();

            foreach (var item in group)
            {
                if (!Guid.TryParse(item.RecipeId, out var sourceId))
                {
                    return TypedResults.ValidationProblem(new Dictionary<string, string[]>
                    {
                        ["dayNumber"] = ["У одного из блюд потерялся идентификатор."],
                    });
                }

                lines.Add(new MenuFixWriter.FixLine(sourceId, item.Grams));
            }

            var errors = await MenuFixWriter.WriteMealAsync(
                db,
                userId.Value,
                menu,
                dayNumber,
                group.Key,
                lines,
                today,
                now,
                cancellationToken);

            if (errors.Count > 0)
            {
                return TypedResults.ValidationProblem(errors);
            }
        }

        // Один SaveChanges на весь день: либо рацион записан целиком, либо ничего.
        await db.SaveChangesAsync(cancellationToken);

        var progress = await MenuProgressCalculator.ComputeAsync(
            db,
            userId.Value,
            menu,
            cancellationToken);

        return TypedResults.Ok(SavedMenuMapping.ToResponse(menu, userId.Value, progress));
    }
}
