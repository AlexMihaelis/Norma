using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Core.Menu;
using Norma.Core.Nutrition;
using Norma.Core.Recipes;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Загрузка рецептов пользователя в форму, которая нужна генератору: КБЖУ на
/// 100 г, вес блюда, метки, аллергены и состав для списка покупок.
/// </summary>
internal static class MenuRecipeLoader
{
    public static async Task<IReadOnlyList<MenuRecipe>> LoadAsync(
        NormaDbContext db,
        Guid userId,
        CancellationToken cancellationToken)
    {
        var recipes = await db.Recipes
            .AsNoTracking()
            .AsSplitQuery()
            .Include(recipe => recipe.Ingredients)
            .ThenInclude(ingredient => ingredient.Food)
            .ThenInclude(food => food!.Names)
            .Include(recipe => recipe.Tags)
            .Where(recipe => recipe.UserId == userId || recipe.IsPublic)
            .ToListAsync(cancellationToken);

        var result = new List<MenuRecipe>();

        foreach (var recipe in recipes)
        {
            var menuRecipe = ToMenuRecipe(recipe);

            if (menuRecipe is not null)
            {
                result.Add(menuRecipe);
            }
        }

        return result;
    }

    private static MenuRecipe? ToMenuRecipe(Recipe recipe)
    {
        if (recipe.Ingredients.Count == 0)
        {
            return null;
        }

        var ingredients = new List<RecipeIngredient>();

        foreach (var ingredient in recipe.Ingredients)
        {
            if (ingredient.Food is null || ingredient.Grams <= 0)
            {
                return null;
            }

            ingredients.Add(ingredient);
        }

        RecipeTotals totals;

        try
        {
            totals = RecipeMath.Compute(ingredients.Select(ingredient => new RecipeLine(
                new NutritionValues(
                    ingredient.Food!.KcalPer100g,
                    ingredient.Food.ProteinPer100g,
                    ingredient.Food.FatPer100g,
                    ingredient.Food.CarbsPer100g),
                ingredient.Grams)));
        }
        catch (ArgumentException)
        {
            return null;
        }

        var per100 = HasManual(recipe)
            ? new NutritionValues(
                recipe.ManualKcalPer100g!.Value,
                recipe.ManualProteinPer100g!.Value,
                recipe.ManualFatPer100g!.Value,
                recipe.ManualCarbsPer100g!.Value)
            : totals.Per100;

        var (allergens, unknown) = AllergenCatalog.Resolve(ingredients);

        var tags = recipe.Tags
            .Select(link => Enum.TryParse<RecipeTag>(link.Tag, ignoreCase: true, out var tag) && Enum.IsDefined(tag)
                ? (RecipeTag?)tag
                : null)
            .Where(tag => tag is not null)
            .Select(tag => tag!.Value)
            .Distinct()
            .ToList();

        var lines = ingredients
            .Select(ingredient => new MenuIngredient(
                ingredient.FoodId,
                PrimaryName(ingredient.Food!),
                ingredient.Grams,
                ingredient.Food!.BaseUnit == FoodUnit.Milliliter))
            .ToList();

        return new MenuRecipe(
            recipe.Id,
            recipe.Name,
            totals.Grams,
            per100.Kcal,
            per100.Protein,
            per100.Fat,
            per100.Carbs,
            tags,
            allergens,
            unknown,
            lines);
    }

    private static bool HasManual(Recipe recipe) =>
        recipe.ManualKcalPer100g is not null
        && recipe.ManualProteinPer100g is not null
        && recipe.ManualFatPer100g is not null
        && recipe.ManualCarbsPer100g is not null;

    private static string PrimaryName(Food food) =>
        food.Names.FirstOrDefault(name => name.IsPrimary)?.Name
        ?? food.Names.FirstOrDefault()?.Name
        ?? "Продукт";
}
