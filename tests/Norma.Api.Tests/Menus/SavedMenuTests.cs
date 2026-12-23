using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Norma.Api.Features.Auth.Email;
using Norma.Api.Tests.Auth;

namespace Norma.Api.Tests.Menus;

/// <summary>
/// Сохранённое меню: история, ссылка, копирование себе и фиксация приема в
/// дневник с прогрессом по совпадению блюд и граммовок.
/// </summary>
[Collection(PostgresCollection.Name)]
public sealed class SavedMenuTests
{
    private const string Password = "correct-horse-battery-1";

    private readonly PostgresFixture database;
    private readonly CapturingEmailSender sender = new();

    public SavedMenuTests(PostgresFixture database) => this.database = database;

    [Fact]
    public async Task Menu_is_saved_and_listed_in_history()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-history@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 1);

        Assert.Equal(1, menu.DaysCount);
        Assert.True(menu.IsOwn);
        Assert.False(menu.HasShareLink);

        using var history = await SendAsync(app, HttpMethod.Get, "/api/v1/menus", alice.Token);
        Assert.Equal(HttpStatusCode.OK, history.StatusCode);

        var list = await history.Content.ReadFromJsonAsync<MenuListPayload>();
        Assert.NotNull(list);
        Assert.Single(list.Items);
    }

    [Fact]
    public async Task Shared_menu_opens_for_logged_in_user_and_can_be_copied()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-share-alice@example.com");
        var bob = await RegisterAsync(app, "menu-share-bob@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 1);

        using var share = await SendAsync(app, HttpMethod.Post, $"/api/v1/menus/{menu.Id}/share", alice.Token);
        share.EnsureSuccessStatusCode();

        var token = (await share.Content.ReadFromJsonAsync<SharePayload>())!.Token;

        using var anonymous = await app.Client.GetAsync($"/api/v1/menus/shared/{token}");
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);

        using var open = await SendAsync(app, HttpMethod.Get, $"/api/v1/menus/shared/{token}", bob.Token);
        Assert.Equal(HttpStatusCode.OK, open.StatusCode);

        var shared = await open.Content.ReadFromJsonAsync<SavedMenuPayload>();
        Assert.NotNull(shared);
        Assert.False(shared.IsOwn);
        Assert.Equal("Пользователь", shared.AuthorName);

        using var copy = await SendAsync(app, HttpMethod.Post, $"/api/v1/menus/shared/{token}/copy", bob.Token);
        Assert.Equal(HttpStatusCode.Created, copy.StatusCode);

        var copied = await copy.Content.ReadFromJsonAsync<SavedMenuPayload>();
        Assert.NotNull(copied);
        Assert.True(copied.IsOwn);
        Assert.NotEqual(menu.Id, copied.Id);

        using var bobHistory = await SendAsync(app, HttpMethod.Get, "/api/v1/menus", bob.Token);
        var bobList = await bobHistory.Content.ReadFromJsonAsync<MenuListPayload>();
        Assert.Single(bobList!.Items);
    }

    [Fact]
    public async Task Fix_meal_writes_diary_and_updates_progress()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-fix@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 1);

        Assert.Equal(0, menu.Progress.Percent);

        using var fix = await SendAsync(
            app,
            HttpMethod.Post,
            $"/api/v1/menus/{menu.Id}/fix",
            alice.Token,
            new
            {
                dayNumber = 1,
                meal = "Lunch",
                items = new[] { new { sourceId = food, grams = 100 } },
            });

        Assert.Equal(HttpStatusCode.OK, fix.StatusCode);

        var fixedMenu = await fix.Content.ReadFromJsonAsync<SavedMenuPayload>();
        Assert.NotNull(fixedMenu);
        Assert.Equal(100, fixedMenu.Progress.Percent);
        Assert.Equal(1, fixedMenu.Progress.MatchedItems);
        Assert.Equal(1, fixedMenu.Progress.TotalItems);

        using var diary = await SendAsync(app, HttpMethod.Get, "/api/v1/diary", alice.Token);
        Assert.Equal(HttpStatusCode.OK, diary.StatusCode);

        var day = await diary.Content.ReadFromJsonAsync<DiaryPayload>();
        Assert.NotNull(day);
        Assert.Equal(120, day.Totals.Kcal);
    }

    [Fact]
    public async Task Whole_day_can_be_fixed_at_once()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-fix-day@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 1);

        using var fix = await SendAsync(
            app,
            HttpMethod.Post,
            $"/api/v1/menus/{menu.Id}/fix-day",
            alice.Token,
            new { dayNumber = 1 });

        fix.EnsureSuccessStatusCode();

        var updated = await fix.Content.ReadFromJsonAsync<SavedMenuPayload>();
        Assert.NotNull(updated);
        Assert.Equal(100, updated.Progress.Percent);
        Assert.Equal(1, updated.Progress.MatchedItems);

        // Блюда дня уже в дневнике на сегодняшнюю дату.
        using var diary = await SendAsync(app, HttpMethod.Get, "/api/v1/diary", alice.Token);
        Assert.Equal(HttpStatusCode.OK, diary.StatusCode);
        Assert.Contains("Тестовый продукт", await diary.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Whole_day_can_be_fixed_with_custom_grams()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-fix-day-grams@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 1);

        using var fix = await SendAsync(
            app,
            HttpMethod.Post,
            $"/api/v1/menus/{menu.Id}/fix-day",
            alice.Token,
            new
            {
                dayNumber = 1,
                meals = new[]
                {
                    new
                    {
                        meal = "Lunch",
                        items = new[] { new { sourceId = food, grams = 110 } },
                    },
                },
            });

        fix.EnsureSuccessStatusCode();

        var updated = await fix.Content.ReadFromJsonAsync<SavedMenuPayload>();
        Assert.NotNull(updated);
        Assert.Equal(100, updated.Progress.Percent);

        using var diary = await SendAsync(app, HttpMethod.Get, "/api/v1/diary", alice.Token);
        var day = await diary.Content.ReadFromJsonAsync<DiaryPayload>();
        Assert.NotNull(day);
        Assert.Equal(132, day.Totals.Kcal);
    }

    [Fact]
    public async Task Future_day_cannot_be_fixed_at_once()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-fix-day-future@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 2);

        using var fix = await SendAsync(
            app,
            HttpMethod.Post,
            $"/api/v1/menus/{menu.Id}/fix-day",
            alice.Token,
            new { dayNumber = 2 });

        // Второй день меню - завтра; писать в будущее нельзя.
        Assert.Equal(HttpStatusCode.BadRequest, fix.StatusCode);
    }

    [Fact]
    public async Task Future_menu_day_cannot_be_fixed()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-future@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var menu = await SaveMenuAsync(app, alice.Token, food, days: 2);

        using var fix = await SendAsync(
            app,
            HttpMethod.Post,
            $"/api/v1/menus/{menu.Id}/fix",
            alice.Token,
            new
            {
                dayNumber = 2,
                meal = "Lunch",
                items = new[] { new { sourceId = food, grams = 100 } },
            });

        Assert.Equal(HttpStatusCode.BadRequest, fix.StatusCode);
    }

    [Fact]
    public async Task Progress_is_available_before_the_menu_is_saved()
    {
        var connectionString = await ResetAsync();
        await using var app = await StartApiAsync(connectionString);

        var alice = await RegisterAsync(app, "menu-progress-preview@example.com");
        var food = await CreateFoodAsync(app, alice.Token);
        var days = MenuDays(food, 1);

        // Пока в дневнике пусто, меню не съедено ни на одно блюдо.
        using var empty = await SendAsync(
            app, HttpMethod.Post, "/api/v1/menus/progress", alice.Token, new { days });
        empty.EnsureSuccessStatusCode();

        var before = await empty.Content.ReadFromJsonAsync<ProgressPayload>();
        Assert.NotNull(before);
        Assert.Equal(0, before.Percent);
        Assert.Equal(1, before.TotalItems);

        using var add = await SendAsync(app, HttpMethod.Post, "/api/v1/diary", alice.Token, new
        {
            meal = "Lunch",
            foodId = food,
            quantity = 100,
        });
        add.EnsureSuccessStatusCode();

        // То же меню, но уже без сохранения в историю: прогресс пересчитан по сегодняшнему дню.
        using var filled = await SendAsync(
            app, HttpMethod.Post, "/api/v1/menus/progress", alice.Token, new { days });
        filled.EnsureSuccessStatusCode();

        var after = await filled.Content.ReadFromJsonAsync<ProgressPayload>();
        Assert.NotNull(after);
        Assert.Equal(100, after.Percent);
        Assert.Equal(1, after.MatchedItems);

        using var unauthorized = await app.Client.PostAsJsonAsync(
            "/api/v1/menus/progress", new { days });
        Assert.Equal(HttpStatusCode.Unauthorized, unauthorized.StatusCode);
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

    private static async Task<Guid> CreateFoodAsync(ApiApp app, string token)
    {
        using var response = await SendAsync(app, HttpMethod.Post, "/api/v1/foods", token, new
        {
            name = $"Тестовый продукт {Guid.NewGuid():N}",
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

    /// <summary>Дни меню из одного и того же блюда: пригодится и сохранению, и прогрессу.</summary>
    private static List<object> MenuDays(Guid foodId, int days) =>
        Enumerable.Range(1, days)
            .Select(number => (object)new
            {
                dayNumber = number,
                meals = new[]
                {
                    new
                    {
                        meal = "Lunch",
                        recipeId = foodId.ToString(),
                        recipeName = "Тестовый продукт",
                        grams = 100.0,
                        kcal = 120.0,
                        proteinG = 5.0,
                        fatG = 3.0,
                        carbsG = 18.0,
                        unit = "Gram",
                    },
                },
                kcal = 120.0,
                proteinG = 5.0,
                fatG = 3.0,
                carbsG = 18.0,
            })
            .ToList();

    private static async Task<SavedMenuPayload> SaveMenuAsync(
        ApiApp app, string token, Guid foodId, int days)
    {
        var menuDays = MenuDays(foodId, days);

        using var response = await SendAsync(
            app,
            HttpMethod.Post,
            "/api/v1/menus",
            token,
            new { days = menuDays });

        response.EnsureSuccessStatusCode();

        var payload = await response.Content.ReadFromJsonAsync<SavedMenuPayload>();
        Assert.NotNull(payload);

        return payload;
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

    private sealed record ProgressPayload(int Percent, int MatchedItems, int TotalItems);

    private sealed record SavedMenuPayload(
        Guid Id,
        int DaysCount,
        bool IsOwn,
        string? AuthorName,
        bool HasShareLink,
        ProgressPayload Progress);

    private sealed record MenuSummaryPayload(Guid Id, int DaysCount);

    private sealed record MenuListPayload(List<MenuSummaryPayload> Items);

    private sealed record DiaryPayload(DiaryTotalsPayload Totals);

    private sealed record DiaryTotalsPayload(int Kcal);
}
