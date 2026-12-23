using Norma.Core.Menu;
using Norma.Core.Recipes;

namespace Norma.Core.Tests.Menu;

/// <summary>
/// Генератор меню: подбор блюд по приемам, порции под цель, аллергены и список
/// покупок. Считается без базы, поэтому проверяем чистые правила.
/// </summary>
public sealed class MenuMathTests
{
    [Fact]
    public void Menu_fits_corridor_and_builds_shopping_list()
    {
        var result = MenuMath.Generate(new MenuRequest(
            [
                Recipe("Овсянка", RecipeTag.Breakfast),
                Recipe("Курица с рисом", RecipeTag.Lunch),
                Recipe("Рыба с овощами", RecipeTag.Dinner),
                Recipe("Йогурт", RecipeTag.Snack),
                Recipe("Яблоко", RecipeTag.Snack),
                Recipe("Орехи", RecipeTag.Snack),
            ],
            new MenuTarget(2000, 100, 70, 200),
            Days: 1,
            ExcludedAllergens: []));

        Assert.True(result.FitsCorridor);
        Assert.True(result.MeetsVariety);
        Assert.Null(result.Message);
        Assert.Single(result.Days);

        var day = result.Days[0];
        Assert.Equal(6, day.Meals.Count);
        Assert.Equal(2000, day.Kcal, precision: 0);
        Assert.Equal("Breakfast", day.Meals[0].Meal.ToString());

        var shopping = Assert.Single(result.ShoppingList);
        Assert.Equal("Тестовый продукт", shopping.Name);
        Assert.Equal(1000, shopping.Grams, precision: 0);
    }

    [Fact]
    public void Allergens_exclude_known_and_unknown_recipes()
    {
        var result = MenuMath.Generate(new MenuRequest(
            [
                Recipe("Овсянка", RecipeTag.Breakfast),
                Recipe("Курица с рисом", RecipeTag.Lunch),
                Recipe("Рыба с овощами", RecipeTag.Dinner),
                Recipe("Йогурт", RecipeTag.Snack),
                Recipe("Яблоко", RecipeTag.Snack),
                Recipe("Орехи", RecipeTag.Snack),
                Recipe("Молочный коктейль", RecipeTag.Snack, allergens: ["milk"]),
                Recipe("Неизвестный батончик", RecipeTag.Snack, unknown: true),
            ],
            new MenuTarget(2000, 100, 70, 200),
            Days: 1,
            ExcludedAllergens: ["milk"]));

        Assert.True(result.FitsCorridor);

        var snacks = result.Days[0].Meals
            .Where(meal => meal.Meal is MenuMeal.MorningSnack or MenuMeal.AfternoonSnack or MenuMeal.EveningSnack)
            .ToList();

        Assert.Equal(3, snacks.Count);
        Assert.DoesNotContain(snacks, snack => snack.Dish.Name is "Молочный коктейль" or "Неизвестный батончик");
    }

    [Fact]
    public void Missing_meal_tag_reports_honest_message()
    {
        var result = MenuMath.Generate(new MenuRequest(
            [
                Recipe("Овсянка", RecipeTag.Breakfast),
                Recipe("Курица с рисом", RecipeTag.Lunch),
                Recipe("Рыба с овощами", RecipeTag.Dinner),
            ],
            new MenuTarget(2000, 100, 70, 200),
            Days: 1,
            ExcludedAllergens: []));

        Assert.Empty(result.Days);
        Assert.Contains("перекус", result.Message, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void Impossible_macro_target_returns_nearest_menu_with_message()
    {
        var result = MenuMath.Generate(new MenuRequest(
            [
                Recipe("Овсянка", RecipeTag.Breakfast, protein: 2, fat: 2, carbs: 35),
                Recipe("Курица с рисом", RecipeTag.Lunch, protein: 2, fat: 2, carbs: 35),
                Recipe("Рыба с овощами", RecipeTag.Dinner, protein: 2, fat: 2, carbs: 35),
                Recipe("Йогурт", RecipeTag.Snack, protein: 2, fat: 2, carbs: 35),
                Recipe("Яблоко", RecipeTag.Snack, protein: 2, fat: 2, carbs: 35),
                Recipe("Орехи", RecipeTag.Snack, protein: 2, fat: 2, carbs: 35),
            ],
            new MenuTarget(2000, 120, 20, 150),
            Days: 1,
            ExcludedAllergens: []));

        Assert.False(result.FitsCorridor);
        Assert.NotNull(result.Message);
        Assert.Contains("коридор", result.Message, StringComparison.OrdinalIgnoreCase);
        Assert.Single(result.Days);
    }

    [Fact]
    public void Custom_draft_uses_selected_recipes_and_builds_shopping_list()
    {
        var breakfast = Recipe("Овсянка", RecipeTag.Breakfast);
        var lunch = Recipe("Курица с рисом", RecipeTag.Lunch);
        var dinner = Recipe("Рыба с овощами", RecipeTag.Dinner);
        var snack = Recipe("Йогурт", RecipeTag.Snack);

        var result = MenuMath.BuildDraft(new MenuDraftRequest(
            [breakfast, lunch, dinner, snack],
            new MenuTarget(2000, 100, 70, 200),
            [
                new MenuDraftDay(1,
                [
                    new MenuDraftMeal(MenuMeal.Breakfast, breakfast.Id),
                    new MenuDraftMeal(MenuMeal.MorningSnack, snack.Id),
                    new MenuDraftMeal(MenuMeal.Lunch, lunch.Id),
                    new MenuDraftMeal(MenuMeal.AfternoonSnack, snack.Id),
                    new MenuDraftMeal(MenuMeal.Dinner, dinner.Id),
                    new MenuDraftMeal(MenuMeal.EveningSnack, snack.Id),
                ]),
            ]));

        Assert.True(result.FitsCorridor);
        Assert.Equal(6, result.Days[0].Meals.Count);
        Assert.Equal("Овсянка", result.Days[0].Meals[0].Dish.Name);
        Assert.Single(result.ShoppingList);
    }

    [Fact]
    public void Custom_draft_allows_several_dishes_in_one_meal()
    {
        var porridge = Recipe("Овсянка", RecipeTag.Breakfast);
        var pancakes = Recipe("Блины", RecipeTag.Breakfast);
        var lunch = Recipe("Курица с рисом", RecipeTag.Lunch);
        var dinner = Recipe("Рыба с овощами", RecipeTag.Dinner);
        var snack = Recipe("Йогурт", RecipeTag.Snack);

        var result = MenuMath.BuildDraft(new MenuDraftRequest(
            [porridge, pancakes, lunch, dinner, snack],
            new MenuTarget(2000, 100, 70, 200),
            [
                new MenuDraftDay(1,
                [
                    new MenuDraftMeal(MenuMeal.Breakfast, porridge.Id),
                    new MenuDraftMeal(MenuMeal.Breakfast, pancakes.Id),
                    new MenuDraftMeal(MenuMeal.MorningSnack, snack.Id),
                    new MenuDraftMeal(MenuMeal.Lunch, lunch.Id),
                    new MenuDraftMeal(MenuMeal.AfternoonSnack, snack.Id),
                    new MenuDraftMeal(MenuMeal.Dinner, dinner.Id),
                    new MenuDraftMeal(MenuMeal.EveningSnack, snack.Id),
                ]),
            ]));

        Assert.Equal(7, result.Days[0].Meals.Count);
        Assert.Equal(
            2,
            result.Days[0].Meals.Count(meal => meal.Meal == MenuMeal.Breakfast));
        Assert.Equal(2000, result.Days[0].Kcal, precision: 0);
    }

    [Fact]
    public void Custom_draft_allows_empty_meals()
    {
        var breakfast = Recipe("Овсянка", RecipeTag.Breakfast);
        var lunch = Recipe("Курица с рисом", RecipeTag.Lunch);

        // Пользователю не обязательно заполнять все шесть приемов: в меню
        // попадут только выбранные блюда, остальные приемы просто пустые.
        var result = MenuMath.BuildDraft(new MenuDraftRequest(
            [breakfast, lunch],
            new MenuTarget(2000, 100, 70, 200),
            [
                new MenuDraftDay(1,
                [
                    new MenuDraftMeal(MenuMeal.Breakfast, breakfast.Id),
                    new MenuDraftMeal(MenuMeal.Lunch, lunch.Id),
                ]),
            ]));

        Assert.Single(result.Days);
        Assert.Equal(2, result.Days[0].Meals.Count);
        Assert.Equal(
            [MenuMeal.Breakfast, MenuMeal.Lunch],
            result.Days[0].Meals.Select(meal => meal.Meal));
        Assert.False(result.FitsCorridor);
    }

    [Fact]
    public void Custom_draft_requires_at_least_one_dish_in_a_day()
    {
        var breakfast = Recipe("Овсянка", RecipeTag.Breakfast);

        var result = MenuMath.BuildDraft(new MenuDraftRequest(
            [breakfast],
            new MenuTarget(2000, 100, 70, 200),
            [new MenuDraftDay(1, [])]));

        Assert.Empty(result.Days);
        Assert.False(string.IsNullOrWhiteSpace(result.Message));
        Assert.Contains("нет ни одного блюда", result.Message, StringComparison.Ordinal);
    }

    [Fact]
    public void Week_has_seven_days_and_respects_unique_recipe_in_day()
    {
        var recipes = new List<MenuRecipe>();

        foreach (var tag in new[] { RecipeTag.Breakfast, RecipeTag.Lunch, RecipeTag.Dinner, RecipeTag.Snack })
        {
            recipes.Add(Recipe($"{tag} 1", tag));
            recipes.Add(Recipe($"{tag} 2", tag));
        }

        recipes.Add(Recipe("Snack 3", RecipeTag.Snack));

        var result = MenuMath.Generate(new MenuRequest(
            recipes,
            new MenuTarget(2000, 100, 70, 200),
            Days: 7,
            ExcludedAllergens: []));

        Assert.Equal(7, result.Days.Count);
        Assert.All(result.Days, day =>
        {
            Assert.Equal(6, day.Meals.Count);
            Assert.Equal(6, day.Meals.Select(meal => meal.Dish.SourceId).Distinct().Count());
        });
    }

    [Fact]
    public void Selected_meals_skip_the_rest_and_keep_the_target()
    {
        var result = MenuMath.Generate(new MenuRequest(
            [
                Recipe("Овсянка", RecipeTag.Breakfast),
                Recipe("Курица с рисом", RecipeTag.Lunch),
                Recipe("Курица с гречкой", RecipeTag.Lunch),
                Recipe("Паста", RecipeTag.Lunch),
                Recipe("Рыба с овощами", RecipeTag.Dinner),
                Recipe("Рыба с картошкой", RecipeTag.Dinner),
                Recipe("Котлеты", RecipeTag.Dinner),
                Recipe("Йогурт", RecipeTag.Snack),
                Recipe("Яблоко", RecipeTag.Snack),
                Recipe("Орехи", RecipeTag.Snack),
            ],
            new MenuTarget(2000, 100, 70, 200),
            Days: 1,
            ExcludedAllergens: [],
            Meals: [MenuMeal.Lunch, MenuMeal.Dinner]));

        var day = Assert.Single(result.Days);
        Assert.True(result.FitsCorridor);
        Assert.DoesNotContain(
            day.Meals,
            meal => meal.Meal is MenuMeal.Breakfast
                or MenuMeal.MorningSnack
                or MenuMeal.AfternoonSnack
                or MenuMeal.EveningSnack);
        Assert.Equal(2000, day.Kcal, precision: 0);
    }

    [Fact]
    public void Same_seed_keeps_the_first_day_when_switching_between_day_and_week()
    {
        var recipes = new List<MenuRecipe>();

        foreach (var tag in new[] { RecipeTag.Breakfast, RecipeTag.Lunch, RecipeTag.Dinner, RecipeTag.Snack })
        {
            recipes.Add(Recipe($"{tag} 1", tag));
            recipes.Add(Recipe($"{tag} 2", tag));
        }

        recipes.Add(Recipe("Snack 3", RecipeTag.Snack));

        var target = new MenuTarget(2000, 100, 70, 200);
        var day = MenuMath.Generate(new MenuRequest(recipes, target, Days: 1, ExcludedAllergens: [], Seed: 42));
        var week = MenuMath.Generate(new MenuRequest(recipes, target, Days: 7, ExcludedAllergens: [], Seed: 42));

        Assert.Equal(
            day.Days[0].Meals.Select(meal => (meal.Meal, meal.Dish.SourceId, meal.Dish.Grams)),
            week.Days[0].Meals.Select(meal => (meal.Meal, meal.Dish.SourceId, meal.Dish.Grams)));
    }

    private static MenuRecipe Recipe(
        string name,
        RecipeTag tag,
        double kcal = 200,
        double protein = 10,
        double fat = 7,
        double carbs = 20,
        string[]? allergens = null,
        bool unknown = false) =>
        new(
            Guid.NewGuid(),
            name,
            300,
            kcal,
            protein,
            fat,
            carbs,
            [tag],
            allergens ?? [],
            unknown,
            [new MenuIngredient(TestFoodId, "Тестовый продукт", 300, IsLiquid: false)]);

    private static readonly Guid TestFoodId = Guid.NewGuid();
}
