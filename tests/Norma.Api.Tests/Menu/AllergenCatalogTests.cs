using Norma.Api.Data.Entities;
using Norma.Api.Features.Menu;

namespace Norma.Api.Tests.Menu;

/// <summary>
/// Аллергены по названиям: правила не должны путать печень с печеньем, а
/// сельдерей с сельдью, и обязаны отсекать блюда с неизвестным составом.
/// </summary>
public sealed class AllergenCatalogTests
{
    [Fact]
    public void Detect_finds_common_allergens()
    {
        Assert.Contains("milk", AllergenCatalog.Detect("Молоко 2,5%"));
        Assert.Contains("milk", AllergenCatalog.Detect("Сыр пармезан"));
        Assert.Contains("gluten", AllergenCatalog.Detect("Хлеб белый"));
        Assert.Contains("gluten", AllergenCatalog.Detect("Овсяные хлопья"));
        Assert.Contains("peanuts", AllergenCatalog.Detect("Арахис"));
        Assert.Contains("nuts", AllergenCatalog.Detect("Миндаль"));
        Assert.Contains("fish", AllergenCatalog.Detect("Лосось"));
        Assert.Contains("seafood", AllergenCatalog.Detect("Креветки"));
        Assert.Contains("soy", AllergenCatalog.Detect("Тофу"));
        Assert.Contains("sesame", AllergenCatalog.Detect("Кунжут"));
        Assert.Contains("mustard", AllergenCatalog.Detect("Горчица"));
        Assert.Contains("celery", AllergenCatalog.Detect("Сельдерей стебель"));
    }

    [Fact]
    public void Detect_does_not_mix_liver_herring_and_celery()
    {
        Assert.DoesNotContain("gluten", AllergenCatalog.Detect("Печень говяжья"));
        Assert.DoesNotContain("fish", AllergenCatalog.Detect("Сельдерей стебель"));
        Assert.Contains("fish", AllergenCatalog.Detect("Сельдь"));
    }

    [Fact]
    public void Detect_handles_prepared_dishes_with_hidden_ingredients()
    {
        Assert.Contains("gluten", AllergenCatalog.Detect("Блины"));
        Assert.Contains("eggs", AllergenCatalog.Detect("Блины"));
        Assert.Contains("milk", AllergenCatalog.Detect("Блины"));
        Assert.Contains("fish", AllergenCatalog.Detect("Салат цезарь"));
        Assert.Contains("sesame", AllergenCatalog.Detect("Хумус"));
    }

    [Fact]
    public void Plant_milk_is_not_cow_milk()
    {
        var soy = AllergenCatalog.Detect("Молоко соевое");
        var almond = AllergenCatalog.Detect("Молоко миндальное");

        Assert.Contains("soy", soy);
        Assert.DoesNotContain("milk", soy);

        Assert.Contains("nuts", almond);
        Assert.DoesNotContain("milk", almond);
    }

    [Fact]
    public void Resolve_marks_user_and_off_products_as_unknown()
    {
        var ingredients = new List<RecipeIngredient>
        {
            Ingredient(FoodSource.Seed, new FoodName { Name = "Молоко 2,5%" }),
            Ingredient(FoodSource.User, new FoodName { Name = "Свой продукт" }),
        };

        var (allergens, unknown) = AllergenCatalog.Resolve(ingredients);

        Assert.True(unknown);
        Assert.Contains("milk", allergens);
    }

    private static RecipeIngredient Ingredient(FoodSource source, FoodName foodName)
    {
        var food = new Food
        {
            Id = Guid.NewGuid(),
            Source = source,
            KcalPer100g = 100,
            Names = [foodName],
        };

        foodName.Food = food;
        foodName.FoodId = food.Id;
        foodName.Locale = "ru";
        foodName.IsPrimary = true;

        return new RecipeIngredient
        {
            Id = Guid.NewGuid(),
            FoodId = food.Id,
            Food = food,
            Grams = 100,
        };
    }
}
