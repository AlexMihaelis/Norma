using System.Globalization;
using System.Net.Mail;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth.Email;

namespace Norma.Api.Features.Auth.PasswordReset.RequestCode;

/// <summary>
/// Первый шаг сброса пароля: проверяем, что аккаунт с таким email есть, и
/// отправляем на него код. Пароль меняется только после подтверждения кода -
/// без доступа к почте аккаунт не перехватить.
/// </summary>
public static class RequestPasswordResetCodeEndpoint
{
    public static IEndpointRouteBuilder MapRequestPasswordResetCode(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/auth/password/code", Handle)
            .WithName("RequestPasswordResetCode")
            .AllowAnonymous();

        return endpoints;
    }

    private static async Task<Results<NoContent, ValidationProblem, NotFound<ProblemDetails>, ProblemHttpResult>> Handle(
        PasswordResetCodeRequest? request,
        NormaDbContext db,
        IEmailSender emailSender,
        JwtOptions jwt,
        HttpContext http,
        TimeProvider clock,
        ILoggerFactory loggerFactory,
        CancellationToken cancellationToken)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        var email = request?.Email?.Trim().ToLowerInvariant();

        if (string.IsNullOrWhiteSpace(email) || email.Length > 256 || !MailAddress.TryCreate(email, out _))
        {
            errors["email"] = ["Нужен корректный email."];
        }

        if (errors.Count > 0)
        {
            return TypedResults.ValidationProblem(errors);
        }

        // Регистрация и так отвечает 409 на занятый email, поэтому скрывать
        // существование аккаунта здесь смысла нет: лучше честно сказать, что
        // адрес не тот, чем заставлять ждать письмо, которое не придёт.
        if (!await db.Users.AnyAsync(user => user.Email == email, cancellationToken))
        {
            return TypedResults.NotFound(new ProblemDetails
            {
                Title = "Аккаунт не найден",
                Detail = "С таким email аккаунта нет. Проверь адрес или зарегистрируйся.",
                Status = StatusCodes.Status404NotFound,
            });
        }

        var now = clock.GetUtcNow();

        var row = await db.PasswordResetCodes
            .FirstOrDefaultAsync(item => item.Email == email, cancellationToken);

        // Повторную отправку ограничиваем тем же сроком, что и таймер в интерфейсе.
        if (row is not null)
        {
            var nextAllowed = row.SentAt + VerificationCode.ResendCooldown;

            if (now < nextAllowed)
            {
                var seconds = (int)Math.Ceiling((nextAllowed - now).TotalSeconds);
                http.Response.Headers.RetryAfter = seconds.ToString(CultureInfo.InvariantCulture);

                return TypedResults.Problem(
                    title: "Код уже отправлен",
                    detail: $"Новый код можно запросить через {seconds} с.",
                    statusCode: StatusCodes.Status429TooManyRequests);
            }
        }

        var code = VerificationCode.Generate();

        if (row is null)
        {
            row = new PasswordResetCode
            {
                Id = Guid.NewGuid(),
                Email = email!,
            };

            db.PasswordResetCodes.Add(row);
        }

        // Новый код отменяет прежний билет: если человек начал заново, старый
        // шаг со сменой пароля уже не сработает.
        row.CodeHash = VerificationCode.Hash(code, jwt.Key);
        row.SentAt = now;
        row.ExpiresAt = now.AddMinutes(VerificationCode.ValidMinutes);
        row.AttemptsLeft = VerificationCode.MaxAttempts;
        row.TicketHash = null;
        row.TicketExpiresAt = null;

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            // Параллельный запрос успел завести заявку: для клиента это тот же
            // «код уже отправлен», просто с просьбой подождать.
            return TypedResults.Problem(
                title: "Код уже отправлен",
                detail: "Подожди пару минут и попробуй ещё раз.",
                statusCode: StatusCodes.Status429TooManyRequests);
        }

        try
        {
            await emailSender.SendPasswordResetCodeAsync(
                email!,
                code,
                VerificationCode.ValidMinutes,
                cancellationToken);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            loggerFactory
                .CreateLogger("PasswordResetCode")
                .LogError(exception, "Не удалось отправить код сброса пароля на {Email}.", email);

            // Без письма заявка бесполезна и мешала бы повторить запрос сразу.
            db.PasswordResetCodes.Remove(row);
            await db.SaveChangesAsync(CancellationToken.None);

            return TypedResults.Problem(
                title: "Не удалось отправить письмо",
                detail: "Проверь адрес и попробуй ещё раз.",
                statusCode: StatusCodes.Status502BadGateway);
        }

        return TypedResults.NoContent();
    }
}

/// <summary>Тело запроса кода для сброса пароля.</summary>
public sealed record PasswordResetCodeRequest(string? Email);
