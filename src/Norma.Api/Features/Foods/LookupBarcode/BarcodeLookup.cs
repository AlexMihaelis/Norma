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

    /// <summary>Оставляет в штрихкоде только цифры; <c>null</c>, если длина не 8-14.</summary>
    public static string? Normalize(string? barcode)
    {
        if (string.IsNullOrWhiteSpace(barcode))
        {
            return null;
        }

        var digits = new string(barcode.Where(char.IsDigit).ToArray());

        return digits.Length is >= MinBarcodeLength and <= MaxBarcodeLength ? digits : null;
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
