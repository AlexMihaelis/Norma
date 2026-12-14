using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Norma.Api.Data;
using Norma.Api.Data.Entities;
using Norma.Api.Features.Foods;
using Norma.Api.Features.Foods.LookupBarcode;
using Norma.Api.Features.Foods.OpenFoodFacts;

namespace Norma.Api.Tests.Foods;

/// <summary>
/// Open Food Facts по штрихкоду: разбор ответа, кэш в каталоге и HTTP-срез.
/// Сеть в тестах не нужна: клиент подменяется фейком, а разбор проверяется на JSON.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class FoodBarcodeTests
{
    private readonly PostgresFixture database;

    public FoodBarcodeTests(PostgresFixture database) => this.database = database;

    [Fact]
    public void Parse_uses_russian_name_brand_and_volume_unit()
    {
        using var document = JsonDocument.Parse("""
            {
              "status": 1,
              "product": {
                "product_name": "Milk 3.2%",
                "product_name_ru": "Молоко 3,2%",
                "brands": "Домик в деревне, Simple",
                "product_quantity_unit": "ml",
                "nutriments": {
                  "energy-kcal_100g": 61,
                  "proteins_100g": 3.1,
                  "fat_100g": "3.2",
                  "carbohydrates_100g": 4.8
                }
              }
            }
            """);

        var result = OpenFoodFactsClient.Parse(document.RootElement);

        Assert.Equal(OpenFoodFactsStatus.Found, result.Status);
        Assert.NotNull(result.Product);
        Assert.Equal("Молоко 3,2% (Домик в деревне)", result.Product.Name);
        Assert.Equal(61, result.Product.KcalPer100g, precision: 1);
        Assert.Equal(3.1, result.Product.ProteinPer100g, precision: 1);
        Assert.Equal(3.2, result.Product.FatPer100g, precision: 1);
        Assert.Equal(4.8, result.Product.CarbsPer100g, precision: 1);
        Assert.Equal(FoodUnit.Milliliter, result.Product.BaseUnit);
    }

    [Fact]
    public void Parse_converts_kilojoules_when_kcal_is_missing()
    {
        using var document = JsonDocument.Parse("""
            {
              "status": 1,
              "product": {
                "product_name": "Хлеб",
                "nutriments": { "energy_100g": 1046 }
              }
            }
            """);

        var result = OpenFoodFactsClient.Parse(document.RootElement);

        Assert.Equal(OpenFoodFactsStatus.Found, result.Status);
        Assert.NotNull(result.Product);
        Assert.Equal("Хлеб", result.Product.Name);
        Assert.Equal(250, result.Product.KcalPer100g, precision: 1);
        Assert.Equal(FoodUnit.Gram, result.Product.BaseUnit);
    }

    [Fact]
    public void Parse_reports_not_found_and_missing_nutrition()
    {
        using var missing = JsonDocument.Parse("""{ "status": 0, "status_verbose": "product not found" }""");
        using var noKcal = JsonDocument.Parse("""
            { "status": 1, "product": { "product_name": "Загадка", "nutriments": {} } }
            """);
        using var noName = JsonDocument.Parse("""{ "status": 1, "product": { "nutriments": { "energy-kcal_100g": 10 } } }""");
        using var englishOnly = JsonDocument.Parse("""
            {
              "status": 1,
              "product": {
                "product_name": "Whataburger Jr Double Meat w/ Cheese",
                "nutriments": { "energy-kcal_100g": 250 }
              }
            }
            """);

        Assert.Equal(OpenFoodFactsStatus.NotFound, OpenFoodFactsClient.Parse(missing.RootElement).Status);
        Assert.Equal(OpenFoodFactsStatus.NoNutrition, OpenFoodFactsClient.Parse(noKcal.RootElement).Status);
        Assert.Equal(OpenFoodFactsStatus.NoNutrition, OpenFoodFactsClient.Parse(noName.RootElement).Status);
        Assert.Equal(OpenFoodFactsStatus.NoRussianName, OpenFoodFactsClient.Parse(englishOnly.RootElement).Status);
    }

    [Fact]
    public void Normalize_checks_digits_length_and_control_digit()
    {
        Assert.Equal("3017620422003", BarcodeLookup.Normalize("301 7620-422003"));
        Assert.True(BarcodeLookup.HasValidCheckDigit("3017620422003"));
        Assert.False(BarcodeLookup.HasValidCheckDigit("4601234567890"));

        // «1111111111111» - не настоящий EAN: контрольная цифра не сходится.
        Assert.Null(BarcodeLookup.Normalize("1111111111111"));
        Assert.Null(BarcodeLookup.Normalize("1234567"));
        Assert.Null(BarcodeLookup.Normalize("123456789012345"));
        Assert.Null(BarcodeLookup.Normalize("abcdefgh"));
    }

    [Fact]
    public async Task Lookup_caches_product_and_second_call_does_not_hit_network()
    {
        var connectionString = await MigrateAsync();
        var options = new DbContextOptionsBuilder<NormaDbContext>().UseNpgsql(connectionString).Options;
        await using var db = new NormaDbContext(options);

        var client = new FakeOpenFoodFactsClient(OpenFoodFactsResult.Found(new OpenFoodFactsProduct(
            "Йогурт (Активиа)",
            96,
            5.0,
            4.0,
            10.0,
            FoodUnit.Gram)));

        var first = await BarcodeLookup.FindAsync(
            "3017620422003", db, client, NullLogger.Instance, CancellationToken.None);
        var second = await BarcodeLookup.FindAsync(
            "3017620422003", db, client, NullLogger.Instance, CancellationToken.None);

        Assert.Equal(BarcodeLookupStatus.Found, first.Status);
        Assert.Equal(BarcodeLookupStatus.Found, second.Status);
        Assert.Equal(first.Food?.Id, second.Food?.Id);
        Assert.Equal("Йогурт (Активиа)", second.Food?.Name);
        Assert.Equal(1, client.Calls);

        await using var verifyDb = new NormaDbContext(options);
        var saved = await verifyDb.Foods
            .Include(food => food.Names)
            .SingleAsync(food => food.Source == FoodSource.OpenFoodFacts);

        Assert.Equal("3017620422003", saved.SourceId);
        Assert.Equal(96, saved.KcalPer100g, precision: 1);
        Assert.Equal("Йогурт (Активиа)", saved.Names.Single().Name);
    }

    [Fact]
    public async Task Lookup_maps_off_failures_without_saving_anything()
    {
        var connectionString = await MigrateAsync();
        var options = new DbContextOptionsBuilder<NormaDbContext>().UseNpgsql(connectionString).Options;
        await using var db = new NormaDbContext(options);

        var notFound = await BarcodeLookup.FindAsync(
            "3017620422003",
            db,
            new FakeOpenFoodFactsClient(OpenFoodFactsResult.NotFound),
            NullLogger.Instance,
            CancellationToken.None);

        var upstream = await BarcodeLookup.FindAsync(
            "3017620422004",
            db,
            new FakeOpenFoodFactsClient(exception: new HttpRequestException("нет сети")),
            NullLogger.Instance,
            CancellationToken.None);

        Assert.Equal(BarcodeLookupStatus.NotFound, notFound.Status);
        Assert.Equal(BarcodeLookupStatus.UpstreamError, upstream.Status);
        Assert.Equal(0, await db.Foods.CountAsync(food => food.Source == FoodSource.OpenFoodFacts));
    }

    [Fact]
    public async Task Barcode_endpoint_requires_token_checks_code_and_returns_cached_food()
    {
        var connectionString = await MigrateAsync();
        var foodId = await SeedCachedFoodAsync(connectionString, "3017620422003");

        await using var app = await StartApiAsync(connectionString);

        using var anonymous = await app.Client.GetAsync("/api/v1/foods/barcode/3017620422003");
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);

        var user = await RegisterAsync(app, "barcode@example.com");

        using var bad = await SendAsync(app, HttpMethod.Get, "/api/v1/foods/barcode/1111111111111", user.Token);
        Assert.Equal(HttpStatusCode.BadRequest, bad.StatusCode);

        using var ok = await SendAsync(app, HttpMethod.Get, "/api/v1/foods/barcode/3017620422003", user.Token);
        Assert.Equal(HttpStatusCode.OK, ok.StatusCode);

        var payload = await ok.Content.ReadFromJsonAsync<FoodPayload>();
        Assert.NotNull(payload);
        Assert.Equal(foodId, payload.Id);
        Assert.Equal("Молоко из кэша", payload.Name);
    }

    private async Task<string> MigrateAsync()
    {
        await database.ResetAsync();

        return database.ConnectionString;
    }

    private static async Task<Guid> SeedCachedFoodAsync(string connectionString, string barcode)
    {
        var options = new DbContextOptionsBuilder<NormaDbContext>().UseNpgsql(connectionString).Options;

        await using var db = new NormaDbContext(options);

        var food = new Food
        {
            Id = Guid.NewGuid(),
            Source = FoodSource.OpenFoodFacts,
            SourceId = barcode,
            State = FoodState.Unknown,
            BaseUnit = FoodUnit.Gram,
            KcalPer100g = 61,
            ProteinPer100g = 3.1,
            FatPer100g = 3.2,
            CarbsPer100g = 4.8,
        };

        food.Names.Add(new FoodName
        {
            Id = Guid.NewGuid(),
            Locale = "ru",
            Name = "Молоко из кэша",
            IsPrimary = true,
        });

        db.Foods.Add(food);
        await db.SaveChangesAsync();

        return food.Id;
    }

    private static async Task<HttpResponseMessage> SendAsync(
        ApiApp app,
        HttpMethod method,
        string url,
        string token)
    {
        var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);

        return await app.Client.SendAsync(request);
    }

    private static async Task<AuthPayload> RegisterAsync(ApiApp app, string email)
    {
        using var response = await app.Client.PostAsJsonAsync(
            "/api/v1/auth/register",
            new { email, password = "correct-horse-battery" });

        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<AuthPayload>();

        Assert.NotNull(payload);

        return payload;
    }

    private static Task<ApiApp> StartApiAsync(string connectionString) =>
        ApiApp.StartAsync(builder => builder.Configuration.AddInMemoryCollection(
            new Dictionary<string, string?>
            {
                ["ConnectionStrings:Norma"] = connectionString,
            }));

    private sealed record AuthPayload(Guid UserId, string Email, string Token);

    private sealed record FoodPayload(Guid Id, string Name);

    private sealed class FakeOpenFoodFactsClient(
        OpenFoodFactsResult? result = null,
        Exception? exception = null) : IOpenFoodFactsClient
    {
        public int Calls { get; private set; }

        public Task<OpenFoodFactsResult> FindByBarcodeAsync(string barcode, CancellationToken cancellationToken)
        {
            Calls++;

            if (exception is not null)
            {
                throw exception;
            }

            return Task.FromResult(result ?? OpenFoodFactsResult.NotFound);
        }
    }
}
