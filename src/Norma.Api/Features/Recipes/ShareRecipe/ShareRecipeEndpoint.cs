using System.Security.Claims;
using System.Security.Cryptography;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Recipes.ShareRecipe;

/// <summary>
/// Ссылка «поделиться»: автор выдает рецепту неугадываемый токен и может его
/// отозвать. Ссылка работает и для приватного рецепта - это осознанный доступ
/// по секрету, но открыть его может только вошедший пользователь.
/// </summary>
public static class ShareRecipeEndpoint
{
    public static IEndpointRouteBuilder MapShareRecipe(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/recipes/{id:guid}/share", Share)
            .WithName("ShareRecipe")
            .RequireAuthorization();

        endpoints
            .MapDelete("/recipes/{id:guid}/share", Revoke)
            .WithName("RevokeRecipeShare")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<RecipeShareResponse>, NotFound, UnauthorizedHttpResult>> Share(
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

        var recipe = await db.Recipes.FirstOrDefaultAsync(
            candidate => candidate.Id == id && candidate.UserId == userId,
            cancellationToken);

        if (recipe is null)
        {
            return TypedResults.NotFound();
        }

        // Ссылку не перегенерируем: человек уже мог ее кому-то отправить.
        recipe.ShareToken ??= NewToken();
        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.Ok(new RecipeShareResponse(recipe.ShareToken));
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

        var recipe = await db.Recipes.FirstOrDefaultAsync(
            candidate => candidate.Id == id && candidate.UserId == userId,
            cancellationToken);

        if (recipe is null)
        {
            return TypedResults.NotFound();
        }

        recipe.ShareToken = null;
        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.NoContent();
    }

    /// <summary>32 случайных байта в base64url: в адресе не ломается, подобрать нельзя.</summary>
    private static string NewToken() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32))
            .Replace('+', '-')
            .Replace('/', '_')
            .TrimEnd('=');
}
