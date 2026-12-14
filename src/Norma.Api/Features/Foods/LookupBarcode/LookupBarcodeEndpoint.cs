using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Norma.Api.Data;
using Norma.Api.Features.Auth;
using Norma.Api.Features.Foods.OpenFoodFacts;

namespace Norma.Api.Features.Foods.LookupBarcode;

/// <summary>
/// Срез «продукт по штрихкоду»: сначала ищем в кэше (продукты, уже скачанные из
/// Open Food Facts), при промахе идем в OFF и кладем результат в каталог.
/// </summary>
/// <remarks>
/// Кэш - обычные строки <c>foods</c> с источником <c>OpenFoodFacts</c> и штрихкодом
/// в <c>SourceId</c>: они участвуют в поиске и дневнике наравне с остальными
/// продуктами. Повторный запрос того же штрихкода в сеть не идет.
/// </remarks>
public static class LookupBarcodeEndpoint
{
    public static IEndpointRouteBuilder MapLookupBarcode(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapGet("/foods/barcode/{barcode}", Handle)
            .WithName("LookupBarcode")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<
        Ok<FoodSummary>,
        ValidationProblem,
        UnauthorizedHttpResult,
        NotFound<ProblemDetails>,
        UnprocessableEntity<ProblemDetails>,
        ProblemHttpResult>> Handle(
        string barcode,
        ClaimsPrincipal principal,
        NormaDbContext db,
        IOpenFoodFactsClient openFoodFacts,
        ILoggerFactory loggerFactory,
        CancellationToken cancellationToken)
    {
        if (principal.GetUserId() is null)
        {
            return TypedResults.Unauthorized();
        }

        var digits = BarcodeLookup.Normalize(barcode);

        if (digits is null)
        {
            return TypedResults.ValidationProblem(new Dictionary<string, string[]>
            {
                ["barcode"] =
                [
                    "Штрихкод должен быть 8, 12, 13 или 14 цифр с верной контрольной цифрой. Проверь цифры.",
                ],
            });
        }

        var result = await BarcodeLookup.FindAsync(
            digits,
            db,
            openFoodFacts,
            loggerFactory.CreateLogger("OpenFoodFacts"),
            cancellationToken);

        return result.Status switch
        {
            BarcodeLookupStatus.Found when result.Food is not null => TypedResults.Ok(result.Food),
            BarcodeLookupStatus.NotFound => TypedResults.NotFound(new ProblemDetails
            {
                Title = "Продукт с таким штрихкодом не найден в Open Food Facts.",
                Detail = "Проверь штрихкод или добавь продукт вручную.",
                Status = StatusCodes.Status404NotFound,
            }),
            BarcodeLookupStatus.NoNutrition => TypedResults.UnprocessableEntity(new ProblemDetails
            {
                Title = "В Open Food Facts нет КБЖУ для этого продукта.",
                Detail = "Добавь продукт вручную - так цифры будут точнее.",
                Status = StatusCodes.Status422UnprocessableEntity,
            }),
            BarcodeLookupStatus.NoRussianName => TypedResults.UnprocessableEntity(new ProblemDetails
            {
                Title = "У продукта из Open Food Facts нет русского названия.",
                Detail = "Добавь продукт вручную - так название и КБЖУ будут понятными.",
                Status = StatusCodes.Status422UnprocessableEntity,
            }),
            _ => TypedResults.Problem(
                statusCode: StatusCodes.Status502BadGateway,
                title: "Open Food Facts сейчас недоступен.",
                detail: "Попробуй еще раз позже или добавь продукт вручную."),
        };
    }
}
