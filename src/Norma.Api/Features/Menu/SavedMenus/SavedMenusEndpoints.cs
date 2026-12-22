using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Сохранение меню, история и карточка меню. Снимок делается по дням, которые
/// сейчас видит пользователь; так история не меняется, если рецепт потом
/// отредактируют или удалят.
/// </summary>
public static class SavedMenusEndpoints
{
    public static IEndpointRouteBuilder MapSaveMenu(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menus", Save)
            .WithName("SaveMenu")
            .RequireAuthorization();

        return endpoints;
    }

    public static IEndpointRouteBuilder MapListSavedMenus(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/menus", List)
            .WithName("ListSavedMenus")
            .RequireAuthorization();

        return endpoints;
    }

    public static IEndpointRouteBuilder MapGetSavedMenu(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/menus/{id:guid}", Get)
            .WithName("GetSavedMenu")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Created<SavedMenuResponse>, ValidationProblem, UnauthorizedHttpResult>> Save(
        SaveMenuRequest? request,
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

        var errors = MenuDaysValidation.Validate(request?.Days);

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var days = request!.Days!.ToList();
        var startDate = UserTime.Today(http, clock);

        var menu = new SavedMenu
        {
            Id = Guid.NewGuid(),
            UserId = userId.Value,
            Title = SavedMenuStore.Title(days.Count),
            StartDate = startDate,
            DaysCount = days.Count,
            AverageKcal = SavedMenuStore.AverageKcal(days),
            Data = SavedMenuStore.Serialize(days),
            CreatedAt = clock.GetUtcNow(),
        };

        db.SavedMenus.Add(menu);
        await db.SaveChangesAsync(cancellationToken);

        var progress = await MenuProgressCalculator.ComputeAsync(
            db,
            userId.Value,
            menu,
            cancellationToken);

        return TypedResults.Created(
            $"/api/v1/menus/{menu.Id}",
            SavedMenuMapping.ToResponse(menu, userId.Value, progress));
    }

    private static async Task<Results<Ok<SavedMenuListResponse>, UnauthorizedHttpResult>> List(
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var menus = await db.SavedMenus
            .AsNoTracking()
            .Where(menu => menu.UserId == userId)
            .OrderByDescending(menu => menu.CreatedAt)
            .Take(100)
            .ToListAsync(cancellationToken);

        return TypedResults.Ok(new SavedMenuListResponse(
            menus.Select(SavedMenuMapping.ToSummary).ToList()));
    }

    private static async Task<Results<Ok<SavedMenuResponse>, NotFound, UnauthorizedHttpResult>> Get(
        Guid id,
        ClaimsPrincipal principal,
        NormaDbContext db,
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

        var progress = await MenuProgressCalculator.ComputeAsync(
            db,
            userId.Value,
            menu,
            cancellationToken);

        return TypedResults.Ok(SavedMenuMapping.ToResponse(menu, userId.Value, progress));
    }
}
