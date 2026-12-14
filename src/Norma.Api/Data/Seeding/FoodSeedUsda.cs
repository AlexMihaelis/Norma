using Norma.Api.Data.Entities;

namespace Norma.Api.Data.Seeding;

/// <summary>
/// Импорт из USDA FoodData Central (SR Legacy, CC0): 217 базовых продуктов,
/// которых не было в кураторском наборе. Значения КБЖУ - на 100 г (напитки - на 100 мл),
/// источник помечен <see cref="FoodSource.Seed"/>; дубли по названиям отфильтрованы.
/// </summary>
/// <remarks>
/// Файл сгенерирован из выгрузки SR Legacy (2018-04), русские названия - кураторские,
/// а не машинный перевод. Повторный импорт: скрипт разбора лежал в .tmp-preview/usda
/// (не коммитится), список закреплен здесь, чтобы сид был детерминированным.
/// </remarks>
internal static class FoodSeedUsda
{
    public static IReadOnlyList<FoodSeedItem> Items { get; } =
    [
        // Молочное и яйца.
        new("Молоко 1%", FoodState.Raw, 42, 3.4, 1, 5),
        new("Молоко козье", FoodState.Raw, 69, 3.6, 4.1, 4.5),
        new("Пахта", FoodState.Raw, 62, 3.2, 3.3, 4.9),
        new("Сметана 10%", FoodState.Raw, 181, 7, 14.1, 7),
        new("Сухое молоко", FoodState.Raw, 354, 35.5, 0.2, 51.8),
        new("Сыр бри", FoodState.Raw, 334, 20.8, 27.7, 0.5),
        new("Сыр гауда", FoodState.Raw, 356, 24.9, 27.4, 2.2),
        new("Сыр камамбер", FoodState.Raw, 300, 19.8, 24.3, 0.5),
        new("Сыр козий", FoodState.Raw, 452, 30.5, 35.6, 2.2),
        new("Сыр пармезан", FoodState.Raw, 420, 28.4, 27.8, 13.9),
        new("Сыр рикотта", FoodState.Raw, 150, 7.5, 10.2, 7.3),
        new("Сыр с голубой плесенью", FoodState.Raw, 353, 21.4, 28.7, 2.3),
        new("Сыр фета", FoodState.Raw, 265, 14.2, 21.5, 3.9),
        new("Сыр чеддер", FoodState.Raw, 410, 24.2, 33.8, 2.1),
        new("Сыр швейцарский", FoodState.Raw, 393, 27, 31, 1.4),
        new("Творог 4%", FoodState.Raw, 98, 11.1, 4.3, 3.4),
        new("Яичный белок", FoodState.Raw, 52, 10.9, 0.2, 0.7),
        new("Яичный желток", FoodState.Raw, 322, 15.9, 26.5, 3.6),
        new("Яйцо вареное", FoodState.Cooked, 155, 12.6, 10.6, 1.1),
        new("Яйцо перепелиное", FoodState.Raw, 158, 13.1, 11.1, 0.4),

        // Специи и травы.
        new("Базилик", FoodState.Raw, 23, 3.1, 0.6, 2.6),
        new("Каперсы", FoodState.Unknown, 23, 2.4, 0.9, 4.9),
        new("Мята", FoodState.Raw, 70, 3.8, 0.9, 14.9),
        new("Семена мака", FoodState.Raw, 525, 18, 41.6, 28.1),
        new("Уксус", FoodState.Raw, 21, 0, 0, 0.9),
        new("Хрен", FoodState.Raw, 48, 1.2, 0.7, 11.3),

        // Жиры и масла.
        new("Масло кукурузное", FoodState.Raw, 900, 0, 100, 0),

        // Птица.
        new("Гусь", FoodState.Raw, 371, 15.9, 33.6, 0),
        new("Индейка бедро", FoodState.Raw, 116, 20.6, 3.7, 0),
        new("Индейка грудка", FoodState.Raw, 114, 23.7, 1.5, 0.1),
        new("Котлета куриная", FoodState.Cooked, 287, 14.8, 19.6, 12.8),
        new("Куриная голень", FoodState.Raw, 116, 19.4, 3.7, 0),
        new("Куриные желудки", FoodState.Raw, 94, 17.7, 2.1, 0),
        new("Куриные сердечки", FoodState.Raw, 153, 15.6, 9.3, 0.7),
        new("Курица целиком", FoodState.Raw, 215, 18.6, 15.1, 0),
        new("Перепел", FoodState.Raw, 192, 19.6, 12.1, 0),
        new("Печень индейки", FoodState.Raw, 128, 18.3, 5.5, 0),
        new("Утка", FoodState.Raw, 404, 11.5, 39.3, 0),
        new("Фазан", FoodState.Raw, 133, 23.6, 3.6, 0),
        new("Фарш индейки", FoodState.Raw, 148, 19.7, 7.7, 0),

        // Соусы.
        new("Песто", FoodState.Unknown, 418, 9.8, 37.6, 10.1),
        new("Сальса", FoodState.Unknown, 29, 1.5, 0.2, 6.6),
        new("Соус барбекю", FoodState.Unknown, 172, 0.8, 0.6, 40.8),
        new("Соус тартар", FoodState.Raw, 211, 1, 16.7, 13.3),
        new("Соус чили", FoodState.Raw, 92, 2.5, 0.3, 19.8),

        // Колбасы и полуфабрикаты.
        new("Тефтели", FoodState.Unknown, 286, 14.4, 22.2, 8.1),

        // Завтраки.
        new("Гранола", FoodState.Raw, 489, 13.7, 24.3, 53.9),
        new("Каша манная", FoodState.Cooked, 55, 1.8, 0.3, 10.9),
        new("Овсянка быстрого приготовления", FoodState.Raw, 362, 11.9, 6.9, 69.5),

        // Фрукты и ягоды.
        new("Бузина", FoodState.Raw, 73, 0.7, 0.5, 18.4),
        new("Грейпфрут", FoodState.Raw, 42, 0.8, 0.1, 10.7),
        new("Гуава", FoodState.Raw, 68, 2.5, 0.9, 14.3),
        new("Дыня медовая", FoodState.Raw, 36, 0.5, 0.1, 9.1),
        new("Ежевика", FoodState.Raw, 43, 1.4, 0.5, 9.6),
        new("Инжир", FoodState.Raw, 74, 0.8, 0.3, 19.2),
        new("Клюква", FoodState.Raw, 46, 0.5, 0.1, 12),
        new("Маракуйя", FoodState.Raw, 97, 2.2, 0.7, 23.4),
        new("Оливки", FoodState.Unknown, 116, 0.8, 10.9, 6),
        new("Папайя", FoodState.Raw, 43, 0.5, 0.3, 10.8),
        new("Помело", FoodState.Raw, 38, 0.8, 0, 9.6),
        new("Смородина красная", FoodState.Raw, 56, 1.4, 0.2, 13.8),
        new("Сок виноградный", FoodState.Unknown, 60, 0.4, 0.1, 14.8, FoodUnit.Milliliter),
        new("Сок вишневый", FoodState.Raw, 59, 0.3, 0.5, 13.7, FoodUnit.Milliliter),
        new("Сок гранатовый", FoodState.Raw, 54, 0.1, 0.3, 13.1, FoodUnit.Milliliter),
        new("Сок персиковый", FoodState.Unknown, 50, 0.2, 0.5, 11.9, FoodUnit.Milliliter),
        new("Шелковица", FoodState.Raw, 43, 1.4, 0.4, 9.8),

        // Свинина.
        new("Печень свиная", FoodState.Raw, 134, 21.4, 3.6, 2.5),
        new("Свиная вырезка", FoodState.Raw, 109, 20.9, 2.2, 0),
        new("Свиная грудинка", FoodState.Raw, 518, 9.3, 53, 0),
        new("Свиная корейка", FoodState.Raw, 127, 22, 3.7, 0),
        new("Свиная шея", FoodState.Raw, 236, 17.2, 18, 0),
        new("Свиные ребра", FoodState.Raw, 224, 19.1, 16.3, 0),
        new("Фарш свиной", FoodState.Raw, 263, 16.9, 21.2, 0),

        // Овощи и грибы.
        new("Артишок", FoodState.Raw, 47, 3.3, 0.1, 10.5),
        new("Бамия", FoodState.Raw, 33, 1.9, 0.2, 7.5),
        new("Батат", FoodState.Raw, 86, 1.6, 0.1, 20.1),
        new("Брюква", FoodState.Raw, 37, 1.1, 0.2, 8.6),
        new("Грибы вешенки", FoodState.Raw, 33, 3.3, 0.4, 6.1),
        new("Грибы маитаке", FoodState.Raw, 31, 1.9, 0.2, 7),
        new("Грибы портобелло", FoodState.Raw, 22, 2.1, 0.3, 3.9),
        new("Грибы шиитаке", FoodState.Raw, 34, 2.2, 0.5, 6.8),
        new("Грибы эноки", FoodState.Raw, 37, 2.7, 0.3, 7.8),
        new("Капуста белокочанная", FoodState.Raw, 25, 1.3, 0.1, 5.8),
        new("Капуста брокколи", FoodState.Raw, 34, 2.8, 0.4, 6.6),
        new("Капуста квашеная", FoodState.Unknown, 19, 0.9, 0.1, 4.3),
        new("Капуста краснокочанная", FoodState.Raw, 31, 1.4, 0.2, 7.4),
        new("Капуста савойская", FoodState.Raw, 27, 2, 0.1, 6.1),
        new("Кинза", FoodState.Raw, 23, 2.1, 0.5, 3.7),
        new("Кольраби", FoodState.Raw, 27, 1.7, 0.1, 6.2),
        new("Корнишоны", FoodState.Raw, 11, 0.3, 0.2, 2.3),
        new("Кукуруза сладкая консервированная", FoodState.Unknown, 79, 2.4, 0.5, 19.4),
        new("Лук-резанец", FoodState.Raw, 30, 3.3, 0.7, 4.3),
        new("Лук-шалот", FoodState.Raw, 72, 2.5, 0.1, 16.8),
        new("Мангольд", FoodState.Raw, 19, 1.8, 0.2, 3.7),
        new("Морская капуста", FoodState.Raw, 43, 1.7, 0.6, 9.6),
        new("Морская капуста нори", FoodState.Raw, 35, 5.8, 0.3, 5.1),
        new("Пастернак", FoodState.Raw, 75, 1.2, 0.3, 18),
        new("Пекинская капуста", FoodState.Raw, 16, 1.2, 0.2, 3.2),
        new("Перец болгарский желтый", FoodState.Raw, 27, 1, 0.2, 6.3),
        new("Перец болгарский красный", FoodState.Raw, 26, 1, 0.3, 6),
        new("Перец чили", FoodState.Raw, 40, 1.9, 0.4, 8.8),
        new("Помидоры вяленые", FoodState.Unknown, 258, 14.1, 3, 55.8),
        new("Пюре картофельное", FoodState.Raw, 83, 1.9, 0.6, 17.6),
        new("Радиккио", FoodState.Raw, 23, 1.4, 0.2, 4.5),
        new("Репа", FoodState.Raw, 28, 0.9, 0.1, 6.4),
        new("Салат айсберг", FoodState.Raw, 14, 0.9, 0.1, 3),
        new("Салат романо", FoodState.Raw, 17, 1.2, 0.3, 3.3),
        new("Сельдерей корень", FoodState.Raw, 42, 1.5, 0.3, 9.2),
        new("Томатная паста", FoodState.Unknown, 82, 4.3, 0.5, 18.9),
        new("Томаты в собственном соку", FoodState.Unknown, 16, 0.8, 0.2, 3.5),
        new("Топинамбур", FoodState.Raw, 73, 2, 0, 17.4),
        new("Тыква желудевая", FoodState.Raw, 40, 0.8, 0.1, 10.4),
        new("Тыква мускатная", FoodState.Raw, 45, 1, 0.1, 11.7),
        new("Фенхель", FoodState.Raw, 31, 1.2, 0.2, 7.3),
        new("Цветная капуста", FoodState.Raw, 25, 1.9, 0.3, 5),
        new("Цикорий", FoodState.Raw, 23, 1.7, 0.3, 4.7),
        new("Эдамаме", FoodState.Unknown, 109, 11.2, 4.7, 7.6),

        // Орехи и семечки.
        new("Бразильский орех", FoodState.Unknown, 659, 14.3, 67.1, 11.7),
        new("Каштан", FoodState.Raw, 224, 4.2, 1.1, 49.1),
        new("Кедровый орех", FoodState.Unknown, 673, 13.7, 68.4, 13.1),
        new("Кокос", FoodState.Raw, 354, 3.3, 33.5, 15.2),
        new("Макадамия", FoodState.Raw, 718, 7.9, 75.8, 13.8),
        new("Пекан", FoodState.Raw, 691, 9.2, 72, 13.9),
        new("Семечки тыквенные жареные", FoodState.Cooked, 574, 29.8, 49, 14.7),
        new("Тахини", FoodState.Unknown, 595, 17, 53.8, 21.2),
        new("Тыквенные семечки", FoodState.Unknown, 559, 30.2, 49, 10.7),

        // Говядина.
        new("Говядина грудинка", FoodState.Raw, 157, 20.7, 7.4, 0.6),
        new("Говядина лопатка", FoodState.Raw, 139, 22, 5, 0),
        new("Говядина тушеная", FoodState.Cooked, 186, 32.3, 6.3, 0),
        new("Говяжий язык", FoodState.Raw, 224, 14.9, 16.1, 3.7),
        new("Говяжья вырезка", FoodState.Raw, 139, 21.9, 5.7, 0),
        new("Говяжья печень", FoodState.Raw, 135, 20.4, 3.6, 3.9),
        new("Почки говяжьи", FoodState.Raw, 99, 17.4, 3.1, 0.3),
        new("Сердце говяжье", FoodState.Raw, 112, 17.7, 3.9, 0.1),
        new("Стейк рибай", FoodState.Raw, 149, 21.2, 6.6, 0),
        new("Фарш говяжий 10%", FoodState.Raw, 176, 20, 10, 0),
        new("Фарш говяжий 20%", FoodState.Raw, 254, 17.2, 20, 0),

        // Напитки.
        new("Кола", FoodState.Raw, 42, 0, 0.2, 10.4, FoodUnit.Milliliter),
        new("Кофе американо", FoodState.Raw, 1, 0.1, 0, 0, FoodUnit.Milliliter),
        new("Кофе эспрессо", FoodState.Raw, 9, 0.1, 0.2, 1.7, FoodUnit.Milliliter),
        new("Молоко миндальное", FoodState.Raw, 15, 0.4, 1, 1.3),
        new("Чай зеленый", FoodState.Raw, 1, 0.2, 0, 0, FoodUnit.Milliliter),
        new("Чай черный", FoodState.Raw, 1, 0, 0, 0.3, FoodUnit.Milliliter),
        new("Энергетик", FoodState.Raw, 46, 0.2, 0.1, 12.1),

        // Рыба и морепродукты.
        new("Анчоусы", FoodState.Raw, 131, 20.4, 4.8, 0),
        new("Гребешки", FoodState.Raw, 69, 12.1, 0.5, 3.2),
        new("Камбала", FoodState.Raw, 70, 12.4, 1.9, 0),
        new("Краб", FoodState.Raw, 87, 18.1, 1.1, 0),
        new("Окунь", FoodState.Raw, 91, 19.4, 0.9, 0),
        new("Осьминоги", FoodState.Raw, 82, 14.9, 1, 2.2),
        new("Палтус", FoodState.Raw, 186, 14.4, 13.8, 0),
        new("Пикша", FoodState.Raw, 74, 16.3, 0.5, 0),
        new("Раки", FoodState.Raw, 77, 16, 0.9, 0),
        new("Сардины", FoodState.Unknown, 208, 24.6, 11.4, 0),
        new("Сом", FoodState.Raw, 95, 16.4, 2.8, 0),
        new("Тилапия", FoodState.Raw, 96, 20.1, 1.7, 0),
        new("Угорь", FoodState.Raw, 184, 18.4, 11.7, 0),
        new("Устрицы", FoodState.Raw, 51, 5.7, 1.7, 2.7),
        new("Форель", FoodState.Raw, 141, 19.9, 6.2, 0),
        new("Щука", FoodState.Raw, 93, 19.1, 1.2, 0),

        // Бобовые.
        new("Арахисовое масло", FoodState.Unknown, 598, 22.2, 51.4, 22.3),
        new("Бобы", FoodState.Raw, 341, 26.1, 1.5, 58.3),
        new("Гороховая мука", FoodState.Raw, 387, 22.4, 6.7, 57.8),
        new("Маш", FoodState.Raw, 347, 23.9, 1.1, 62.6),
        new("Молоко соевое", FoodState.Raw, 41, 2.9, 1.6, 3.3),
        new("Соевая мука", FoodState.Raw, 434, 37.8, 20.6, 31.9),
        new("Соевые бобы", FoodState.Raw, 446, 36.5, 19.9, 30.2),
        new("Темпе", FoodState.Raw, 192, 20.3, 10.8, 7.6),
        new("Фасоль адзуки", FoodState.Raw, 329, 19.9, 0.5, 62.9),
        new("Фасоль белая", FoodState.Raw, 333, 23.4, 0.8, 60.3),
        new("Фасоль черная", FoodState.Raw, 341, 21.6, 1.4, 62.4),
        new("Хумус", FoodState.Unknown, 237, 7.8, 17.8, 15),

        // Баранина и телятина.
        new("Телятина", FoodState.Raw, 107, 21.3, 1.8, 0),

        // Хлеб и выпечка.
        new("Булочка для бургера", FoodState.Raw, 279, 9.8, 3.9, 50.1),
        new("Вафли", FoodState.Raw, 291, 7.9, 14.1, 32.9),
        new("Кекс", FoodState.Raw, 389, 5.2, 17.9, 52.5),
        new("Круассан", FoodState.Raw, 406, 8.2, 21, 45.8),
        new("Маффин", FoodState.Raw, 296, 6.9, 11.4, 41.4),
        new("Печенье овсяное", FoodState.Raw, 441, 5.9, 15.8, 69),
        new("Печенье песочное", FoodState.Raw, 451, 5.4, 14, 76),
        new("Печенье с шоколадом", FoodState.Cooked, 492, 4.9, 22.6, 68.2),
        new("Пита", FoodState.Raw, 275, 9.1, 1.2, 55.7),
        new("Пончик", FoodState.Raw, 426, 5.2, 22.9, 50.8),
        new("Тортилья", FoodState.Raw, 297, 8, 7.6, 49.3),
        new("Хлеб белый", FoodState.Raw, 266, 8.8, 3.3, 49.4),
        new("Хлеб с отрубями", FoodState.Raw, 236, 10.4, 4.4, 39.8),
        new("Чиабатта", FoodState.Raw, 259, 9.5, 2.7, 48.1),

        // Сладости.
        new("Какао-порошок", FoodState.Raw, 228, 19.6, 13.7, 57.9),
        new("Мороженое", FoodState.Raw, 207, 3.5, 11, 23.6),
        new("Нуга", FoodState.Raw, 398, 3.3, 1.7, 92.4),
        new("Сахар коричневый", FoodState.Raw, 380, 0.1, 0, 98.1),
        new("Сироп агавы", FoodState.Raw, 310, 0.1, 0.5, 76.4),
        new("Сироп кленовый", FoodState.Raw, 260, 0, 0.1, 67),
        new("Сироп кукурузный", FoodState.Raw, 283, 0, 0.2, 76.8),
        new("Халва", FoodState.Raw, 469, 12.5, 21.5, 60.5),
        new("Шоколад белый", FoodState.Raw, 539, 5.9, 32.1, 59.2),

        // Крупы, мука и паста.
        new("Амарант", FoodState.Raw, 371, 13.6, 7, 65.2),
        new("Гречневая мука", FoodState.Raw, 335, 12.6, 3.1, 70.6),
        new("Крахмал кукурузный", FoodState.Raw, 381, 0.3, 0.1, 91.3),
        new("Кукурузная мука", FoodState.Raw, 361, 6.9, 3.9, 76.8),
        new("Лапша рисовая", FoodState.Raw, 364, 6, 0.6, 80.2),
        new("Лапша соба", FoodState.Raw, 336, 14.4, 0.7, 74.6),
        new("Макароны", FoodState.Raw, 371, 13, 1.5, 74.7),
        new("Овсяная мука", FoodState.Raw, 404, 14.7, 9.1, 65.7),
        new("Овсяные отруби", FoodState.Raw, 246, 17.3, 7, 66.2),
        new("Полба", FoodState.Raw, 338, 14.6, 2.4, 70.2),
        new("Пшеничная мука", FoodState.Raw, 364, 10.3, 1, 76.3),
        new("Ржаная мука", FoodState.Raw, 325, 15.9, 2.2, 68.6),
        new("Рис бурый", FoodState.Raw, 367, 7.5, 3.2, 76.2),
        new("Рис дикий", FoodState.Raw, 357, 14.7, 1.1, 74.9),
        new("Рисовая мука", FoodState.Raw, 366, 6, 1.4, 80.1),
        new("Тапиока", FoodState.Raw, 358, 0.2, 0, 88.7),
        new("Яичная лапша", FoodState.Raw, 384, 14.2, 4.4, 71.3),

        // Снеки.
        new("Батончик мюсли", FoodState.Raw, 471, 10.1, 19.8, 64.4),
        new("Попкорн", FoodState.Raw, 387, 12.9, 4.5, 77.8),
        new("Чипсы картофельные", FoodState.Raw, 532, 6.4, 34, 53.8),

        // Дичь.
        new("Оленина", FoodState.Raw, 116, 21.5, 2.7, 0),
    ];
}
