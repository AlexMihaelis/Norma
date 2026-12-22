using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Data.Seeding;
using Norma.Core.Auth;

namespace Norma.Api.Features.Auth.Register;

/// <summary>
/// Третий шаг регистрации: по билету из подтверждения почты создаём аккаунт с
/// паролем и сразу выдаём JWT. Без билета аккаунт не создать - иначе проверка
/// почты обходилась бы одним запросом.
/// </summary>
public static class RegisterEndpoint
{
    public static IEndpointRouteBuilder MapRegister(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/auth/register", Handle)
            .WithName("Register")
            .AllowAnonymous();

        return endpoints;
    }

    private static async Task<Results<Created<AuthResponse>, ValidationProblem, ProblemHttpResult, Conflict<ProblemDetails>>> Handle(
        RegisterRequest? request,
        NormaDbContext db,
        IPasswordHasher<User> passwordHasher,
        JwtTokenIssuer tokens,
        JwtOptions jwt,
        TimeProvider clock,
        IConfiguration configuration,
        ILoggerFactory loggerFactory,
        CancellationToken cancellationToken)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);
        var ticket = request?.Ticket?.Trim();

        if (string.IsNullOrWhiteSpace(ticket))
        {
            errors["ticket"] = ["Подтверждение почты потеряно - начни регистрацию заново."];
        }

        foreach (var (field, messages) in PasswordPolicy.Validate(request?.Password, request?.PasswordConfirm))
        {
            errors[field] = messages;
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var ticketHash = VerificationCode.Hash(ticket!, jwt.Key);

        var row = await db.EmailVerificationCodes
            .FirstOrDefaultAsync(item => item.TicketHash == ticketHash, cancellationToken);

        var now = clock.GetUtcNow();

        if (row is null || row.TicketExpiresAt is null || now >= row.TicketExpiresAt.Value)
        {
            return TypedResults.Problem(
                title: "Подтверждение устарело",
                detail: "С момента подтверждения почты прошло больше 15 минут. Введи email и получи новый код.",
                statusCode: StatusCodes.Status400BadRequest);
        }

        if (await db.Users.AnyAsync(user => user.Email == row.Email, cancellationToken))
        {
            return TypedResults.Conflict(new ProblemDetails
            {
                Title = "Этот email уже зарегистрирован",
                Detail = "Войди с паролем или укажи другой адрес.",
                Status = StatusCodes.Status409Conflict,
            });
        }

        var entity = new User
        {
            Id = Guid.NewGuid(),
            Email = row.Email,
            CreatedAt = now,
        };

        entity.PasswordHash = passwordHasher.HashPassword(entity, request!.Password!);

        db.Users.Add(entity);

        // Заявку убираем в той же транзакции: билет одноразовый, и email после
        // регистрации в таблице подтверждений не висит.
        db.EmailVerificationCodes.Remove(row);

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException)
        {
            // Параллельный запрос успел израсходовать тот же билет.
            return TypedResults.Conflict(new ProblemDetails
            {
                Title = "Подтверждение уже использовано",
                Detail = "Начни регистрацию заново: введи email и получи новый код.",
                Status = StatusCodes.Status409Conflict,
            });
        }
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            return TypedResults.Conflict(new ProblemDetails
            {
                Title = "Этот email уже зарегистрирован",
                Detail = "Войди с паролем или укажи другой адрес.",
                Status = StatusCodes.Status409Conflict,
            });
        }

        // В Development новому пользователю сразу кладем стартовые рецепты:
        // иначе до следующего перезапуска API список рецептов был бы пустым.
        if (configuration.GetValue<bool>("Database:SeedRecipesOnStartup"))
        {
            await RecipeSeeder.SeedAsync(
                db,
                clock,
                loggerFactory.CreateLogger("RecipeSeed"),
                cancellationToken);
        }

        var token = tokens.Issue(entity.Id, entity.Email);

        return TypedResults.Created("/api/v1/me", new AuthResponse(entity.Id, entity.Email, token));
    }
}

/// <summary>Тело запроса регистрации: билет из подтверждения почты и пароль с повтором.</summary>
public sealed record RegisterRequest(string? Ticket, string? Password, string? PasswordConfirm);
