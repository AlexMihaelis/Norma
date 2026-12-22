namespace Norma.Api.Tests.Auth;

/// <summary>
/// Часы, которые двигает тест. Иначе проверка «код истёк» и «повторная отправка
/// через три минуты» спала бы по-настоящему.
/// </summary>
internal sealed class TestClock : TimeProvider
{
    private DateTimeOffset now = DateTimeOffset.UtcNow;

    public override DateTimeOffset GetUtcNow() => now;

    public void Advance(TimeSpan delta) => now += delta;
}
