using Microsoft.EntityFrameworkCore;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Foods.OpenFoodFacts;

namespace Norma.Api.Features.Foods.LookupBarcode;

internal enum BarcodeLookupStatus
{
    Found,
    NotFound,
    NoNutrition,
    NoRussianName,
    UpstreamError,
}

internal sealed record BarcodeLookupResult(BarcodeLookupStatus Status, FoodSummary? Food = null);

/// <summary>
/// Кэширующий поиск продукта по штрихкоду: сначала локальный каталог, затем Open
/// Food Facts. Вынесен из среза, чтобы его можно было проверить без сети и без HTTP.
/// </summary>
internal static class BarcodeLookup
{
    public const int MinBarcodeLength = 8;
    public const int MaxBarcodeLength = 14;

    /// <summary>
    /// Оставляет в штрихкоде только цифры и проверяет формат: 8, 12, 13 или 14
    /// цифр с верной контрольной цифрой. Иначе <c>null</c>.
    /// </summary>
    public static string? Normalize(string? barcode)
    {
        if (string.IsNullOrWhiteSpace(barcode))
        {
            return null;
        }

        var digits = new string(barcode.Where(char.IsDigit).ToArray());

        if (digits.Length is not (8 or 12 or 13 or 14))
        {
            return null;
        }

        return HasValidCheckDigit(digits) ? digits : null;
    }

    /// <summary>
    /// Контрольная цифра EAN-8, UPC-A, EAN-13 и GTIN-14: веса 3 и 1 справа
    /// налево по всем цифрам, кроме последней. Отсекает «1111111111111» и
    /// остальные случайные наборы до похода в Open Food Facts.
    /// </summary>
    public static bool HasValidCheckDigit(string digits)
    {
        if (digits.Length < 2 || !digits.All(char.IsDigit))
        {
            return false;
        }

        var sum = 0;
        var weight = 3;

        for (var index = digits.Length - 2; index >= 0; index--)
        {
            sum += (digits[index] - '0') * weight;
            weight = weight == 3 ? 1 : 3;
        }

        var expected = (10 - (sum % 10)) % 10;

        return digits[^1] - '0' == expected;
    }

    public static async Task<BarcodeLookupResult> FindAsync(
        string digits,
        NormaDbContext db,
        IOpenFoodFactsClient openFoodFacts,
        ILogger logger,
        CancellationToken cancellationToken)
    {
        var cached = await db.Foods
            .Include(food => food.Names)
            .FirstOrDefaultAsync(
                food => food.Source == FoodSource.OpenFoodFacts && food.SourceId == digits,
                cancellationToken);

        if (cached is not null)
        {
            return new BarcodeLookupResult(BarcodeLookupStatus.Found, FoodSummary.FromFood(cached));
        }

        OpenFoodFactsResult result;

        try
        {
            result = await openFoodFacts.FindByBarcodeAsync(digits, cancellationToken);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception exception)
        {
            logger.LogWarning(exception, "Не удалось получить продукт {Barcode} из Open Food Facts.", digits);

            return new BarcodeLookupResult(BarcodeLookupStatus.UpstreamError);
        }

        if (result.Status == OpenFoodFactsStatus.NotFound)
        {
            return new BarcodeLookupResult(BarcodeLookupStatus.NotFound);
        }

        if (result.Status == OpenFoodFactsStatus.NoRussianName)
        {
            return new BarcodeLookupResult(BarcodeLookupStatus.NoRussianName);
        }

        if (result.Status == OpenFoodFactsStatus.NoNutrition || result.Product is null)
        {
            return new BarcodeLookupResult(BarcodeLookupStatus.NoNutrition);
        }

        var product = result.Product;
        var food = new Food
        {
            Id = Guid.NewGuid(),
            Source = FoodSource.OpenFoodFacts,
            SourceId = digits,
            State = FoodState.Unknown,
            BaseUnit = product.BaseUnit,
            KcalPer100g = product.KcalPer100g,
            ProteinPer100g = product.ProteinPer100g,
            FatPer100g = product.FatPer100g,
            CarbsPer100g = product.CarbsPer100g,
        };

        food.Names.Add(new FoodName
        {
            Id = Guid.NewGuid(),
            Locale = "ru",
            Name = product.Name,
            IsPrimary = true,
        });

        db.Foods.Add(food);

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException)
        {
            // Параллельный запрос того же штрихкода успел сохранить продукт:
            // отдаем уже существующую запись, а не ошибку.
            db.ChangeTracker.Clear();

            var existing = await db.Foods
                .Include(item => item.Names)
                .FirstOrDefaultAsync(
                    item => item.Source == FoodSource.OpenFoodFacts && item.SourceId == digits,
                    cancellationToken);

            if (existing is not null)
            {
                return new BarcodeLookupResult(BarcodeLookupStatus.Found, FoodSummary.FromFood(existing));
            }

            throw;
        }

        return new BarcodeLookupResult(BarcodeLookupStatus.Found, FoodSummary.FromFood(food));
    }
}
