using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Recipes.ShareRecipe;

/// <summary>
/// Рецепт по ссылке: токен открывает и приватный рецепт, но только вошедшему -
/// ссылка не делает рецепт публичным. Автор для ответа тот же, что у карточки.
/// </summary>
public static class GetSharedRecipeEndpoint
{
    public static IEndpointRouteBuilder MapGetSharedRecipe(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/recipes/shared/{token}", Handle)
            .WithName("GetSharedRecipe")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<RecipeResponse>, NotFound, UnauthorizedHttpResult>> Handle(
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

        var value = token.Trim();

        if (value.Length is < 20 or > 64)
        {
            return TypedResults.NotFound();
        }

        var recipe = await db.Recipes
            .AsNoTracking()
            .Where(candidate => candidate.ShareToken == value)
            .WithComposition()
            .FirstOrDefaultAsync(cancellationToken);

        return recipe is null
            ? TypedResults.NotFound()
            : TypedResults.Ok(RecipeMapping.ToResponse(recipe, userId.Value));
    }
}
