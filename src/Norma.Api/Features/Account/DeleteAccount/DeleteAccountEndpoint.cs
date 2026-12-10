using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Account.DeleteAccount;

/// <summary>
/// Удаление аккаунта: строки пользователя и все его данные уходят каскадом.
/// Продукты, созданные вручную, остаются в каталоге - у них только обнуляется автор.
/// </summary>
public static class DeleteAccountEndpoint
{
    public static IEndpointRouteBuilder MapDeleteAccount(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapDelete("/me", Handle)
            .WithName("DeleteAccount")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<NoContent, NotFound, UnauthorizedHttpResult>> Handle(
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var user = await db.Users.FirstOrDefaultAsync(
            candidate => candidate.Id == userId.Value,
            cancellationToken);

        if (user is null)
        {
            return TypedResults.NotFound();
        }

        db.Users.Remove(user);
        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.NoContent();
    }
}
