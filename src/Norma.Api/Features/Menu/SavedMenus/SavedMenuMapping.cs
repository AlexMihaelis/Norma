using Norma.Api.Data.Entities;

namespace Norma.Api.Features.Menu.SavedMenus;

/// <summary>Преобразование сохранённого меню в ответ и строку истории.</summary>
internal static class SavedMenuMapping
{
    public static SavedMenuResponse ToResponse(
        SavedMenu menu,
        Guid viewerId,
        MenuProgressResponse progress)
    {
        var isOwn = menu.UserId == viewerId;

        return new SavedMenuResponse(
            menu.Id,
            menu.Title,
            menu.StartDate,
            menu.DaysCount,
            SavedMenuStore.Days(menu),
            isOwn,
            isOwn ? null : SavedMenuStore.AuthorName(menu),
            isOwn && menu.ShareToken is not null,
            progress);
    }

    public static SavedMenuSummary ToSummary(SavedMenu menu) =>
        new(
            menu.Id,
            menu.Title,
            menu.StartDate,
            menu.DaysCount,
            menu.AverageKcal,
            menu.ShareToken is not null,
            menu.CreatedAt);
}
