using System.Security.Claims;
using System.Security.Cryptography;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Ссылка на меню и «Сохранить себе». Ссылка открывается только вошедшему и
/// показывает снимок меню; копия создаёт личную запись в истории получателя.
/// </summary>
public static class MenuShareEndpoints
{
    public static IEndpointRouteBuilder MapShareSavedMenu(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menus/{id:guid}/share", Share)
            .WithName("ShareSavedMenu")
            .RequireAuthorization();

        endpoints
            .MapDelete("/menus/{id:guid}/share", Revoke)
            .WithName("RevokeSavedMenuShare")
            .RequireAuthorization();

        return endpoints;
    }

    public static IEndpointRouteBuilder MapGetSharedMenu(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/menus/shared/{token}", GetShared)
            .WithName("GetSharedMenu")
            .RequireAuthorization();

        return endpoints;
    }

    public static IEndpointRouteBuilder MapCopySharedMenu(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menus/shared/{token}/copy", Copy)
            .WithName("CopySharedMenu")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<MenuShareResponse>, NotFound, UnauthorizedHttpResult>> Share(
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

        var menu = await db.SavedMenus.FirstOrDefaultAsync(
            candidate => candidate.Id == id && candidate.UserId == userId,
            cancellationToken);

        if (menu is null)
        {
            return TypedResults.NotFound();
        }

        menu.ShareToken ??= NewToken();
        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.Ok(new MenuShareResponse(menu.ShareToken));
    }

    private static async Task<Results<NoContent, NotFound, UnauthorizedHttpResult>> Revoke(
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

        var menu = await db.SavedMenus.FirstOrDefaultAsync(
            candidate => candidate.Id == id && candidate.UserId == userId,
            cancellationToken);

        if (menu is null)
        {
            return TypedResults.NotFound();
        }

        menu.ShareToken = null;
        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.NoContent();
    }

    private static async Task<Results<Ok<SavedMenuResponse>, NotFound, UnauthorizedHttpResult>> GetShared(
        string token,
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var menu = await FindByTokenAsync(db, token, cancellationToken);

        if (menu is null)
        {
            return TypedResults.NotFound();
        }

        return TypedResults.Ok(SavedMenuMapping.ToResponse(
            menu,
            userId.Value,
            new MenuProgressResponse(0, 0, 0, [])));
    }

    private static async Task<Results<Created<SavedMenuResponse>, NotFound, UnauthorizedHttpResult>> Copy(
        string token,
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

        var source = await FindByTokenAsync(db, token, cancellationToken);

        if (source is null)
        {
            return TypedResults.NotFound();
        }

        var copy = new SavedMenu
        {
            Id = Guid.NewGuid(),
            UserId = userId.Value,
            Title = source.Title,
            StartDate = UserTime.Today(http, clock),
            DaysCount = source.DaysCount,
            AverageKcal = source.AverageKcal,
            Data = source.Data,
            CreatedAt = clock.GetUtcNow(),
        };

        db.SavedMenus.Add(copy);
        await db.SaveChangesAsync(cancellationToken);

        var progress = await MenuProgressCalculator.ComputeAsync(
            db,
            userId.Value,
            copy,
            cancellationToken);

        return TypedResults.Created(
            $"/api/v1/menus/{copy.Id}",
            SavedMenuMapping.ToResponse(copy, userId.Value, progress));
    }

    private static Task<SavedMenu?> FindByTokenAsync(
        NormaDbContext db,
        string token,
        CancellationToken cancellationToken)
    {
        var value = token.Trim();

        if (value.Length is < 20 or > 64)
        {
            return Task.FromResult<SavedMenu?>(null);
        }

        return db.SavedMenus
            .AsNoTracking()
            .Include(menu => menu.User)
            .FirstOrDefaultAsync(menu => menu.ShareToken == value, cancellationToken);
    }

    private static string NewToken() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32))
            .Replace('+', '-')
            .Replace('/', '_')
            .TrimEnd('=');
}
