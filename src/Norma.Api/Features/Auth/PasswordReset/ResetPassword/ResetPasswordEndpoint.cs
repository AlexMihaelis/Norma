using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Core.Auth;

namespace Norma.Api.Features.Auth.PasswordReset.ResetPassword;

/// <summary>
/// Третий шаг сброса пароля: по билету из подтверждения почты меняем пароль.
/// Билет одноразовый: после успешной смены заявка удаляется, и в старую сессию
/// этот же билет повторно не пройдёт.
/// </summary>
public static class ResetPasswordEndpoint
{
    public static IEndpointRouteBuilder MapResetPassword(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/auth/password/reset", Handle)
            .WithName("ResetPassword")
            .AllowAnonymous();

        return endpoints;
    }

    private static async Task<Results<NoContent, ValidationProblem, ProblemHttpResult, Conflict<ProblemDetails>>> Handle(
        ResetPasswordRequest? request,
        NormaDbContext db,
        IPasswordHasher<User> passwordHasher,
        JwtOptions jwt,
        TimeProvider clock,
        CancellationToken cancellationToken)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);
        var ticket = request?.Ticket?.Trim();

        if (string.IsNullOrWhiteSpace(ticket))
        {
            errors["ticket"] = ["Подтверждение почты потеряно - начни сброс пароля заново."];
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

        var row = await db.PasswordResetCodes
            .FirstOrDefaultAsync(item => item.TicketHash == ticketHash, cancellationToken);

        var now = clock.GetUtcNow();

        if (row is null || row.TicketExpiresAt is null || now >= row.TicketExpiresAt.Value)
        {
            return TypedResults.Problem(
                title: "Подтверждение устарело",
                detail: "С момента подтверждения почты прошло больше 15 минут. Запроси новый код.",
                statusCode: StatusCodes.Status400BadRequest);
        }

        var user = await db.Users
            .FirstOrDefaultAsync(item => item.Email == row.Email, cancellationToken);

        if (user is null)
        {
            db.PasswordResetCodes.Remove(row);
            await db.SaveChangesAsync(cancellationToken);

            return TypedResults.Problem(
                title: "Аккаунт не найден",
                detail: "Похоже, аккаунт удалён. Зарегистрируйся заново.",
                statusCode: StatusCodes.Status404NotFound);
        }

        user.PasswordHash = passwordHasher.HashPassword(user, request!.Password!);

        // Заявку убираем в той же транзакции: билет одноразовый.
        db.PasswordResetCodes.Remove(row);

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateConcurrencyException)
        {
            // Параллельный запрос успел воспользоваться тем же билетом.
            return TypedResults.Conflict(new ProblemDetails
            {
                Title = "Подтверждение уже использовано",
                Detail = "Пароль уже сменили. Войди с новым паролем и не повторяй сброс.",
                Status = StatusCodes.Status409Conflict,
            });
        }

        return TypedResults.NoContent();
    }
}

/// <summary>Тело смены пароля: билет из подтверждения почты и новый пароль с повтором.</summary>
public sealed record ResetPasswordRequest(string? Ticket, string? Password, string? PasswordConfirm);
