using System.Collections.Concurrent;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting.Server;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Norma.Api.Features.Auth.Email;
using Norma.Api.Tests.Auth;

namespace Norma.Api.Tests;

/// <summary>
/// Поднимает реальный Kestrel в процессе теста на свободном порту и отдаёт
/// <see cref="HttpClient"/>. Общая обвязка для интеграционных тестов: каждый тест
/// получает свой экземпляр приложения и сам его гасит.
/// </summary>
public sealed class ApiApp : IAsyncDisposable
{
    private readonly WebApplication app;

    private ApiApp(WebApplication app, HttpClient client, CapturingEmailSender emailSender)
    {
        this.app = app;
        Client = client;
        EmailSender = emailSender;
    }

    public HttpClient Client { get; }

    /// <summary>
    /// Почта по умолчанию: письма не уходят, а коды остаются в памяти теста.
    /// Нужна регистрации, где аккаунт появляется только после подтверждения email.
    /// Тест может подставить свой отправитель через <c>configure</c> - тогда здесь
    /// окажется именно он.
    /// </summary>
    internal CapturingEmailSender EmailSender { get; }

    /// <param name="configure">
    /// Подмена конфигурации до регистрации сервисов: так тесты с Testcontainers
    /// подставляют строку подключения к своему контейнеру Postgres.
    /// </param>
    public static async Task<ApiApp> StartAsync(Action<WebApplicationBuilder>? configure = null)
    {
        var app = ApiHost.Build(["--urls", "http://127.0.0.1:0"], builder =>
        {
            // Тесты не зависят от окружения машины: иначе при Development
            // приложение на старте полезло бы применять миграции к локальной
            // базе разработчика. Свою схему каждый тест готовит сам.
            builder.Environment.EnvironmentName = "Testing";

            // Ошибки сервера собираем в память: без этого 500 в тесте - просто
            // код ответа, и причину приходится искать наугад.
            builder.Logging.AddProvider(LogCollector.Instance);

            // Регистрируем до configure: если тест подменит отправитель, DI возьмет
            // последнюю регистрацию, и ниже мы получим именно его экземпляр.
            builder.Services.AddSingleton<IEmailSender, CapturingEmailSender>();

            configure?.Invoke(builder);
        });

        await app.StartAsync();

        // Порт назначает ОС, поэтому адрес читаем у самого сервера, а не из
        // конфигурации.
        var address = app.Services
            .GetRequiredService<IServer>()
            .Features.Get<IServerAddressesFeature>()!
            .Addresses
            .Single();

        var emailSender = app.Services.GetRequiredService<IEmailSender>() as CapturingEmailSender
            ?? throw new InvalidOperationException(
                "Тестам нужен CapturingEmailSender: иначе код подтверждения некуда прочитать.");

        return new ApiApp(app, new HttpClient { BaseAddress = new Uri(address) }, emailSender);
    }

    /// <summary>Что сервер успел записать в лог за время прогона тестов.</summary>
    public static string CapturedLogs() => LogCollector.Dump();

    public async ValueTask DisposeAsync()
    {
        Client.Dispose();
        await app.StopAsync();
        await app.DisposeAsync();
    }
}

/// <summary>
/// Копит предупреждения и ошибки сервера, чтобы упавший тест мог показать
/// настоящую причину, а не только код ответа.
/// </summary>
internal sealed class LogCollector : ILoggerProvider
{
    private const int Limit = 200;

    private static readonly ConcurrentQueue<string> Lines = new();

    public static readonly LogCollector Instance = new();

    public ILogger CreateLogger(string categoryName) => new Entry(categoryName);

    public static string Dump() => Lines.IsEmpty ? "(лог пуст)" : string.Join(Environment.NewLine, Lines);

    public void Dispose()
    {
    }

    private static void Add(string line)
    {
        Lines.Enqueue(line);

        while (Lines.Count > Limit && Lines.TryDequeue(out _))
        {
        }
    }

    private sealed class Entry(string category) : ILogger
    {
        public IDisposable? BeginScope<TState>(TState state)
            where TState : notnull => null;

        public bool IsEnabled(LogLevel logLevel) => logLevel >= LogLevel.Warning;

        public void Log<TState>(
            LogLevel logLevel,
            EventId eventId,
            TState state,
            Exception? exception,
            Func<TState, Exception?, string> formatter)
        {
            if (!IsEnabled(logLevel))
            {
                return;
            }

            var message = formatter(state, exception);
            var suffix = exception is null ? string.Empty : $"{Environment.NewLine}{exception}";

            Add($"[{logLevel}] {category}: {message}{suffix}");
        }
    }
}
