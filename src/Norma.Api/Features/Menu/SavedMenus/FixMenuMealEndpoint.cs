using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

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
        var requested = request?.Items?.ToList() ?? [];

        if (requested.Count == 0)
        {
            errors["items"] = ["В приеме нет блюд - фиксировать нечего."];
            return TypedResults.ValidationProblem(errors);
        }

        if (requested.Any(item => item.SourceId is null))
        {
            errors["items"] = ["У блюда потерялся идентификатор."];
            return TypedResults.ValidationProblem(errors);
        }

        var lines = requested
            .Select(item => new MenuFixWriter.FixLine(item.SourceId!.Value, item.Grams))
            .ToList();

        errors = await MenuFixWriter.WriteMealAsync(
            db,
            userId.Value,
            menu,
            request?.DayNumber ?? 0,
            request?.Meal?.Trim() ?? string.Empty,
            lines,
            UserTime.Today(http, clock),
            clock.GetUtcNow(),
            cancellationToken);

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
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
