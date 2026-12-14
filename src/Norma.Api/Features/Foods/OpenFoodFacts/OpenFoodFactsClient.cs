using System.Globalization;
using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using Norma.Api.Data.Entities;

namespace Norma.Api.Features.Foods.OpenFoodFacts;

/// <summary>Чем закончился поход в Open Food Facts за штрихкодом.</summary>
public enum OpenFoodFactsStatus
{
    /// <summary>Продукт найден и пригоден для каталога.</summary>
    Found,

    /// <summary>Такого штрихкода в Open Food Facts нет.</summary>
    NotFound,

    /// <summary>Продукт есть, но калорийности или названия не хватает.</summary>
    NoNutrition,

    /// <summary>Продукт есть, но только на иностранном языке: русское название не заполнено.</summary>
    NoRussianName,
}

/// <summary>Данные продукта из Open Food Facts, уже приведенные к нашим единицам.</summary>
public sealed record OpenFoodFactsProduct(
    string Name,
    double KcalPer100g,
    double ProteinPer100g,
    double FatPer100g,
    double CarbsPer100g,
    FoodUnit BaseUnit);

/// <summary>Результат поиска по штрихкоду.</summary>
public sealed record OpenFoodFactsResult(OpenFoodFactsStatus Status, OpenFoodFactsProduct? Product = null)
{
    public static readonly OpenFoodFactsResult NotFound = new(OpenFoodFactsStatus.NotFound);

    public static OpenFoodFactsResult Found(OpenFoodFactsProduct product) =>
        new(OpenFoodFactsStatus.Found, product);

    public static readonly OpenFoodFactsResult NoNutrition = new(OpenFoodFactsStatus.NoNutrition);

    public static readonly OpenFoodFactsResult NoRussianName = new(OpenFoodFactsStatus.NoRussianName);
}

public interface IOpenFoodFactsClient
{
    Task<OpenFoodFactsResult> FindByBarcodeAsync(string barcode, CancellationToken cancellationToken);
}

/// <summary>
/// Клиент Open Food Facts: запрос по штрихкоду и разбор ответа. Данные ODbL,
/// поэтому при показе продукта из OFF в интерфейсе нужна атрибуция.
/// </summary>
internal sealed partial class OpenFoodFactsClient(HttpClient http) : IOpenFoodFactsClient
{
    private const string Fields =
        "product_name,product_name_ru,brands,nutriments,quantity,product_quantity_unit";

    private const int MaxNameLength = 200;

    public async Task<OpenFoodFactsResult> FindByBarcodeAsync(string barcode, CancellationToken cancellationToken)
    {
        using var response = await http.GetAsync(
            $"api/v2/product/{Uri.EscapeDataString(barcode)}.json?fields={Fields}",
            cancellationToken);

        if (response.StatusCode == HttpStatusCode.NotFound)
        {
            return OpenFoodFactsResult.NotFound;
        }

        response.EnsureSuccessStatusCode();

        await using var stream = await response.Content.ReadAsStreamAsync(cancellationToken);
        using var document = await JsonDocument.ParseAsync(stream, cancellationToken: cancellationToken);

        return Parse(document.RootElement);
    }

    /// <summary>Ответ v2: status=1 и объект product. Ошибки формы ответа - NotFound.</summary>
    internal static OpenFoodFactsResult Parse(JsonElement root)
    {
        if (root.ValueKind != JsonValueKind.Object
            || !root.TryGetProperty("product", out var product)
            || product.ValueKind != JsonValueKind.Object)
        {
            return OpenFoodFactsResult.NotFound;
        }

        if (root.TryGetProperty("status", out var status)
            && status.ValueKind == JsonValueKind.Number
            && status.GetInt32() == 0)
        {
            return OpenFoodFactsResult.NotFound;
        }

        var name = ReadString(product, "product_name_ru");

        if (string.IsNullOrWhiteSpace(name))
        {
            name = ReadString(product, "product_name");
        }

        name = CollapseSpaces(name);

        if (string.IsNullOrWhiteSpace(name))
        {
            return OpenFoodFactsResult.NoNutrition;
        }

        var brand = FirstBrand(ReadString(product, "brands"));

        if (brand is not null && !name.Contains(brand, StringComparison.OrdinalIgnoreCase))
        {
            name = $"{name} ({brand})";
        }

        if (name.Length > MaxNameLength)
        {
            name = name[..MaxNameLength].TrimEnd();
        }

        // Интерфейс русский: без русского названия продукт в каталоге выглядит
        // чужеродно (например, случайный английский товар по «штрихкоду»).
        if (!HasRussianLetters(name))
        {
            return OpenFoodFactsResult.NoRussianName;
        }

        var kcal = ReadKcal(product);

        if (kcal is null)
        {
            return OpenFoodFactsResult.NoNutrition;
        }

        var nutriments = product.TryGetProperty("nutriments", out var value)
            && value.ValueKind == JsonValueKind.Object
                ? value
                : default;

        var protein = Clamp(ReadNumber(nutriments, "proteins_100g"), 0, 100);
        var fat = Clamp(ReadNumber(nutriments, "fat_100g"), 0, 100);
        var carbs = Clamp(ReadNumber(nutriments, "carbohydrates_100g"), 0, 100);

        var unit = DetectUnit(product);

        return OpenFoodFactsResult.Found(new OpenFoodFactsProduct(
            name,
            Math.Round(Clamp(kcal.Value, 0, 1000), 1),
            Math.Round(protein, 1),
            Math.Round(fat, 1),
            Math.Round(carbs, 1),
            unit));
    }

    private static double? ReadKcal(JsonElement product)
    {
        if (!product.TryGetProperty("nutriments", out var nutriments)
            || nutriments.ValueKind != JsonValueKind.Object)
        {
            return null;
        }

        if (TryReadNumber(nutriments, ["energy-kcal_100g", "energy-kcal"], out var kcal))
        {
            return kcal;
        }

        // В базе бывает только энергия в килоджоулях: 1 ккал = 4,184 кДж.
        if (TryReadNumber(nutriments, ["energy-kj_100g", "energy_100g"], out var kj))
        {
            return kj / 4.184;
        }

        return null;
    }

    private static FoodUnit DetectUnit(JsonElement product)
    {
        var unit = ReadString(product, "product_quantity_unit")?.Trim().ToLowerInvariant();

        if (unit is "ml" or "l" or "cl")
        {
            return FoodUnit.Milliliter;
        }

        var quantity = ReadString(product, "quantity");

        if (!string.IsNullOrWhiteSpace(quantity) && VolumeQuantity().IsMatch(quantity))
        {
            return FoodUnit.Milliliter;
        }

        return FoodUnit.Gram;
    }

    private static string? FirstBrand(string? brands)
    {
        if (string.IsNullOrWhiteSpace(brands))
        {
            return null;
        }

        return brands
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .FirstOrDefault();
    }

    private static string CollapseSpaces(string? value) =>
        string.IsNullOrWhiteSpace(value)
            ? string.Empty
            : string.Join(' ', value.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));

    private static bool HasRussianLetters(string value) =>
        value.Any(character => character is >= '\u0400' and <= '\u04FF');

    private static string? ReadString(JsonElement element, string name)
    {
        if (element.ValueKind != JsonValueKind.Object || !element.TryGetProperty(name, out var value))
        {
            return null;
        }

        return value.ValueKind switch
        {
            JsonValueKind.String => value.GetString(),
            JsonValueKind.Number => value.GetRawText(),
            _ => null,
        };
    }

    private static double ReadNumber(JsonElement element, params string[] names) =>
        TryReadNumber(element, names, out var value) ? value : 0;

    private static bool TryReadNumber(JsonElement element, string[] names, out double result)
    {
        result = 0;

        if (element.ValueKind != JsonValueKind.Object)
        {
            return false;
        }

        foreach (var name in names)
        {
            if (!element.TryGetProperty(name, out var value))
            {
                continue;
            }

            double number;

            if (value.ValueKind == JsonValueKind.Number)
            {
                number = value.GetDouble();
            }
            else if (value.ValueKind == JsonValueKind.String
                && double.TryParse(value.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed))
            {
                number = parsed;
            }
            else
            {
                continue;
            }

            if (double.IsNaN(number) || double.IsInfinity(number))
            {
                continue;
            }

            result = number;
            return true;
        }

        return false;
    }

    private static double Clamp(double value, double min, double max) =>
        value < min ? min : value > max ? max : value;

    [GeneratedRegex(@"(?:^|\d)\s*(?:мл|ml|л|l)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex VolumeQuantity();
}
