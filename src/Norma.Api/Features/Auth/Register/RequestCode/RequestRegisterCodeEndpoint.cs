using System.Globalization;
using System.Net.Mail;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Auth.Email;

namespace Norma.Api.Features.Auth.Register.RequestCode;

/// <summary>
/// Первый шаг регистрации: проверяем email и отправляем на него код.
/// Пользователь в базе ещё не появляется - до подтверждения кода аккаунта нет.
/// </summary>
public static class RequestRegisterCodeEndpoint
{
    public static IEndpointRouteBuilder MapRequestRegisterCode(this IEndpointRouteBuilder endpoints)
    {
        endpoints
            .MapPost("/auth/register/code", Handle)
            .WithName("RequestRegisterCode")
            .AllowAnonymous();

        return endpoints;
    }

    private static async Task<Results<NoContent, ValidationProblem, Conflict<ProblemDetails>, ProblemHttpResult>> Handle(
        RegisterCodeRequest? request,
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

        if (await db.Users.AnyAsync(user => user.Email == email, cancellationToken))
        {
            return TypedResults.Conflict(new ProblemDetails
            {
                Title = "Этот email уже зарегистрирован",
                Detail = "Войди с паролем или укажи другой адрес.",
                Status = StatusCodes.Status409Conflict,
            });
        }

        var now = clock.GetUtcNow();

        var row = await db.EmailVerificationCodes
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
            row = new EmailVerificationCode
            {
                Id = Guid.NewGuid(),
                Email = email!,
            };

            db.EmailVerificationCodes.Add(row);
        }

        // Новый код отменяет прежний билет: если человек начал заново, старый
        // шаг с паролем уже не сработает.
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
            await emailSender.SendVerificationCodeAsync(
                email!,
                code,
                VerificationCode.ValidMinutes,
                cancellationToken);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            loggerFactory
                .CreateLogger("RegisterCode")
                .LogError(exception, "Не удалось отправить код на {Email}.", email);

            // Без письма заявка бесполезна и мешала бы повторить запрос сразу.
            db.EmailVerificationCodes.Remove(row);
            await db.SaveChangesAsync(CancellationToken.None);

            return TypedResults.Problem(
                title: "Не удалось отправить письмо",
                detail: "Проверь адрес и попробуй ещё раз.",
                statusCode: StatusCodes.Status502BadGateway);
        }

        return TypedResults.NoContent();
    }
}

/// <summary>Тело запроса кода подтверждения.</summary>
public sealed record RegisterCodeRequest(string? Email);
