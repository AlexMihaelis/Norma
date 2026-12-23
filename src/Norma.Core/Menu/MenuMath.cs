using Norma.Core.Recipes;

namespace Norma.Core.Menu;

/// <summary>Прием пищи в меню: завтрак, обед, ужин или перекус.</summary>
public enum MenuMeal
{
    Breakfast,
    MorningSnack,
    Lunch,
    AfternoonSnack,
    Dinner,
    EveningSnack,
}

/// <summary>Продукт в составе рецепта для списка покупок.</summary>
public sealed record MenuIngredient(Guid FoodId, string Name, double Grams, bool IsLiquid);

/// <summary>
/// Рецепт, пригодный для меню: КБЖУ на 100 г, вес всего блюда, метки, аллергены
/// и состав. Аллергены уже посчитаны по продуктам каталога.
/// </summary>
public sealed record MenuRecipe(
    Guid Id,
    string Name,
    double Grams,
    double KcalPer100g,
    double ProteinPer100g,
    double FatPer100g,
    double CarbsPer100g,
    IReadOnlyList<RecipeTag> Tags,
    IReadOnlyList<string> Allergens,
    bool AllergensUnknown,
    IReadOnlyList<MenuIngredient> Ingredients,
    bool IsLiquid = false,
    bool IsPortionFixed = false);

/// <summary>Дневная цель по калориям и БЖУ.</summary>
public sealed record MenuTarget(double Kcal, double ProteinG, double FatG, double CarbsG);

/// <summary>
/// Запрос генерации меню. <paramref name="Meals"/> - приемы, которые нужны
/// пользователю: если пусто или null, берутся все шесть.
/// </summary>
public sealed record MenuRequest(
    IReadOnlyList<MenuRecipe> Recipes,
    MenuTarget Target,
    int Days,
    IReadOnlyList<string> ExcludedAllergens,
    int Seed = 0,
    IReadOnlyList<MenuMeal>? Meals = null);

/// <summary>Блюдо в меню: рецепт и подобранная граммовка.</summary>
public sealed record MenuDish(
    Guid SourceId,
    string Name,
    double Grams,
    double Kcal,
    double ProteinG,
    double FatG,
    double CarbsG,
    bool IsLiquid = false);

/// <summary>Строка меню: прием и блюдо.</summary>
public sealed record MenuMealEntry(MenuMeal Meal, MenuDish Dish);

/// <summary>Один день меню с итогами.</summary>
public sealed record MenuDay(
    int DayNumber,
    IReadOnlyList<MenuMealEntry> Meals,
    double Kcal,
    double ProteinG,
    double FatG,
    double CarbsG);

/// <summary>Строка списка покупок: продукт и сколько его нужно на все меню.</summary>
public sealed record MenuShoppingItem(Guid FoodId, string Name, double Grams, bool IsLiquid);

/// <summary>Готовое меню: дни, покупки, средние значения и честная оценка.</summary>
public sealed record MenuResult(
    bool FitsCorridor,
    bool MeetsVariety,
    string? Message,
    IReadOnlyList<MenuDay> Days,
    IReadOnlyList<MenuShoppingItem> ShoppingList,
    double AverageKcal,
    double AverageProteinG,
    double AverageFatG,
    double AverageCarbsG,
    int DistinctRecipes,
    int VarietyTarget);

/// <summary>Блюдо, которое пользователь выбрал в свой день меню.</summary>
public sealed record MenuDraftMeal(MenuMeal Meal, Guid RecipeId);

/// <summary>Свой день меню: четыре приема с выбранными рецептами.</summary>
public sealed record MenuDraftDay(int DayNumber, IReadOnlyList<MenuDraftMeal> Meals);

/// <summary>Своё меню: рецепты пользователя, цель и выбранные блюда по дням.</summary>
public sealed record MenuDraftRequest(
    IReadOnlyList<MenuRecipe> Recipes,
    MenuTarget Target,
    IReadOnlyList<MenuDraftDay> Days);

/// <summary>
/// Генератор меню на день или неделю: жадный подбор блюд по приемам с локальной
/// починкой. Доли калорий на приемы фиксированные, порции подгоняются под долю
/// дня; если в коридор не уложиться - возвращается ближайший вариант и честное
/// объяснение, чего не хватило.
/// </summary>
/// <remarks>
/// Чистая функция: рецепты, цель и аллергены приходят параметрами. Калории в
/// коридоре ±10% от цели дня, каждый макрос - ±20%. Разнообразие: не меньше
/// max(4, дней × 2) разных рецептов, если столько вообще есть.
/// </remarks>
public static class MenuMath
{
    public const int MinDays = 1;
    public const int MaxDays = 7;

    public const double KcalTolerance = 0.10;
    public const double MacroTolerance = 0.20;

    // Разумные потолки порции: рецепт в seed-наборе может быть кастрюлей на
    // несколько человек, и растягивать её до цели приема нельзя.
    private const double MainPortionLimitGrams = 450;
    private const double SnackPortionLimitGrams = 250;

    private static readonly (MenuMeal Meal, double Share)[] Slots =
    [
        (MenuMeal.Breakfast, 0.25),
        (MenuMeal.MorningSnack, 0.075),
        (MenuMeal.Lunch, 0.275),
        (MenuMeal.AfternoonSnack, 0.075),
        (MenuMeal.Dinner, 0.275),
        (MenuMeal.EveningSnack, 0.05),
    ];

    /// <summary>
    /// Считает своё меню: пользователь сам выбрал рецепты на приемы, порции и
    /// итоги считаются теми же правилами, что у рекомендаций. Так вердикт и
    /// список покупок выглядят одинаково в обоих режимах.
    /// </summary>
    public static MenuResult BuildDraft(MenuDraftRequest request)
    {
        ArgumentNullException.ThrowIfNull(request);
        ArgumentNullException.ThrowIfNull(request.Recipes);
        ArgumentNullException.ThrowIfNull(request.Target);
        ArgumentNullException.ThrowIfNull(request.Days);

        if (request.Target.Kcal <= 0)
        {
            return Empty("Цель по калориям должна быть больше нуля.");
        }

        var byId = request.Recipes.ToDictionary(recipe => recipe.Id);
        var days = new List<MenuDay>();
        var usedDistinct = new HashSet<Guid>();

        foreach (var draftDay in request.Days.OrderBy(day => day.DayNumber))
        {
            var choices = new List<Choice>();

            foreach (var (meal, share) in Slots)
            {
                var selected = draftDay.Meals
                    .Where(item => item.Meal == meal)
                    .Select(item => byId.TryGetValue(item.RecipeId, out var recipe) ? recipe : null)
                    .ToList();

                // Прием можно не заполнять: в меню попадут только выбранные блюда.
                if (selected.Count == 0)
                {
                    continue;
                }

                if (selected.Any(recipe => recipe is null))
                {
                    return Empty("Один из выбранных рецептов не найден.");
                }

                choices.AddRange(BuildMealChoices(
                    meal,
                    selected.Select(recipe => recipe!).ToList(),
                    request.Target.Kcal * share));

                foreach (var recipe in selected)
                {
                    usedDistinct.Add(recipe!.Id);
                }
            }

            if (choices.Count == 0)
            {
                return Empty($"В дне {draftDay.DayNumber} нет ни одного блюда.");
            }

            var metrics = Totals(choices.Select(choice => choice.Dish));

            days.Add(new MenuDay(
                draftDay.DayNumber,
                choices.Select(choice => new MenuMealEntry(choice.Meal, choice.Dish)).ToList(),
                metrics.Kcal,
                metrics.Protein,
                metrics.Fat,
                metrics.Carbs));
        }

        if (days.Count == 0)
        {
            return Empty("В своем меню нет ни одного дня.");
        }

        var varietyTarget = Math.Min(byId.Count, Math.Max(4, days.Count * 2));
        var meetsVariety = usedDistinct.Count >= varietyTarget;
        var corridor = CheckCorridor(days, request.Target);
        var shopping = BuildShoppingList(days, request.Recipes);

        var average = new
        {
            Kcal = days.Average(day => day.Kcal),
            Protein = days.Average(day => day.ProteinG),
            Fat = days.Average(day => day.FatG),
            Carbs = days.Average(day => day.CarbsG),
        };

        return new MenuResult(
            corridor.Fits,
            meetsVariety,
            // Своё меню человек собрал сам: не читаем нотаций про разнообразие,
            // только честно показываем, попал ли он в коридор.
            BuildMessage(corridor, meetsVariety: true, usedDistinct.Count, varietyTarget),
            days,
            shopping,
            average.Kcal,
            average.Protein,
            average.Fat,
            average.Carbs,
            usedDistinct.Count,
            varietyTarget);
    }

    public static MenuResult Generate(MenuRequest request)
    {        ArgumentNullException.ThrowIfNull(request);
        ArgumentNullException.ThrowIfNull(request.Recipes);
        ArgumentNullException.ThrowIfNull(request.Target);
        ArgumentNullException.ThrowIfNull(request.ExcludedAllergens);

        if (request.Days is < MinDays or > MaxDays)
        {
            throw new ArgumentOutOfRangeException(
                nameof(request),
                request.Days,
                $"Меню составляется на {MinDays}-{MaxDays} дней.");
        }

        if (request.Target.Kcal <= 0)
        {
            return Empty("Цель по калориям должна быть больше нуля.");
        }

        var excluded = request.ExcludedAllergens
            .Where(code => !string.IsNullOrWhiteSpace(code))
            .Select(code => code.Trim().ToLowerInvariant())
            .ToHashSet(StringComparer.Ordinal);

        var allowed = request.Recipes
            .Where(recipe => recipe.KcalPer100g > 0 && recipe.Grams > 0 && recipe.Ingredients.Count > 0)
            .Where(recipe => excluded.Count == 0
                || (!recipe.AllergensUnknown
                    && !recipe.Allergens.Any(allergen => excluded.Contains(allergen))))
            .ToList();

        if (allowed.Count == 0)
        {
            return Empty(excluded.Count > 0
                ? "После исключения аллергенов не осталось подходящих рецептов."
                : "Нет рецептов с составом - добавь рецепты, и меню появится.");
        }

        var selected = request.Meals is { Count: > 0 }
            ? Slots.Where(slot => request.Meals.Contains(slot.Meal)).ToList()
            : Slots.ToList();

        if (selected.Count == 0)
        {
            return Empty("Выбери хотя бы один прием пищи - иначе меню не из чего собрать.");
        }

        // Пропущенный прием отдаем остальным: доли пересчитываются, чтобы день
        // по-прежнему попадал в цель, а не оставался на 600 ккал без завтрака.
        var shareSum = selected.Sum(slot => slot.Share);
        var slots = selected
            .Select(slot => (slot.Meal, Share: slot.Share / shareSum))
            .ToList();

        var pools = new Dictionary<MenuMeal, List<MenuRecipe>>();

        foreach (var (meal, _) in slots)
        {
            var pool = allowed.Where(recipe => recipe.Tags.Contains(TagOf(meal))).ToList();

            if (pool.Count == 0)
            {
                return Empty($"Нет рецептов с меткой «{MealTitle(meal)}» - отметь хотя бы один рецепт этой меткой.");
            }

            pools[meal] = pool;
        }

        var usages = new Dictionary<Guid, int>();
        var days = new List<MenuDay>();
        var usedDistinct = new HashSet<Guid>();

        for (var dayNumber = 1; dayNumber <= request.Days; dayNumber++)
        {
            var choices = SelectDay(request, pools, usages, slots);

            if (choices is null)
            {
                return Empty("Не хватает рецептов, чтобы собрать день без повторов блюд.");
            }

            foreach (var choice in choices)
            {
                usages[choice.Recipe.Id] = usages.GetValueOrDefault(choice.Recipe.Id) + 1;
                usedDistinct.Add(choice.Recipe.Id);
            }

            var metrics = Totals(choices.Select(choice => choice.Dish));

            days.Add(new MenuDay(
                dayNumber,
                choices.Select(choice => new MenuMealEntry(choice.Meal, choice.Dish)).ToList(),
                metrics.Kcal,
                metrics.Protein,
                metrics.Fat,
                metrics.Carbs));
        }

        var recipesInPools = pools.Values
            .SelectMany(pool => pool)
            .Select(recipe => recipe.Id)
            .Distinct()
            .Count();

        var varietyTarget = Math.Min(recipesInPools, Math.Max(4, request.Days * 2));
        var meetsVariety = usedDistinct.Count >= varietyTarget;

        var corridor = CheckCorridor(days, request.Target);

        var shopping = BuildShoppingList(days, request.Recipes);

        var average = new
        {
            Kcal = days.Average(day => day.Kcal),
            Protein = days.Average(day => day.ProteinG),
            Fat = days.Average(day => day.FatG),
            Carbs = days.Average(day => day.CarbsG),
        };

        var message = BuildMessage(corridor, meetsVariety, usedDistinct.Count, varietyTarget);

        return new MenuResult(
            corridor.Fits,
            meetsVariety,
            message,
            days,
            shopping,
            average.Kcal,
            average.Protein,
            average.Fat,
            average.Carbs,
            usedDistinct.Count,
            varietyTarget);
    }

    private static List<Choice>? SelectDay(
        MenuRequest request,
        Dictionary<MenuMeal, List<MenuRecipe>> pools,
        Dictionary<Guid, int> usages,
        IReadOnlyList<(MenuMeal Meal, double Share)> slots)
    {
        var choices = new List<Choice>();

        foreach (var (meal, share) in slots)
        {
            var slotKcal = request.Target.Kcal * share;
            var candidates = pools[meal]
                .Where(recipe => choices.All(choice => choice.Recipe.Id != recipe.Id))
                .ToList();

            if (candidates.Count == 0)
            {
                return null;
            }

            var best = candidates
                .Select(recipe => new Choice(meal, recipe, MakeMenuDish(meal, recipe, slotKcal)))
                .OrderBy(choice => SlotScore(choice, request.Target, share, usages, (uint)request.Seed))
                .First();

            choices.Add(best);
        }

        // Локальная починка: пробуем заменить каждое блюдо, пока день становится
        // ближе к цели и разнообразнее. Комбинаций немного, перебор по одному слоту дешев.
        for (var pass = 0; pass < 6; pass++)
        {
            var improved = false;

            for (var index = 0; index < choices.Count; index++)
            {
                var current = choices[index];
                var bestScore = DayScore(choices, request.Target, usages, (uint)request.Seed);
                var best = current;

                foreach (var candidate in pools[current.Meal])
                {
                    if (candidate.Id == current.Recipe.Id)
                    {
                        continue;
                    }

                    if (choices
                        .Where((choice, other) => other != index)
                        .Any(choice => choice.Recipe.Id == candidate.Id))
                    {
                        continue;
                    }

                    var proposed = new Choice(
                        current.Meal,
                        candidate,
                        MakeMenuDish(current.Meal, candidate, request.Target.Kcal * ShareFor(current.Meal, slots)));

                    choices[index] = proposed;

                    var score = DayScore(choices, request.Target, usages, (uint)request.Seed);

                    if (score < bestScore - 0.0001)
                    {
                        bestScore = score;
                        best = proposed;
                        improved = true;
                    }
                }

                choices[index] = best;
            }

            if (!improved)
            {
                break;
            }
        }

        // Одно блюдо в приеме может не дотянуть до цели даже полной порцией
        // (суп - это не 4 кг). Добавляем к нему второе и третье блюдо из того же
        // приема, пока не наберем калории или не кончатся разные рецепты.
        var usedInDay = choices.Select(choice => choice.Recipe.Id).ToHashSet();
        var expanded = new List<Choice>();

        foreach (var (meal, share) in slots)
        {
            var baseChoice = choices.First(choice => choice.Meal == meal);
            expanded.Add(baseChoice);
            var remaining = request.Target.Kcal * share - baseChoice.Dish.Kcal;

            for (var extra = 0; extra < 2 && remaining > 80; extra++)
            {
                var candidates = pools[meal]
                    .Where(recipe => !usedInDay.Contains(recipe.Id))
                    .Select(recipe => new Choice(meal, recipe, MakeMenuDish(meal, recipe, remaining)))
                    .ToList();

                if (candidates.Count == 0)
                {
                    break;
                }

                var best = candidates
                    .OrderBy(choice => Math.Abs(choice.Dish.Kcal - remaining)
                        + RepeatPenalty(choice.Recipe.Id, usages) * 0.1)
                    .First();

                expanded.Add(best);
                usedInDay.Add(best.Recipe.Id);
                remaining -= best.Dish.Kcal;
            }
        }

        return expanded;
    }

    private static double ShareFor(
        MenuMeal meal,
        IReadOnlyList<(MenuMeal Meal, double Share)> slots) =>
        slots.First(slot => slot.Meal == meal).Share;

    private static double SlotScore(
        Choice choice,
        MenuTarget target,
        double share,
        Dictionary<Guid, int> usages,
        uint seed)
    {
        var expected = new Nutrition(target.ProteinG * share, target.FatG * share, target.CarbsG * share);
        var actual = new Nutrition(choice.Dish.ProteinG, choice.Dish.FatG, choice.Dish.CarbsG);

        return MacroError(actual, expected)
            + RepeatPenalty(choice.Recipe.Id, usages)
            + Jitter(choice.Recipe.Id, seed);
    }

    private static double DayScore(
        IReadOnlyList<Choice> choices,
        MenuTarget target,
        Dictionary<Guid, int> usages,
        uint seed)
    {
        var totals = Totals(choices.Select(choice => choice.Dish));

        var kcalError = Math.Abs(totals.Kcal - target.Kcal) / Math.Max(target.Kcal, 1);

        // Доли макросов в калориях важнее граммов: при одной цели по ккал белки
        // и жиры должны попасть в свои доли, а не только сумма.
        var macroError = MacroError(
            new Nutrition(totals.Protein, totals.Fat, totals.Carbs),
            new Nutrition(target.ProteinG, target.FatG, target.CarbsG));

        var repeatPenalty = choices.Sum(choice => RepeatPenalty(choice.Recipe.Id, usages));
        var jitter = choices.Sum(choice => Jitter(choice.Recipe.Id, seed));

        return kcalError * 0.5 + macroError + repeatPenalty + jitter;
    }

    /// <summary>
    /// Небольшой детерминированный разброс: при «Пересобрать» новый seed дает
    /// другой вариант меню, но не ломает подбор под коридор.
    /// </summary>
    private static double Jitter(Guid recipeId, uint seed)
    {
        if (seed == 0)
        {
            return 0;
        }

        var hash = 2166136261u;

        foreach (var value in recipeId.ToByteArray())
        {
            hash ^= value;
            hash *= 16777619u;
        }

        hash ^= seed;
        hash *= 16777619u;

        return (hash % 1000) / 1000.0 * 0.04;
    }

    private static double RepeatPenalty(Guid recipeId, Dictionary<Guid, int> usages) =>
        usages.GetValueOrDefault(recipeId) * 0.12;

    private static double MacroError(Nutrition actual, Nutrition target)
    {
        var protein = Math.Abs(actual.Protein - target.Protein) / Math.Max(target.Protein, 1);
        var fat = Math.Abs(actual.Fat - target.Fat) / Math.Max(target.Fat, 1);
        var carbs = Math.Abs(actual.Carbs - target.Carbs) / Math.Max(target.Carbs, 1);

        return (protein + fat + carbs) / 3;
    }

    private static List<Choice> BuildMealChoices(
        MenuMeal meal,
        IReadOnlyList<MenuRecipe> recipes,
        double slotKcal)
    {
        if (recipes.Count == 1)
        {
            var single = recipes[0];

            return
            [
                new Choice(
                    meal,
                    single,
                    single.IsPortionFixed
                        ? MakeDishForGrams(single, single.Grams)
                        : MakeMenuDish(meal, single, slotKcal)),
            ];
        }

        // Несколько блюд в одном приеме: делим калории приема поровну, но не
        // даем одному рецепту уйти больше, чем весь его состав. Остаток после
        // такой «крышки» перераспределяем на остальные блюда.
        var pending = recipes.ToList();
        var choices = new List<Choice>();
        var remaining = slotKcal;

        while (pending.Count > 0 && remaining > 0)
        {
            var share = remaining / pending.Count;
            var capped = pending
                .Where(recipe => GramsForKcal(recipe, share) > MaxPortion(meal, recipe))
                .ToList();

            if (capped.Count == 0)
            {
                choices.AddRange(pending.Select(recipe =>
                    new Choice(meal, recipe, MakeMenuDish(meal, recipe, share))));

                return choices;
            }

            foreach (var recipe in capped)
            {
                var dish = MakeDishForGrams(recipe, MaxPortion(meal, recipe));
                choices.Add(new Choice(meal, recipe, dish));
                remaining -= dish.Kcal;
                pending.Remove(recipe);
            }
        }

        // Если калорий уже не осталось, а блюда остались (например, кофе к
        // сытному завтраку), показываем их минимальной порцией, а не теряем.
        foreach (var recipe in pending)
        {
            var grams = Math.Min(5, recipe.Grams);
            choices.Add(new Choice(meal, recipe, MakeDishForGrams(recipe, grams)));
        }

        return choices;
    }

    private static double GramsForKcal(MenuRecipe recipe, double kcal) =>
        kcal / recipe.KcalPer100g * 100;

    private static double MaxPortion(MenuMeal meal, MenuRecipe recipe) =>
        Math.Min(
            recipe.Grams,
            meal is MenuMeal.MorningSnack or MenuMeal.AfternoonSnack or MenuMeal.EveningSnack
                ? SnackPortionLimitGrams
                : MainPortionLimitGrams);

    private static MenuDish MakeMenuDish(MenuMeal meal, MenuRecipe recipe, double targetKcal)
    {
        var limit = MaxPortion(meal, recipe);
        var grams = Math.Min(targetKcal / recipe.KcalPer100g * 100, limit);
        grams = Math.Min(limit, Math.Round(grams / 5, MidpointRounding.AwayFromZero) * 5);

        if (grams < 5)
        {
            grams = Math.Min(5, limit);
        }

        return MakeDishForGrams(recipe, grams);
    }

    private static MenuDish MakeDishForGrams(MenuRecipe recipe, double grams)
    {
        var factor = grams / 100;

        return new MenuDish(
            recipe.Id,
            recipe.Name,
            grams,
            recipe.KcalPer100g * factor,
            recipe.ProteinPer100g * factor,
            recipe.FatPer100g * factor,
            recipe.CarbsPer100g * factor,
            recipe.IsLiquid);
    }

    private static Nutrition Totals(IEnumerable<MenuDish> dishes)
    {
        var kcal = 0.0;
        var protein = 0.0;
        var fat = 0.0;
        var carbs = 0.0;

        foreach (var dish in dishes)
        {
            kcal += dish.Kcal;
            protein += dish.ProteinG;
            fat += dish.FatG;
            carbs += dish.CarbsG;
        }

        return new Nutrition(protein, fat, carbs, kcal);
    }

    private static CorridorCheck CheckCorridor(IReadOnlyList<MenuDay> days, MenuTarget target)
    {
        var fits = true;
        var worst = 0.0;
        var worstText = string.Empty;

        foreach (var day in days)
        {
            var kcalError = Math.Abs(day.Kcal - target.Kcal) / Math.Max(target.Kcal, 1);

            if (kcalError > KcalTolerance)
            {
                fits = false;

                if (kcalError > worst)
                {
                    worst = kcalError;
                    worstText = $"день {day.DayNumber}: калории {Math.Round(day.Kcal)} при цели {Math.Round(target.Kcal)}";
                }
            }

            CheckMacro(ref fits, ref worst, ref worstText, day.DayNumber, "белки", day.ProteinG, target.ProteinG);
            CheckMacro(ref fits, ref worst, ref worstText, day.DayNumber, "жиры", day.FatG, target.FatG);
            CheckMacro(ref fits, ref worst, ref worstText, day.DayNumber, "углеводы", day.CarbsG, target.CarbsG);
        }

        return new CorridorCheck(fits, worstText);
    }

    private static void CheckMacro(
        ref bool fits,
        ref double worst,
        ref string worstText,
        int dayNumber,
        string title,
        double actual,
        double target)
    {
        var error = Math.Abs(actual - target) / Math.Max(target, 1);

        if (error <= MacroTolerance)
        {
            return;
        }

        fits = false;

        if (error > worst)
        {
            worst = error;
            worstText = $"день {dayNumber}: {title} {Math.Round(actual)} г при цели {Math.Round(target)} г";
        }
    }

    private static string? BuildMessage(
        CorridorCheck corridor,
        bool meetsVariety,
        int distinct,
        int varietyTarget)
    {
        var parts = new List<string>();

        if (!corridor.Fits)
        {
            parts.Add(
                $"Не удалось уложиться в коридор: {corridor.WorstText}. Показан ближайший вариант.");
        }

        if (!meetsVariety)
        {
            parts.Add($"Разных рецептов мало: {distinct} из {varietyTarget}.");
        }

        return parts.Count == 0 ? null : string.Join(" ", parts);
    }

    private static IReadOnlyList<MenuShoppingItem> BuildShoppingList(
        IReadOnlyList<MenuDay> days,
        IReadOnlyList<MenuRecipe> recipes)
    {
        var byId = recipes.ToDictionary(recipe => recipe.Id);
        var totals = new Dictionary<Guid, MenuShoppingItem>();

        foreach (var day in days)
        {
            foreach (var entry in day.Meals)
            {
                var recipe = byId[entry.Dish.SourceId];
                var factor = entry.Dish.Grams / recipe.Grams;

                foreach (var ingredient in recipe.Ingredients)
                {
                    var amount = ingredient.Grams * factor;

                    if (amount <= 0)
                    {
                        continue;
                    }

                    if (totals.TryGetValue(ingredient.FoodId, out var existing))
                    {
                        totals[ingredient.FoodId] = existing with { Grams = existing.Grams + amount };
                    }
                    else
                    {
                        totals[ingredient.FoodId] = new MenuShoppingItem(
                            ingredient.FoodId,
                            ingredient.Name,
                            amount,
                            ingredient.IsLiquid);
                    }
                }
            }
        }

        return totals
            .Values
            .Select(item => item with { Grams = Math.Round(item.Grams, 0, MidpointRounding.AwayFromZero) })
            .OrderBy(item => item.Name, StringComparer.OrdinalIgnoreCase)
            .ToList();
    }

    private static RecipeTag TagOf(MenuMeal meal) => meal switch
    {
        MenuMeal.Breakfast => RecipeTag.Breakfast,
        MenuMeal.Lunch => RecipeTag.Lunch,
        MenuMeal.Dinner => RecipeTag.Dinner,
        _ => RecipeTag.Snack,
    };

    private static string MealTitle(MenuMeal meal) => meal switch
    {
        MenuMeal.Breakfast => "завтрак",
        MenuMeal.MorningSnack => "утренний перекус",
        MenuMeal.Lunch => "обед",
        MenuMeal.AfternoonSnack => "дневной перекус",
        MenuMeal.Dinner => "ужин",
        MenuMeal.EveningSnack => "вечерний перекус",
        _ => "прием",
    };

    private static MenuResult Empty(string message) =>
        new(false, false, message, [], [], 0, 0, 0, 0, 0, 0);

    private readonly record struct Nutrition(
        double Protein,
        double Fat,
        double Carbs,
        double Kcal = 0);

    private readonly record struct Choice(MenuMeal Meal, MenuRecipe Recipe, MenuDish Dish);

    private readonly record struct CorridorCheck(bool Fits, string WorstText);
}
