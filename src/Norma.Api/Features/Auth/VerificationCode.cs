using System.Globalization;
using System.Security.Cryptography;
using System.Text;

namespace Norma.Api.Features.Auth;

/// <summary>
/// Код подтверждения и билет: общий механизм для регистрации и сброса пароля.
/// Хэш - HMAC на ключе приложения (берём <c>Jwt:Key</c>): дампа базы мало, чтобы
/// подобрать шесть цифр, а коды живут считанные минуты.
/// </summary>
internal static class VerificationCode
{
    public const int Length = 6;

    /// <summary>Сколько живёт код из письма.</summary>
    public const int ValidMinutes = 10;

    /// <summary>Сколько ошибочных вводов принимаем, прежде чем попросить новый код.</summary>
    public const int MaxAttempts = 5;

    /// <summary>Чаще, чем раз в три минуты, письмо не отправляем - как и таймер в интерфейсе.</summary>
    public static readonly TimeSpan ResendCooldown = TimeSpan.FromMinutes(3);

    /// <summary>Срок жизни билета между подтверждением почты и созданием пароля.</summary>
    public static readonly TimeSpan TicketLifetime = TimeSpan.FromMinutes(15);

    /// <summary>Ровно шесть цифр, без ведущего нуля: так проще диктовать и вводить.</summary>
    public static string Generate() =>
        RandomNumberGenerator.GetInt32(100_000, 1_000_000).ToString(CultureInfo.InvariantCulture);

    public static bool IsWellFormed(string? code) =>
        code is not null && code.Length == Length && code.All(char.IsAsciiDigit);

    /// <summary>Билет - 32 случайных байта в base64url: в адресе и логах не ломается.</summary>
    public static string NewTicket() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32))
            .Replace('+', '-')
            .Replace('/', '_')
            .TrimEnd('=');

    public static string Hash(string value, string key) =>
        Convert.ToHexString(HMACSHA256.HashData(Encoding.UTF8.GetBytes(key), Encoding.UTF8.GetBytes(value)));

    /// <summary>Сравнение за постоянное время: по времени ответа не подбирают код посимвольно.</summary>
    public static bool Matches(string hash, string value, string key) =>
        CryptographicOperations.FixedTimeEquals(
            Convert.FromHexString(hash),
            Convert.FromHexString(Hash(value, key)));
}
