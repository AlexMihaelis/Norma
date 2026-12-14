using Norma.Api.Data.Entities;

namespace Norma.Api.Features.Menu;

/// <summary>
/// Аллергены продуктов и рецептов для генератора меню. Список поддерживаемых
/// аллергенов - явный; для продуктов стартового набора и USDA они определяются по
/// названию и составу, а свои продукты и Open Food Facts считаются неизвестными
/// (fail-closed: при выбранной аллергии такие блюда в меню не попадут).
/// </summary>
internal static class AllergenCatalog
{
    public static readonly (string Code, string Title)[] Supported =
    [
        ("milk", "Молоко"),
        ("eggs", "Яйца"),
        ("gluten", "Глютен"),
        ("fish", "Рыба"),
        ("seafood", "Морепродукты"),
        ("peanuts", "Арахис"),
        ("nuts", "Орехи"),
        ("soy", "Соя"),
        ("sesame", "Кунжут"),
        ("mustard", "Горчица"),
        ("celery", "Сельдерей"),
    ];

    private static readonly HashSet<string> Codes =
        Supported.Select(item => item.Code).ToHashSet(StringComparer.Ordinal);

    // Блюда, у которых аллерген спрятан в составе и по названию не угадывается.
    private static readonly Dictionary<string, string[]> Prepared = new(StringComparer.Ordinal)
    {
        ["блины"] = ["gluten", "eggs", "milk"],
        ["омлет"] = ["eggs", "milk"],
        ["сырники"] = ["milk", "eggs", "gluten"],
        ["вареники с творогом"] = ["milk", "eggs", "gluten"],
        ["пельмени"] = ["gluten", "eggs"],
        ["котлета говяжья"] = ["gluten", "eggs", "milk"],
        ["пицца маргарита"] = ["gluten", "milk"],
        ["салат оливье"] = ["eggs", "mustard", "gluten"],
        ["салат цезарь"] = ["milk", "eggs", "fish", "gluten", "mustard"],
        ["суп куриный"] = ["gluten"],
        ["каша рисовая на молоке"] = ["milk"],
        ["гречка с маслом"] = ["milk"],
        ["зефир"] = ["eggs"],
        ["пастила"] = ["eggs"],
        ["сосиски"] = ["gluten", "milk", "eggs"],
        ["печенье"] = ["gluten", "milk", "eggs"],
        ["печенье овсяное"] = ["gluten", "milk", "eggs"],
        ["печенье песочное"] = ["gluten", "milk", "eggs"],
        ["вафли"] = ["gluten", "milk", "eggs"],
        ["круассан"] = ["gluten", "milk", "eggs"],
        ["кекс"] = ["gluten", "milk", "eggs"],
        ["маффин"] = ["gluten", "milk", "eggs"],
        ["пончик"] = ["gluten", "milk", "eggs"],
        ["гранола"] = ["gluten", "nuts"],
        ["квас"] = ["gluten"],
        ["песто"] = ["milk", "nuts"],
        ["хумус"] = ["sesame"],
        ["майонез"] = ["eggs", "mustard"],
        ["соевый соус"] = ["soy", "gluten"],
        ["молоко соевое"] = ["soy"],
        ["молоко миндальное"] = ["nuts"],
    };

    public static bool IsSupported(string code) => Codes.Contains(code);

    public static IReadOnlyList<string> SupportedCodes => Codes.OrderBy(code => code, StringComparer.Ordinal).ToList();

    /// <summary>
    /// Аллергены рецепта: объединение аллергенов продуктов. Если хоть один продукт
    /// без проверенных данных (свой или Open Food Facts), рецепт помечается
    /// неизвестным и при выбранной аллергии отсекается целиком.
    /// </summary>
    public static (IReadOnlyList<string> Allergens, bool Unknown) Resolve(IEnumerable<RecipeIngredient> ingredients)
    {
        var allergens = new SortedSet<string>(StringComparer.Ordinal);
        var unknown = false;

        foreach (var ingredient in ingredients)
        {
            var food = ingredient.Food
                ?? throw new InvalidOperationException("Состав рецепта загружен без продукта.");

            if (food.Source is not (FoodSource.Seed or FoodSource.Usda))
            {
                unknown = true;
                continue;
            }

            var name = food.Names.FirstOrDefault(item => item.IsPrimary)?.Name
                ?? food.Names.FirstOrDefault()?.Name
                ?? string.Empty;

            foreach (var allergen in Detect(name))
            {
                allergens.Add(allergen);
            }
        }

        return (allergens.ToList(), unknown);
    }

    /// <summary>Аллергены по названию продукта стартового набора или USDA.</summary>
    public static IReadOnlySet<string> Detect(string name)
    {
        var normalized = Normalize(name);

        if (Prepared.TryGetValue(normalized, out var prepared))
        {
            return prepared.ToHashSet(StringComparer.Ordinal);
        }

        var found = new HashSet<string>(StringComparer.Ordinal);

        if (ContainsAny(normalized, "молок", "молочн", "сливочн", "сливк", "сметан", "творог", "творож",
                "йогурт", "кефир", "ряженк", "простокваш", "пахта", "сгущ", "морожен", "брынза",
                "рикотта", "моцарелл", "пармезан", "чеддер", "камамбер", "гауда",
                "швейцар", "маскарпон", "эмменталь", "топлен")
            || HasWord(normalized, "сыр")
            || HasWord(normalized, "бри")
            || HasWord(normalized, "фета"))
        {
            found.Add("milk");
        }

        if (ContainsAny(normalized, "яйц", "майонез", "зефир", "пастила"))
        {
            found.Add("eggs");
        }

        if (ContainsAny(normalized, "пшенич", "хлеб", "батон", "булочк", "лаваш", "багет", "тортиль",
                "макарон", "лапш", "печенье", "крекер", "сушк", "вафл", "круассан", "кекс",
                "маффин", "пончик", "блин", "пельмен", "вареник", "котлет", "сырник", "пицц",
                "гранол", "овсян", "манн", "полб", "булгур", "кускус", "перлов", "ячнев", "ячмен",
                "ржан"))
        {
            found.Add("gluten");
        }

        if (ContainsAny(normalized, "рыб", "лосос", "треск", "минтай", "тунец", "скумбр",
                "горбуш", "форел", "камбал", "карп", "судак", "палтус", "пикш", "хек",
                "анчоус", "сардин", "угорь", "щук", "окунь", "икра")
            || HasWord(normalized, "сельдь")
            || HasWord(normalized, "сом"))
        {
            found.Add("fish");
        }

        if (ContainsAny(normalized, "кревет", "кальмар", "миди", "устриц", "краб", "гребеш", "осьминог",
                "морепродукт") || HasWord(normalized, "раки"))
        {
            found.Add("seafood");
        }

        if (ContainsAny(normalized, "арахис"))
        {
            found.Add("peanuts");
        }

        if (ContainsAny(normalized, "миндал", "грецк", "кешью", "фундук", "фисташ", "пекан", "бразильск",
                "кедров", "макадами", "каштан", "кокос", "орех"))
        {
            found.Add("nuts");
        }

        if (ContainsAny(normalized, "соев", "соя", "тофу", "темпе", "эдамаме"))
        {
            found.Add("soy");
        }

        if (ContainsAny(normalized, "кунжут", "тахини", "сезам"))
        {
            found.Add("sesame");
        }

        if (ContainsAny(normalized, "горчиц"))
        {
            found.Add("mustard");
        }

        if (ContainsAny(normalized, "сельдерей"))
        {
            found.Add("celery");
        }

        return found;
    }

    private static string Normalize(string value) =>
        string.Join(' ', value
            .ToLowerInvariant()
            .Replace('ё', 'е')
            .Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));

    private static bool ContainsAny(string text, params string[] parts) =>
        parts.Any(part => text.Contains(part, StringComparison.Ordinal));

    private static bool HasWord(string text, string word)
    {
        var index = text.IndexOf(word, StringComparison.Ordinal);

        while (index >= 0)
        {
            var before = index == 0 || !char.IsLetter(text[index - 1]);
            var after = index + word.Length >= text.Length || !char.IsLetter(text[index + word.Length]);

            if (before && after)
            {
                return true;
            }

            index = text.IndexOf(word, index + 1, StringComparison.Ordinal);
        }

        return false;
    }
}
