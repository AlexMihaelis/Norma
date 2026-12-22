using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Norma.Api.Data;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>
/// Прогресс по меню, которое еще не сохранено в историю: дни присылает клиент,
/// первый день считается сегодняшним. Нужен, чтобы полоса прогресса была видна
/// сразу после сборки меню, а не только после «Сохранить» или «Поделиться».
/// </summary>
public static class MenuProgressEndpoint
{
    public static IEndpointRouteBuilder MapMenuProgress(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/menus/progress", Handle)
            .WithName("MenuProgress")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Ok<MenuProgressResponse>, ValidationProblem, UnauthorizedHttpResult>> Handle(
        MenuProgressRequest? request,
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

        var startDate = request?.StartDate ?? UserTime.Today(http, clock);

        var progress = await MenuProgressCalculator.ComputeAsync(
            db,
            userId.Value,
            request!.Days!,
            startDate,
            cancellationToken);

        return TypedResults.Ok(progress);
    }
}
