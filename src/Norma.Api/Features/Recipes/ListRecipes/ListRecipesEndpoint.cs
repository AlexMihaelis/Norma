using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Features.Auth;
using Norma.Core.Recipes;

namespace Norma.Api.Features.Recipes.ListRecipes;

/// <summary>
/// Срез «список рецептов»: свои рецепты, сначала новые. Фильтры - поиск по
/// названию, метка, автоматическая метка и «только избранное». <c>scope</c>
/// выбирает свой список, чужие публичные («Общие») или все доступные рецепты -
/// последнее нужно дневнику и редактору меню.
/// </summary>
public static class ListRecipesEndpoint
{
    /// <summary>Потолок списка: рецептов у человека десятки, а не тысячи.</summary>
    private const int MaxItems = 200;

    public static IEndpointRouteBuilder MapListRecipes(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/recipes", Handle)
            .WithName("ListRecipes")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<RecipeListResponse>, ValidationProblem, UnauthorizedHttpResult>> Handle(
        string? q,
        string? tag,
        string? autoTag,
        bool? favorite,
        string? scope,
        ClaimsPrincipal principal,
        NormaDbContext db,
        CancellationToken cancellationToken)
    {
        var userId = principal.GetUserId();

        if (userId is null)
        {
            return TypedResults.Unauthorized();
        }

        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        var listScope = string.IsNullOrWhiteSpace(scope) ? "mine" : scope.Trim().ToLowerInvariant();

        if (listScope is not ("mine" or "public" or "all"))
        {
            errors["scope"] = ["Неизвестный список: нужен mine, public или all."];
        }

        var manualTag = default(RecipeTag?);
        var automaticTag = default(RecipeAutoTag?);

        if (!string.IsNullOrWhiteSpace(tag))
        {
            manualTag = RecipeTagCatalog.ParseManual(tag);

            if (manualTag is null)
            {
                errors["tag"] = [$"Неизвестная метка: {tag}."];
            }
        }

        if (!string.IsNullOrWhiteSpace(autoTag))
        {
            automaticTag = RecipeTagCatalog.ParseAuto(autoTag);

            if (automaticTag is null)
            {
                errors["autoTag"] = [$"Неизвестная автоматическая метка: {autoTag}."];
            }
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var query = listScope switch
        {
            // «Общие» - все публичные рецепты, включая свои: если автор открыл
            // рецепт, он должен видеть его там же, где его видят другие.
            "public" => db.Recipes.Where(recipe => recipe.IsPublic),
            "all" => db.Recipes.Where(recipe => recipe.UserId == userId || recipe.IsPublic),
            _ => db.Recipes.Where(recipe => recipe.UserId == userId),
        };

        var search = q?.Trim();

        if (!string.IsNullOrWhiteSpace(search))
        {
            // ILIKE, а не LIKE: «борщ» должен находить «Борщ».
            query = query.Where(recipe => EF.Functions.ILike(recipe.Name, $"%{search}%"));
        }

        if (manualTag is not null)
        {
            var code = manualTag.Value.ToString();

            query = query.Where(recipe => recipe.Tags.Any(link => link.Tag == code));
        }

        if (favorite is true && listScope == "mine")
        {
            query = query.Where(recipe => recipe.IsFavorite);
        }

        var recipes = await query
            .AsNoTracking()
            .WithComposition()
            .OrderByDescending(recipe => recipe.CreatedAt)
            .Take(MaxItems)
            .ToListAsync(cancellationToken);

        var summaries = recipes.Select(recipe => RecipeMapping.ToSummary(recipe, userId.Value));

        // Автоматическая метка считается по составу, поэтому фильтр идет после
        // загрузки: в SQL ее не выразить без дублирования правил.
        if (automaticTag is not null)
        {
            var code = automaticTag.Value.ToString();

            summaries = summaries.Where(summary => summary.AutoTags.Contains(code));
        }

        return TypedResults.Ok(new RecipeListResponse(summaries.ToList()));
    }
}
