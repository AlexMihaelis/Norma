using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Foods.Portions;

/// <summary>Удаление своей порции продукта.</summary>
public static class DeletePortionEndpoint
{
    public static IEndpointRouteBuilder MapDeletePortion(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapDelete("/foods/{foodId:guid}/portions/{portionId:guid}", Handle)
            .WithName("DeletePortion")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<NoContent, NotFound, UnauthorizedHttpResult>> Handle(
        Guid foodId,
        Guid portionId,
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var portion = await db.FoodPortions.FirstOrDefaultAsync(
            candidate => candidate.Id == portionId
                && candidate.FoodId == foodId
                && candidate.UserId == userId.Value,
            cancellationToken);

        if (portion is null)
        {
            return TypedResults.NotFound();
        }

        db.FoodPortions.Remove(portion);
        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.NoContent();
    }
}
