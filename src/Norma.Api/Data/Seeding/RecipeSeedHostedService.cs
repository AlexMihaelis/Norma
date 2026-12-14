namespace Norma.Api.Data.Seeding;

/// <summary>
/// Догружает стартовые рецепты уже существующим пользователям после старта
/// приложения. Новым пользователям их отдает срез регистрации, если сид включен.
/// </summary>
internal sealed class RecipeSeedHostedService(
    IServiceScopeFactory scopes,
    TimeProvider clock,
    ILogger<RecipeSeedHostedService> logger) : IHostedService
{
    public async Task StartAsync(CancellationToken cancellationToken)
    {
        try
        {
            using var scope = scopes.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<NormaDbContext>();

            var added = await RecipeSeeder.SeedAsync(db, clock, logger, cancellationToken);

            if (added > 0)
            {
                logger.LogInformation("Стартовые рецепты загружены: {Count} шт.", added);
            }
        }
        catch (Exception exception)
        {
            // Без стартовых рецептов приложение работает: пользователь создаст свои.
            logger.LogWarning(exception, "Стартовые рецепты не загружены.");
        }
    }

    public Task StopAsync(CancellationToken cancellationToken) => Task.CompletedTask;
}
