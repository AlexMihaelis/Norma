using System.Security.Claims;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth;

namespace Norma.Api.Features.Foods.Portions;

/// <summary>Добавление порции к продукту. Повторная порция с тем же именем не плодит дубль.</summary>
public static class AddPortionEndpoint
{
    private const int MinNameLength = 2;
    private const int MaxNameLength = 50;
    private const double MinAmount = 0.1;
    private const double MaxAmount = 5000;

    public static IEndpointRouteBuilder MapAddPortion(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/foods/{foodId:guid}/portions", Handle)
            .WithName("AddPortion")
            .RequireAuthorization();

        return endpoints;
    }

    private static async Task<Results<Created<PortionResponse>, Ok<PortionResponse>, ValidationProblem, NotFound, UnauthorizedHttpResult>> Handle(
        Guid foodId,
        AddPortionRequest? request,
        ClaimsPrincipal principal,
        NormaDbContext db,
        TimeProvider clock,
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

        var errors = new Dictionary<string, string[]>();
        var name = request?.Name?.Trim();

        if (name is null || name.Length < MinNameLength || name.Length > MaxNameLength)
        {
            errors["name"] = [$"Название порции - от {MinNameLength} до {MaxNameLength} символов."];
        }

        if (request?.Amount is not double amount || amount < MinAmount || amount > MaxAmount)
        {
            errors["amount"] = [$"В порции должно быть от {MinAmount} до {MaxAmount} граммов или миллилитров."];
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var portion = new FoodPortion
        {
            Id = Guid.NewGuid(),
            UserId = userId.Value,
            FoodId = foodId,
            Name = name!,
            Amount = Math.Round(request!.Amount!.Value, 1),
            CreatedAt = clock.GetUtcNow(),
        };

        db.FoodPortions.Add(portion);

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (IsUniqueViolation(exception))
        {
            // Такая порция уже есть: отдаем существующую, чтобы двойной клик не ругался.
            db.Entry(portion).State = EntityState.Detached;

            var existing = await db.FoodPortions
                .AsNoTracking()
                .FirstAsync(
                    candidate => candidate.UserId == userId.Value
                        && candidate.FoodId == foodId
                        && candidate.Name == name,
                    cancellationToken);

            return TypedResults.Ok(ToResponse(existing));
        }

        return TypedResults.Created($"/api/v1/foods/{foodId}/portions/{portion.Id}", ToResponse(portion));
    }

    private static PortionResponse ToResponse(FoodPortion portion) =>
        new(portion.Id, portion.FoodId, portion.Name, portion.Amount);

    private static bool IsUniqueViolation(DbUpdateException exception) =>
        exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation };
}
