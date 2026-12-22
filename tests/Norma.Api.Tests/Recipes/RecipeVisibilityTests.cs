using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Norma.Api.Features.Auth.Email;
using Norma.Api.Tests.Auth;

namespace Norma.Api.Tests.Recipes;

/// <summary>
/// Видимость рецептов: приватный виден только автору, публичный - всем и годится
/// для дневника, а ссылка открывает даже приватный рецепт вошедшему пользователю.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class RecipeVisibilityTests
{
    private const string Password = "correct-horse-battery-1";

    private readonly PostgresFixture database;
    private readonly CapturingEmailSender sender = new();

    public RecipeVisibilityTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Private_recipe_is_hidden_from_other_users()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "visibility-alice@example.com");
        var bob = await RegisterAsync(app, "visibility-bob@example.com");
        var food = await CreateFoodAsync(app, alice.Token, "Рис");
        var recipe = await CreateRecipeAsync(app, alice.Token, "Рис с овощами", food, isPublic: false);

        Assert.False(recipe.IsPublic);
        Assert.True(recipe.IsOwn);

        Assert.Empty(await ListAsync(app, bob.Token, "mine"));
        Assert.Empty(await ListAsync(app, bob.Token, "public"));
        Assert.Empty(await ListAsync(app, bob.Token, "all"));

        using var get = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes/{recipe.Id}", bob.Token);
        Assert.Equal(HttpStatusCode.NotFound, get.StatusCode);
    }

    [Fact]
    public async Task Public_recipe_is_visible_and_usable_by_other_users()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "public-alice@example.com");
        var bob = await RegisterAsync(app, "public-bob@example.com");
        var food = await CreateFoodAsync(app, alice.Token, "Гречка");
        var recipe = await CreateRecipeAsync(app, alice.Token, "Гречка по-домашнему", food, isPublic: true);

        var own = await ListAsync(app, alice.Token, "mine");
        Assert.Single(own);
        Assert.True(own[0].IsOwn);

        // Свой публичный рецепт автор видит и в «Общих»: именно оттуда он
        // понимает, что рецепт действительно открыт другим.
        var ownPublic = await ListAsync(app, alice.Token, "public");
        Assert.Single(ownPublic);
        Assert.True(ownPublic[0].IsOwn);

        var shared = await ListAsync(app, bob.Token, "public");
        Assert.Single(shared);
        Assert.False(shared[0].IsOwn);
        Assert.Equal("Пользователь", shared[0].AuthorName);

        Assert.Single(await ListAsync(app, bob.Token, "all"));
        Assert.Empty(await ListAsync(app, bob.Token, "mine"));

        using var get = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes/{recipe.Id}", bob.Token);
        Assert.Equal(HttpStatusCode.OK, get.StatusCode);

        var detail = await get.Content.ReadFromJsonAsync<RecipePayload>();
        Assert.NotNull(detail);
        Assert.True(detail.IsPublic);
        Assert.False(detail.IsOwn);

        // Публичный рецепт можно записать в свой дневник.
        using var add = await SendAsync(app, HttpMethod.Post, "/api/v1/diary", bob.Token, new
        {
            meal = "Lunch",
            recipeId = recipe.Id,
            quantity = 150,
        });

        Assert.Equal(HttpStatusCode.Created, add.StatusCode);
    }

    [Fact]
    public async Task Public_recipe_stays_editable_only_by_author()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "edit-alice@example.com");
        var bob = await RegisterAsync(app, "edit-bob@example.com");
        var food = await CreateFoodAsync(app, alice.Token, "Овсянка");
        var recipe = await CreateRecipeAsync(app, alice.Token, "Овсянка", food, isPublic: true);

        using var update = await SendAsync(app, HttpMethod.Put, $"/api/v1/recipes/{recipe.Id}", bob.Token, new
        {
            name = "Чужое название",
            ingredients = new[] { new { foodId = food, grams = 100 } },
            isPublic = true,
        });

        using var delete = await SendAsync(app, HttpMethod.Delete, $"/api/v1/recipes/{recipe.Id}", bob.Token);
        using var share = await SendAsync(app, HttpMethod.Post, $"/api/v1/recipes/{recipe.Id}/share", bob.Token);

        Assert.Equal(HttpStatusCode.NotFound, update.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, delete.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, share.StatusCode);
    }

    [Fact]
    public async Task Share_link_opens_private_recipe_for_logged_in_user()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "share-alice@example.com");
        var bob = await RegisterAsync(app, "share-bob@example.com");
        var food = await CreateFoodAsync(app, alice.Token, "Курица");
        var recipe = await CreateRecipeAsync(app, alice.Token, "Курица с чесноком", food, isPublic: false);

        using var unknown = await SendAsync(app, HttpMethod.Get, "/api/v1/recipes/shared/unknown-token-1234567890", bob.Token);
        Assert.Equal(HttpStatusCode.NotFound, unknown.StatusCode);

        using var share = await SendAsync(app, HttpMethod.Post, $"/api/v1/recipes/{recipe.Id}/share", alice.Token);
        share.EnsureSuccessStatusCode();

        var payload = await share.Content.ReadFromJsonAsync<SharePayload>();
        Assert.NotNull(payload);
        Assert.False(string.IsNullOrWhiteSpace(payload.Token));

        // Повторный запрос отдает тот же токен, а не ломает уже отправленную ссылку.
        using var again = await SendAsync(app, HttpMethod.Post, $"/api/v1/recipes/{recipe.Id}/share", alice.Token);
        var second = await again.Content.ReadFromJsonAsync<SharePayload>();
        Assert.Equal(payload.Token, second?.Token);

        using var anonymous = await app.Client.GetAsync($"/api/v1/recipes/shared/{payload.Token}");
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);

        using var open = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes/shared/{payload.Token}", bob.Token);
        Assert.Equal(HttpStatusCode.OK, open.StatusCode);

        var shared = await open.Content.ReadFromJsonAsync<RecipePayload>();
        Assert.NotNull(shared);
        Assert.False(shared.IsPublic);
        Assert.False(shared.IsOwn);
        Assert.False(shared.HasShareLink);

        using var revoke = await SendAsync(app, HttpMethod.Delete, $"/api/v1/recipes/{recipe.Id}/share", alice.Token);
        Assert.Equal(HttpStatusCode.NoContent, revoke.StatusCode);

        using var revoked = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes/shared/{payload.Token}", bob.Token);
        Assert.Equal(HttpStatusCode.NotFound, revoked.StatusCode);
    }

    [Fact]
    public async Task Author_sees_share_state_in_recipe()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "state-alice@example.com");
        var food = await CreateFoodAsync(app, alice.Token, "Сыр");
        var recipe = await CreateRecipeAsync(app, alice.Token, "Сырники", food, isPublic: true);

        using var before = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes/{recipe.Id}", alice.Token);
        var beforePayload = await before.Content.ReadFromJsonAsync<RecipePayload>();
        Assert.False(beforePayload?.HasShareLink);

        using var share = await SendAsync(app, HttpMethod.Post, $"/api/v1/recipes/{recipe.Id}/share", alice.Token);
        Assert.Equal(HttpStatusCode.OK, share.StatusCode);

        using var after = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes/{recipe.Id}", alice.Token);
        var afterPayload = await after.Content.ReadFromJsonAsync<RecipePayload>();
        Assert.True(afterPayload?.HasShareLink);
    }

    private static async Task<HttpResponseMessage> SendAsync(
        ApiApp app, HttpMethod method, string url, string token, object? body = null)
    {
        var request = new HttpRequestMessage(method, url);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);

        if (body is not null)
        {
            request.Content = JsonContent.Create(body);
        }

        return await app.Client.SendAsync(request);
    }

    private static async Task<Guid> CreateFoodAsync(ApiApp app, string token, string name)
    {
        using var response = await SendAsync(app, HttpMethod.Post, "/api/v1/foods", token, new
        {
            name = $"{name} {Guid.NewGuid():N}",
            kcalPer100 = 120,
            proteinPer100 = 5,
            fatPer100 = 3,
            carbsPer100 = 18,
        });

        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<FoodPayload>();
        Assert.NotNull(payload);

        return payload.Id;
    }

    private static async Task<RecipePayload> CreateRecipeAsync(
        ApiApp app, string token, string name, Guid foodId, bool isPublic)
    {
        using var response = await SendAsync(app, HttpMethod.Post, "/api/v1/recipes", token, new
        {
            name,
            isPublic,
            ingredients = new[] { new { foodId, grams = 100 } },
        });

        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<RecipePayload>();
        Assert.NotNull(payload);

        return payload;
    }

    private static async Task<IReadOnlyList<RecipeSummaryPayload>> ListAsync(
        ApiApp app, string token, string scope)
    {
        using var response = await SendAsync(app, HttpMethod.Get, $"/api/v1/recipes?scope={scope}", token);
        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<RecipeListPayload>();
        Assert.NotNull(payload);

        return payload.Items;
    }

    private async Task<AuthPayload> RegisterAsync(ApiApp app, string email)
    {
        using var response = await RegistrationFlow.RegisterAsync(app, sender, email, Password);

        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<AuthPayload>();
        Assert.NotNull(payload);

        return payload;
    }

    private Task<ApiApp> StartApiAsync(string connectionString) =>
        ApiApp.StartAsync(builder =>
        {
            builder.Configuration.AddInMemoryCollection(
                new Dictionary<string, string?>
                {
                    ["ConnectionStrings:Norma"] = connectionString,
                });

            builder.Services.AddSingleton<IEmailSender>(sender);
        });

    private async Task<string> ResetAsync()
    {
        await database.ResetAsync();
        return database.ConnectionString;
    }

    private sealed record AuthPayload(Guid UserId, string Email, string Token);

    private sealed record FoodPayload(Guid Id);

    private sealed record SharePayload(string Token);

    private sealed record RecipePayload(
        Guid Id,
        bool IsPublic,
        bool IsOwn,
        string? AuthorName,
        bool HasShareLink);

    private sealed record RecipeSummaryPayload(
        Guid Id,
        bool IsPublic,
        bool IsOwn,
        string? AuthorName);

    private sealed record RecipeListPayload(List<RecipeSummaryPayload> Items);
}
