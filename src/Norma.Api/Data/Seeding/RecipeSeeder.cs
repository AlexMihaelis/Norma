using Microsoft.EntityFrameworkCore;
using Norma.Api.Data.Entities;
using Norma.Core.Recipes;

namespace Norma.Api.Data.Seeding;

/// <summary>
/// Загружает стартовый набор рецептов каждому пользователю один раз. Отметка
/// <see cref="User.StarterRecipesSeeded"/> не дает рецептам вернуться, если
/// человек их удалил: сид - стартовая помощь, а не навязчивый контент.
/// </summary>
internal static class RecipeSeeder
{
    public static async Task<int> SeedAsync(
        NormaDbContext db,
        TimeProvider clock,
        ILogger logger,
        CancellationToken cancellationToken)
    {
        var users = await db.Users
            .Where(user => !user.StarterRecipesSeeded)
            .ToListAsync(cancellationToken);

        if (users.Count == 0)
        {
            return 0;
        }

        var foodNames = await db.FoodNames
            .Where(name => name.Locale == "ru")
            .Select(name => new { name.Name, name.FoodId })
            .ToListAsync(cancellationToken);

        var foods = new Dictionary<string, Guid>(StringComparer.Ordinal);

        foreach (var name in foodNames)
        {
            foods.TryAdd(name.Name, name.FoodId);
        }

        var now = clock.GetUtcNow();
        var added = 0;

        foreach (var user in users)
        {
            var order = 0;

            foreach (var item in RecipeSeed.Items)
            {
                var ingredients = new List<RecipeIngredient>();
                var complete = true;

                foreach (var line in item.Ingredients)
                {
                    if (!foods.TryGetValue(line.FoodName, out var foodId))
                    {
                        logger.LogWarning(
                            "Рецепт «{Recipe}» пропущен: в каталоге нет продукта «{Food}».",
                            item.Name,
                            line.FoodName);
                        complete = false;
                        break;
                    }

                    ingredients.Add(new RecipeIngredient
                    {
                        Id = Guid.NewGuid(),
                        FoodId = foodId,
                        Grams = line.Grams,
                    });
                }

                if (!complete)
                {
                    continue;
                }

                var recipe = new Recipe
                {
                    Id = Guid.NewGuid(),
                    UserId = user.Id,
                    Name = item.Name,
                    Instructions = item.Instructions,
                    CookingMinutes = item.CookingMinutes,
                    // Разное время, чтобы порядок «сначала новые» был предсказуем.
                    CreatedAt = now.AddSeconds(-order++),
                };

                recipe.Ingredients.AddRange(ingredients);

                foreach (var tag in item.Tags.Distinct())
                {
                    recipe.Tags.Add(new RecipeTagLink
                    {
                        Id = Guid.NewGuid(),
                        Tag = tag.ToString(),
                    });
                }

                db.Recipes.Add(recipe);
                added++;
            }

            user.StarterRecipesSeeded = true;
        }

        await db.SaveChangesAsync(cancellationToken);

        return added;
    }
}
