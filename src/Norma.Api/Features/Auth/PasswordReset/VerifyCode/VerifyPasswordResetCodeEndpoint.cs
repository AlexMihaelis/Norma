using System.Net.Mail;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;

namespace Norma.Api.Features.Auth.PasswordReset.VerifyCode;

/// <summary>
/// Второй шаг сброса пароля: проверяем код из письма и выдаём короткий билет на
/// смену пароля. Сам новый пароль здесь ещё не спрашиваем.
/// </summary>
public static class VerifyPasswordResetCodeEndpoint
{
    public static IEndpointRouteBuilder MapVerifyPasswordResetCode(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/auth/password/verify", Handle)
            .WithName("VerifyPasswordResetCode")
            .AllowAnonymous();

        return endpoints;
    }

    private static async Task<Results<Ok<VerifyPasswordResetCodeResponse>, ValidationProblem, NotFound<ProblemDetails>>> Handle(
        VerifyPasswordResetCodeRequest? request,
        NormaDbContext db,
        JwtOptions jwt,
        TimeProvider clock,
        CancellationToken cancellationToken)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        var email = request?.Email?.Trim().ToLowerInvariant();
        var code = request?.Code?.Trim();

        if (string.IsNullOrWhiteSpace(email) || !MailAddress.TryCreate(email, out _))
        {
            errors["email"] = ["Нужен корректный email."];
        }

        if (!VerificationCode.IsWellFormed(code))
        {
            errors["code"] = ["Код - шесть цифр из письма."];
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        var row = await db.PasswordResetCodes
            .FirstOrDefaultAsync(item => item.Email == email, cancellationToken);

        if (row is null)
        {
            errors["code"] = ["Код неверный или устарел. Запроси новый."];
            return TypedResults.ValidationProblem(errors);
        }

        var now = clock.GetUtcNow();

        if (now >= row.ExpiresAt)
        {
            errors["code"] = ["Код устарел. Запроси новый."];
            return TypedResults.ValidationProblem(errors);
        }

        if (row.AttemptsLeft <= 0)
        {
            errors["code"] = ["Попытки закончились. Запроси новый код."];
            return TypedResults.ValidationProblem(errors);
        }

        if (!VerificationCode.Matches(row.CodeHash, code!, jwt.Key))
        {
            row.AttemptsLeft -= 1;
            await db.SaveChangesAsync(cancellationToken);

            errors["code"] = row.AttemptsLeft > 0
                ? [$"Неверный код. Осталось попыток: {row.AttemptsLeft}."]
                : ["Неверный код. Попытки закончились - запроси новый."];

            return TypedResults.ValidationProblem(errors);
        }

        // Аккаунт могли удалить, пока код шёл по почте: билет тогда бесполезен.
        if (!await db.Users.AnyAsync(user => user.Email == row.Email, cancellationToken))
        {
            db.PasswordResetCodes.Remove(row);
            await db.SaveChangesAsync(cancellationToken);

            return TypedResults.NotFound(new ProblemDetails
            {
                Title = "Аккаунт не найден",
                Detail = "Похоже, аккаунт удалён. Зарегистрируйся заново.",
                Status = StatusCodes.Status404NotFound,
            });
        }

        var ticket = VerificationCode.NewTicket();

        row.TicketHash = VerificationCode.Hash(ticket, jwt.Key);
        row.TicketExpiresAt = now + VerificationCode.TicketLifetime;

        // Код одноразовый: после подтверждения он больше не пригодится, а новый
        // запрос кода всё равно перезапишет заявку.
        row.AttemptsLeft = 0;

        await db.SaveChangesAsync(cancellationToken);

        return TypedResults.Ok(new VerifyPasswordResetCodeResponse(row.Email, ticket));
    }
}

/// <summary>Тело запроса проверки кода при сбросе пароля.</summary>
public sealed record VerifyPasswordResetCodeRequest(string? Email, string? Code);

/// <summary>Ответ проверки: билет, с которым меняется пароль.</summary>
public sealed record VerifyPasswordResetCodeResponse(string Email, string Ticket);
