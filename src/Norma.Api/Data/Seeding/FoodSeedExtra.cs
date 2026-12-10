using Norma.Api.Data.Entities;

namespace Norma.Api.Data.Seeding;

/// <summary>
/// Расширение стартового набора: овощи, фрукты, молочное, рыба, крупы, готовые блюда.
/// Значения КБЖУ - типичные справочные, ориентировочные: это стартовый каталог, а не
/// выгрузка USDA. Полноценный импорт с кураторскими названиями - отдельная задача.
/// </summary>
internal static class FoodSeedExtra
{
    public static IReadOnlyList<FoodSeedItem> Items { get; } =
    [
        // Овощи и зелень.
        new("Редис", FoodState.Raw, 16, 0.7, 0.1, 3.4, Aliases: ["редиска"]),
        new("Редька", FoodState.Raw, 36, 1.9, 0.2, 6.7),
        new("Сельдерей стебель", FoodState.Raw, 13, 0.9, 0.2, 2.1, Aliases: ["сельдерей"]),
        new("Петрушка", FoodState.Raw, 36, 3.7, 0.4, 7.6),
        new("Укроп", FoodState.Raw, 38, 2.5, 0.5, 6.3),
        new("Салат листовой", FoodState.Raw, 15, 1.4, 0.2, 2.9, Aliases: ["салат"]),
        new("Руккола", FoodState.Raw, 25, 2.6, 0.7, 2.1),
        new("Капуста пекинская", FoodState.Raw, 16, 1.2, 0.2, 2.2),
        new("Капуста цветная", FoodState.Raw, 25, 1.9, 0.3, 5),
        new("Брюссельская капуста", FoodState.Raw, 43, 3.4, 0.3, 9, Aliases: ["брюссельская"]),
        new("Тыква", FoodState.Raw, 26, 1, 0.1, 6.5),
        new("Патиссон", FoodState.Raw, 19, 0.6, 0.1, 4.2),
        new("Спаржа", FoodState.Raw, 20, 2.2, 0.1, 3.9),
        new("Горошек зелёный свежий", FoodState.Raw, 73, 5, 0.4, 14, Aliases: ["зелёный горошек"]),
        new("Горошек зелёный консервированный", FoodState.Unknown, 55, 4, 0.4, 9),
        new("Кукуруза консервированная", FoodState.Unknown, 86, 3, 1.2, 17),
        new("Фасоль стручковая", FoodState.Raw, 31, 1.8, 0.2, 7),
        new("Помидоры черри", FoodState.Raw, 18, 0.9, 0.2, 3.9, Aliases: ["черри"]),
        new("Лук зелёный", FoodState.Raw, 19, 1.3, 0.1, 4.6),
        new("Лук-порей", FoodState.Raw, 61, 1.5, 0.3, 14),
        new("Чеснок", FoodState.Raw, 149, 6.5, 0.5, 30),
        new("Имбирь", FoodState.Raw, 80, 1.8, 0.8, 18),
        new("Авокадо", FoodState.Raw, 160, 2, 14.7, 8.5),

        // Фрукты, ягоды и сухофрукты.
        new("Мандарин", FoodState.Raw, 38, 0.8, 0.3, 8.1, Aliases: ["мандарины"]),
        new("Лимон", FoodState.Raw, 29, 1.1, 0.3, 9.3),
        new("Лайм", FoodState.Raw, 30, 0.7, 0.2, 11),
        new("Персик", FoodState.Raw, 39, 0.9, 0.3, 9.5),
        new("Нектарин", FoodState.Raw, 44, 1.1, 0.3, 10.6),
        new("Абрикос", FoodState.Raw, 48, 0.9, 0.1, 10.8),
        new("Слива", FoodState.Raw, 46, 0.7, 0.3, 9.6, Aliases: ["сливы"]),
        new("Вишня", FoodState.Raw, 52, 0.8, 0.5, 11.3),
        new("Черешня", FoodState.Raw, 50, 1.1, 0.4, 10.6),
        new("Малина", FoodState.Raw, 52, 1.2, 0.7, 11.9),
        new("Черника", FoodState.Raw, 57, 0.7, 0.3, 14.5),
        new("Голубика", FoodState.Raw, 57, 0.7, 0.3, 14.5),
        new("Смородина чёрная", FoodState.Raw, 63, 1.4, 0.4, 15.4, Aliases: ["смородина"]),
        new("Крыжовник", FoodState.Raw, 44, 0.6, 0.2, 12.1),
        new("Киви", FoodState.Raw, 61, 1.1, 0.5, 14.7),
        new("Ананас", FoodState.Raw, 50, 0.5, 0.1, 13.1),
        new("Манго", FoodState.Raw, 60, 0.8, 0.4, 15),
        new("Гранат", FoodState.Raw, 83, 1.7, 1.2, 18.7),
        new("Хурма", FoodState.Raw, 70, 0.6, 0.2, 18.6),
        new("Дыня", FoodState.Raw, 34, 0.6, 0.3, 7.4),
        new("Изюм", FoodState.Unknown, 299, 2.5, 0.5, 79),
        new("Курага", FoodState.Unknown, 241, 3.4, 0.5, 62.6),
        new("Чернослив", FoodState.Unknown, 240, 2.2, 0.5, 63.9),
        new("Финики", FoodState.Unknown, 292, 2.5, 0.4, 69.2),

        // Молочное.
        new("Молоко 3,2%", FoodState.Unknown, 60, 2.9, 3.2, 4.7),
        new("Молоко обезжиренное", FoodState.Unknown, 35, 3.4, 0.2, 4.8),
        new("Кефир 2,5%", FoodState.Unknown, 50, 2.9, 2.5, 4),
        new("Ряженка", FoodState.Unknown, 67, 2.9, 4, 4.1),
        new("Простокваша", FoodState.Unknown, 53, 2.8, 2.5, 4.1),
        new("Творог 0,5%", FoodState.Unknown, 72, 12, 0.5, 3.3),
        new("Творог 9%", FoodState.Unknown, 159, 16, 9, 3),
        new("Сыр российский", FoodState.Unknown, 363, 24, 29, 0.3),
        new("Сыр моцарелла", FoodState.Unknown, 280, 22, 17, 2, Aliases: ["моцарелла"]),
        new("Брынза", FoodState.Unknown, 260, 17, 21, 0.5),
        new("Пармезан", FoodState.Unknown, 392, 35, 26, 3),
        new("Йогурт греческий", FoodState.Unknown, 73, 10, 2, 3.6, Aliases: ["греческий йогурт"]),
        new("Сливки 20%", FoodState.Unknown, 205, 2.5, 20, 3.7),
        new("Сыр сливочный", FoodState.Unknown, 342, 6, 34, 4),
        new("Масло топлёное", FoodState.Unknown, 892, 0.2, 99, 0, Aliases: ["гхи"]),

        // Мясо, рыба, морепродукты.
        new("Куриные крылья", FoodState.Raw, 200, 18, 14, 0),
        new("Куриная печень", FoodState.Raw, 130, 19, 5, 1),
        new("Бедро индейки", FoodState.Raw, 145, 19, 7, 0),
        new("Баранина", FoodState.Raw, 203, 17, 15, 0),
        new("Кролик", FoodState.Raw, 173, 21, 8, 0),
        new("Печень говяжья", FoodState.Raw, 127, 18, 3.6, 2),
        new("Бекон", FoodState.Raw, 500, 15, 50, 0),
        new("Ветчина", FoodState.Unknown, 300, 16, 25, 1),
        new("Скумбрия", FoodState.Raw, 262, 18, 18, 0),
        new("Горбуша", FoodState.Raw, 140, 21, 6, 0),
        new("Минтай", FoodState.Raw, 72, 16, 0.9, 0),
        new("Судак", FoodState.Raw, 84, 18, 0.8, 0),
        new("Карп", FoodState.Raw, 127, 18, 5.6, 0),
        new("Кальмар", FoodState.Raw, 92, 15, 1.4, 2),
        new("Мидии", FoodState.Raw, 86, 12, 2, 3),
        new("Икра красная", FoodState.Unknown, 250, 31, 15, 0),

        // Крупы и бобовые.
        new("Булгур", FoodState.Raw, 342, 12, 1.3, 75),
        new("Кускус", FoodState.Raw, 376, 13, 0.6, 78),
        new("Киноа", FoodState.Raw, 368, 14, 6, 64),
        new("Ячневая крупа", FoodState.Raw, 322, 10, 1.3, 66, Aliases: ["ячка"]),
        new("Гречневая лапша", FoodState.Raw, 350, 12, 1, 71, Aliases: ["соба"]),
        new("Фасоль красная сухая", FoodState.Raw, 298, 22, 1.3, 50),
        new("Чечевица красная", FoodState.Raw, 318, 24, 1.5, 56),
        new("Соя", FoodState.Raw, 364, 36, 20, 30),
        new("Тофу", FoodState.Unknown, 76, 8, 4.8, 1.9),
        new("Кукурузная крупа", FoodState.Raw, 328, 8.3, 1.2, 75),

        // Хлеб и выпечка.
        new("Хлеб цельнозерновой", FoodState.Unknown, 247, 13, 3.4, 41),
        new("Хлеб бородинский", FoodState.Unknown, 208, 6.6, 1.3, 40, Aliases: ["бородинский"]),
        new("Лаваш", FoodState.Unknown, 275, 9, 1, 55),
        new("Багет", FoodState.Unknown, 280, 9, 2.5, 57),
        new("Крекеры", FoodState.Unknown, 430, 10, 12, 70),
        new("Сушки", FoodState.Unknown, 340, 9, 2, 75),
        new("Макароны цельнозерновые", FoodState.Raw, 330, 13, 2.5, 65),

        // Орехи и семечки.
        new("Кешью", FoodState.Raw, 553, 18, 44, 30),
        new("Фисташки", FoodState.Raw, 562, 20, 45, 28),
        new("Фундук", FoodState.Raw, 628, 15, 61, 17),
        new("Семечки подсолнечника", FoodState.Raw, 584, 21, 51, 20, Aliases: ["семечки"]),
        new("Семена льна", FoodState.Raw, 534, 18, 42, 29, Aliases: ["лён"]),
        new("Семена чиа", FoodState.Raw, 486, 17, 31, 42, Aliases: ["чиа"]),
        new("Кунжут", FoodState.Raw, 573, 17, 49, 23),
        new("Кокосовая стружка", FoodState.Unknown, 660, 6.9, 65, 24),
        new("Паста арахисовая", FoodState.Unknown, 588, 25, 50, 20, Aliases: ["арахисовая паста"]),

        // Жиры и соусы.
        new("Масло кокосовое", FoodState.Unknown, 862, 0, 100, 0),
        new("Майонез", FoodState.Unknown, 680, 1, 75, 3),
        new("Кетчуп", FoodState.Unknown, 100, 1.2, 0.2, 22),
        new("Соевый соус", FoodState.Unknown, 53, 8, 0.1, 5),
        new("Горчица", FoodState.Unknown, 143, 6, 6, 15),

        // Напитки, значения на 100 мл.
        new("Кофе чёрный", FoodState.Unknown, 2, 0.1, 0, 0, FoodUnit.Milliliter, ["американо", "эспрессо"]),
        new("Сок апельсиновый", FoodState.Unknown, 45, 0.7, 0.2, 10.4, FoodUnit.Milliliter, ["апельсиновый сок"]),
        new("Сок томатный", FoodState.Unknown, 17, 1, 0.1, 3, FoodUnit.Milliliter, ["томатный сок"]),
        new("Квас", FoodState.Unknown, 30, 0.2, 0, 7, FoodUnit.Milliliter),
        new("Компот", FoodState.Unknown, 40, 0.1, 0, 10, FoodUnit.Milliliter),
        new("Какао с молоком", FoodState.Unknown, 85, 3, 3, 11, FoodUnit.Milliliter, ["какао"]),
        new("Газировка", FoodState.Unknown, 42, 0, 0, 10.5, FoodUnit.Milliliter, ["лимонад"]),
        new("Морс клюквенный", FoodState.Unknown, 45, 0.1, 0, 11, FoodUnit.Milliliter, ["морс"]),

        // Сладости.
        new("Шоколад тёмный", FoodState.Unknown, 546, 4.9, 31, 61),
        new("Карамель", FoodState.Unknown, 380, 0, 0, 95),
        new("Мармелад", FoodState.Unknown, 300, 0.5, 0, 75),
        new("Зефир", FoodState.Unknown, 326, 0.8, 0.1, 80),
        new("Пастила", FoodState.Unknown, 310, 0.5, 0, 76),
        new("Варенье", FoodState.Unknown, 250, 0.3, 0.1, 62),
        new("Сгущённое молоко", FoodState.Unknown, 320, 7.2, 8.5, 56),
        new("Мороженое пломбир", FoodState.Unknown, 230, 3.5, 15, 20, Aliases: ["мороженое"]),

        // Готовые блюда: значения ориентировочные, зависят от рецепта.
        new("Плов", FoodState.Cooked, 190, 6, 7, 25),
        new("Борщ", FoodState.Cooked, 50, 1.5, 2, 6),
        new("Щи", FoodState.Cooked, 40, 1.2, 1.5, 5),
        new("Суп куриный", FoodState.Cooked, 45, 3, 2, 3.5),
        new("Пельмени", FoodState.Cooked, 275, 11, 12, 30),
        new("Вареники с творогом", FoodState.Cooked, 250, 8, 5, 42, Aliases: ["вареники"]),
        new("Омлет", FoodState.Cooked, 150, 10, 11, 2),
        new("Сырники", FoodState.Cooked, 220, 12, 10, 20),
        new("Блины", FoodState.Cooked, 230, 6, 9, 31),
        new("Каша рисовая на молоке", FoodState.Cooked, 120, 3, 3, 20),
        new("Салат оливье", FoodState.Cooked, 190, 4, 16, 9, Aliases: ["оливье"]),
        new("Салат цезарь", FoodState.Cooked, 180, 9, 13, 6, Aliases: ["цезарь"]),
        new("Котлета говяжья", FoodState.Cooked, 280, 17, 22, 3, Aliases: ["котлета"]),
        new("Гречка с маслом", FoodState.Cooked, 135, 4, 4, 21),
        new("Пицца маргарита", FoodState.Cooked, 260, 11, 10, 30, Aliases: ["пицца"]),
    ];
}
