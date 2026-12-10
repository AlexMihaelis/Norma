using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Norma.Api.Data;
using Norma.Api.Data.Entities;

namespace Norma.Api.Tests.Foods;

/// <summary>
/// Порции продукта: «яйцо = 55 г». Проверяем добавление, повтор без дубля,
/// изоляцию пользователей, удаление и валидацию.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class FoodPortionsTests
{
    private readonly PostgresFixture database;

    public FoodPortionsTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Add_portion_and_list_returns_it()
    {
        var connectionString = await MigrateAsync();
        var foodId = await SeedFoodAsync(connectionString, "Яйцо куриное");

        await using var app = await StartApiAsync(connectionString);
        var user = await RegisterAsync(app, "portions-add@example.com");

        using var added = await AddPortionAsync(app, user.Token, foodId, "яйцо", 55);

        Assert.Equal(HttpStatusCode.Created, added.StatusCode);

        var items = await ListPortionsAsync(app, user.Token, foodId);
        var portion = Assert.Single(items);
        Assert.Equal("яйцо", portion.Name);
        Assert.Equal(55, portion.Amount, precision: 3);
        Assert.Equal(foodId, portion.FoodId);
    }

    [Fact]
    public async Task Add_twice_does_not_create_duplicate()
    {
        var connectionString = await MigrateAsync();
        var foodId = await SeedFoodAsync(connectionString, "Яйцо куриное");

        await using var app = await StartApiAsync(connectionString);
        var user = await RegisterAsync(app, "portions-dup@example.com");

        using var first = await AddPortionAsync(app, user.Token, foodId, "яйцо", 55);
        using var second = await AddPortionAsync(app, user.Token, foodId, "яйцо", 60);

        Assert.Equal(HttpStatusCode.Created, first.StatusCode);
        Assert.Equal(HttpStatusCode.OK, second.StatusCode);

        var items = await ListPortionsAsync(app, user.Token, foodId);
        var portion = Assert.Single(items);

        // Существующая порция не перезаписывается весом из второго запроса.
        Assert.Equal(55, portion.Amount, precision: 3);
    }

    [Fact]
    public async Task Portions_are_per_user_and_can_be_deleted()
    {
        var connectionString = await MigrateAsync();
        var foodId = await SeedFoodAsync(connectionString, "Яйцо куриное");

        await using var app = await StartApiAsync(connectionString);
        var alice = await RegisterAsync(app, "portions-alice@example.com");
        var bob = await RegisterAsync(app, "portions-bob@example.com");

        using var added = await AddPortionAsync(app, alice.Token, foodId, "яйцо", 55);
        Assert.Equal(HttpStatusCode.Created, added.StatusCode);

        Assert.Empty(await ListPortionsAsync(app, bob.Token, foodId));

        using var deleted = await SendAsync(
            app,
            HttpMethod.Delete,
            $"/api/v1/foods/{foodId}/portions/{await GetPortionIdAsync(app, alice.Token, foodId)}",
            alice.Token);

        Assert.Equal(HttpStatusCode.NoContent, deleted.StatusCode);
        Assert.Empty(await ListPortionsAsync(app, alice.Token, foodId));
    }

    [Fact]
    public async Task Portion_validation_rejects_bad_name_and_amount()
    {
        var connectionString = await MigrateAsync();
        var foodId = await SeedFoodAsync(connectionString, "Яйцо куриное");

        await using var app = await StartApiAsync(connectionString);
        var user = await RegisterAsync(app, "portions-invalid@example.com");

        using var shortName = await AddPortionAsync(app, user.Token, foodId, "я", 55);
        using var zeroAmount = await AddPortionAsync(app, user.Token, foodId, "яйцо", 0);

        using var unknownFood = await AddPortionAsync(
            app, user.Token, Guid.NewGuid(), "яйцо", 55);

        Assert.Equal(HttpStatusCode.BadRequest, shortName.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, zeroAmount.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, unknownFood.StatusCode);
    }

    private static async Task<HttpResponseMessage> AddPortionAsync(
        ApiApp app,
        string token,
        Guid foodId,
        string name,
        double amount) =>
        await SendAsync(
            app,
            HttpMethod.Post,
            $"/api/v1/foods/{foodId}/portions",
            token,
            new { name, amount });

    private static async Task<List<PortionPayload>> ListPortionsAsync(
        ApiApp app,
        string token,
        Guid foodId)
    {
        using var response = await SendAsync(
            app, HttpMethod.Get, $"/api/v1/foods/{foodId}/portions", token);

        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<PortionListPayload>();

        Assert.NotNull(payload);

        return payload.Items.ToList();
    }

    private static async Task<Guid> GetPortionIdAsync(ApiApp app, string token, Guid foodId)
    {
        var items = await ListPortionsAsync(app, token, foodId);

        return items.Single().Id;
    }

    private static async Task<HttpResponseMessage> SendAsync(
        ApiApp app,
        HttpMethod method,
        string url,
        string token,
        object? body = null)
    {
        var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);

        if (body is not null)
        {
            request.Content = JsonContent.Create(body);
        }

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

    private async Task<string> MigrateAsync()
    {
        await database.ResetAsync();

        return database.ConnectionString;
    }

    private async Task<Guid> SeedFoodAsync(string connectionString, string name)
    {
        var options = new DbContextOptionsBuilder<NormaDbContext>().UseNpgsql(connectionString).Options;

        await using var db = new NormaDbContext(options);

        var food = new Food
        {
            Id = Guid.NewGuid(),
            Source = FoodSource.User,
            State = FoodState.Raw,
            BaseUnit = FoodUnit.Gram,
            KcalPer100g = 143,
            ProteinPer100g = 12.6,
            FatPer100g = 9.5,
            CarbsPer100g = 0.7,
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

    private sealed record AuthPayload(Guid UserId, string Email, string Token);

    private sealed record PortionPayload(Guid Id, Guid FoodId, string Name, double Amount);

    private sealed record PortionListPayload(IReadOnlyList<PortionPayload> Items);
}
