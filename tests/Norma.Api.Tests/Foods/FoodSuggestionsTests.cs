using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Norma.Api.Data;
using Norma.Api.Data.Entities;

namespace Norma.Api.Tests.Foods;

/// <summary>
/// Интеграционные тесты подсказок для окна добавления еды: у нового аккаунта
/// отдается стартовый набор каталога, после записей в дневник - последние
/// продукты пользователя, чужая история не видна.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class FoodSuggestionsTests
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter() },
    };

    private readonly PostgresFixture database;

    public FoodSuggestionsTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Suggestions_return_starter_set_when_diary_is_empty()
    {
        var connectionString = await MigrateAsync();
        var seedFoodId = await SeedFoodAsync(connectionString, "Гречка, отварная", FoodSource.Seed);
        await SeedFoodAsync(connectionString, "Мой творог", FoodSource.User);

        await using var app = await StartApiAsync(connectionString);

        var user = await RegisterAsync(app, "suggestions-empty@example.com");

        var payload = await GetSuggestionsAsync(app, user.Token);

        // История пуста - окно добавления не должно быть пустым: показываем
        // стартовый набор каталога и честно говорим, что это не история.
        Assert.False(payload.FromHistory);
        var item = Assert.Single(payload.Items);
        Assert.Equal(seedFoodId, item.Id);
        Assert.Equal("Гречка, отварная", item.Name);
        Assert.Equal(FoodState.Cooked, item.State);
    }

    [Fact]
    public async Task Suggestions_list_recent_diary_foods_newest_first()
    {
        var connectionString = await MigrateAsync();
        var chickenId = await SeedFoodAsync(connectionString, "Куриная грудка, отварная", FoodSource.User);
        var oatmealId = await SeedFoodAsync(connectionString, "Овсянка, на воде", FoodSource.User);

        await using var app = await StartApiAsync(connectionString);

        var user = await RegisterAsync(app, "suggestions-history@example.com");

        await SeedDiaryAsync(connectionString, user.UserId, chickenId, MealKind.Breakfast, DateTimeOffset.UtcNow.AddMinutes(-10));
        await SeedDiaryAsync(connectionString, user.UserId, oatmealId, MealKind.Lunch, DateTimeOffset.UtcNow.AddMinutes(-1));

        var payload = await GetSuggestionsAsync(app, user.Token);

        Assert.True(payload.FromHistory);
        Assert.Equal(2, payload.Items.Count);

        // Свежая запись - первой: на экране быстрого ввода важнее то, что ели недавно.
        Assert.Equal(oatmealId, payload.Items[0].Id);
        Assert.Equal(chickenId, payload.Items[1].Id);
    }

    [Fact]
    public async Task Suggestions_do_not_show_foreign_diary()
    {
        var connectionString = await MigrateAsync();
        var seedFoodId = await SeedFoodAsync(connectionString, "Рис, отварной", FoodSource.Seed);
        var aliceFoodId = await SeedFoodAsync(connectionString, "Салат Алисы", FoodSource.User);

        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "suggestions-alice@example.com");
        var bob = await RegisterAsync(app, "suggestions-bob@example.com");

        await SeedDiaryAsync(connectionString, alice.UserId, aliceFoodId, MealKind.Breakfast, DateTimeOffset.UtcNow);

        var bobPayload = await GetSuggestionsAsync(app, bob.Token);

        // У Боба истории нет: он видит стартовый набор и не видит салат Алисы.
        Assert.False(bobPayload.FromHistory);
        Assert.Equal(seedFoodId, Assert.Single(bobPayload.Items).Id);

        var alicePayload = await GetSuggestionsAsync(app, alice.Token);

        Assert.True(alicePayload.FromHistory);
        Assert.Equal(aliceFoodId, Assert.Single(alicePayload.Items).Id);
    }

    [Fact]
    public async Task Suggestions_require_token()
    {
        var connectionString = await MigrateAsync();
        await using var app = await StartApiAsync(connectionString);

        using var response = await app.Client.GetAsync("/api/v1/foods/suggestions");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    private static async Task<SuggestionListPayload> GetSuggestionsAsync(ApiApp app, string token)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/api/v1/foods/suggestions");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);

        using var response = await app.Client.SendAsync(request);
        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<SuggestionListPayload>(JsonOptions);

        Assert.NotNull(payload);

        return payload;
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

    /// <summary>Чистые таблицы и строка подключения: тест не зависит от предыдущего.</summary>
    private async Task<string> MigrateAsync()
    {
        await database.ResetAsync();

        return database.ConnectionString;
    }

    private async Task<Guid> SeedFoodAsync(string connectionString, string name, FoodSource source)
    {
        var options = new DbContextOptionsBuilder<NormaDbContext>().UseNpgsql(connectionString).Options;

        await using var db = new NormaDbContext(options);

        var food = new Food
        {
            Id = Guid.NewGuid(),
            Source = source,
            State = FoodState.Cooked,
            BaseUnit = FoodUnit.Gram,
            KcalPer100g = 110,
            ProteinPer100g = 4.2,
            FatPer100g = 1.1,
            CarbsPer100g = 21.3,
        };

        food.Names.Add(new FoodName
        {
            Id = Guid.NewGuid(),
            Locale = "ru",
            Name = name,
            IsPrimary = true,
        });

        db.Foods.Add(food);
        await db.SaveChangesAsync();

        return food.Id;
    }

    /// <summary>
    /// Позиция дневника с явным временем: тест проверяет порядок «свежие первыми»
    /// и не должен зависеть от скорости записи через API.
    /// </summary>
    private async Task SeedDiaryAsync(
        string connectionString,
        Guid userId,
        Guid foodId,
        MealKind kind,
        DateTimeOffset createdAt)
    {
        var options = new DbContextOptionsBuilder<NormaDbContext>().UseNpgsql(connectionString).Options;

        await using var db = new NormaDbContext(options);

        var meal = new Meal
        {
            Id = Guid.NewGuid(),
            UserId = userId,
            Date = DateOnly.FromDateTime(createdAt.UtcDateTime),
            Kind = kind,
            CreatedAt = createdAt,
        };

        db.Meals.Add(meal);
        db.MealItems.Add(new MealItem
        {
            Id = Guid.NewGuid(),
            MealId = meal.Id,
            FoodId = foodId,
            Quantity = 100,
            Unit = FoodUnit.Gram,
            CreatedAt = createdAt,
        });

        await db.SaveChangesAsync();
    }

    private sealed record AuthPayload(Guid UserId, string Email, string Token);

    private sealed record SuggestionListPayload(IReadOnlyList<SuggestionPayload> Items, bool FromHistory);

    private sealed record SuggestionPayload(
        Guid Id,
        string Name,
        FoodState State,
        FoodUnit BaseUnit,
        double KcalPer100g);
}
