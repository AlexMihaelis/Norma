namespace Norma.Api.Features.Auth;

/// <summary>
/// «Сегодня» по часовому поясу клиента. Браузер присылает IANA-пояс в заголовке
/// <c>X-TimeZone</c> (например, Europe/Moscow); без заголовка или с неизвестным
/// поясом считаем по UTC - как было до этой правки.
///
/// Пояс не хранится в профиле: он зависит от устройства, а не от человека, и
/// так не надо мигрировать базу и переключать его руками.
/// </summary>
internal static class UserTime
{
    public const string HeaderName = "X-TimeZone";

    public static DateOnly Today(HttpContext http, TimeProvider clock)
    {
        var zone = Resolve(http.Request.Headers[HeaderName].ToString());

        return zone is null
            ? DateOnly.FromDateTime(clock.GetUtcNow().UtcDateTime)
            : DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), zone).DateTime);
    }

    private static TimeZoneInfo? Resolve(string? id)
    {
        if (string.IsNullOrWhiteSpace(id))
        {
            return null;
        }

        // Windows понимает «Russian Standard Time», браузеры - IANA. Пробуем оба.
        if (TimeZoneInfo.TryFindSystemTimeZoneById(id, out var zone))
        {
            return zone;
        }

        return TimeZoneInfo.TryConvertIanaIdToWindowsId(id, out var windowsId)
            && TimeZoneInfo.TryFindSystemTimeZoneById(windowsId, out zone)
            ? zone
            : null;
    }
}
