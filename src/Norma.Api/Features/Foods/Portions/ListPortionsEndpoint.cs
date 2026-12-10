using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Foods.Portions;

/// <summary>Порции продукта: подсказки «1 яйцо = 55 г» для быстрого ввода.</summary>
public static class ListPortionsEndpoint
{
    public static IEndpointRouteBuilder MapListPortions(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/foods/{foodId:guid}/portions", Handle)
            .WithName("ListPortions")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<PortionListResponse>, NotFound, UnauthorizedHttpResult>> Handle(
        Guid foodId,
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var foodExists = await db.Foods.AnyAsync(food => food.Id == foodId, cancellationToken);

        if (!foodExists)
        {
            return TypedResults.NotFound();
        }

        var items = await db.FoodPortions
            .AsNoTracking()
            .Where(portion => portion.UserId == userId.Value && portion.FoodId == foodId)
            .OrderBy(portion => portion.Amount)
            .ThenBy(portion => portion.Name)
            .Select(portion => new PortionResponse(portion.Id, portion.FoodId, portion.Name, portion.Amount))
            .ToListAsync(cancellationToken);

        return TypedResults.Ok(new PortionListResponse(items));
    }
}
