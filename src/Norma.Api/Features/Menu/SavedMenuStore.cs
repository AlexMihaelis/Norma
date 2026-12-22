using System.Text.Json;
using Norma.Api.Data.Entities;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Снимок меню хранится JSON-ом, поэтому чтение и запись идут через этот класс,
/// а не размазаны по срезам. Формат - те же дни, что отдает API.
/// </summary>
internal static class SavedMenuStore
{
    private static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web);

    public static string Serialize(IReadOnlyList<MenuDayResponse> days) =>
        JsonSerializer.Serialize(days, Options);

    public static IReadOnlyList<MenuDayResponse> Days(SavedMenu menu) =>
        JsonSerializer.Deserialize<List<MenuDayResponse>>(menu.Data, Options) ?? [];

    public static string Title(int days) => days == 1 ? "Меню на день" : "Меню на неделю";

    public static double AverageKcal(IReadOnlyList<MenuDayResponse> days) =>
        days.Count == 0 ? 0 : Math.Round(days.Average(day => day.Kcal));

    /// <summary>Автор для чужого меню: ник, а без него - нейтральная подпись.</summary>
    public static string? AuthorName(SavedMenu menu)
    {
        if (menu.User is null)
        {
            return null;
        }

        var nickname = menu.User.Nickname?.Trim();

        return string.IsNullOrEmpty(nickname) ? "Пользователь" : nickname;
    }
}
