namespace Norma.Core.Auth;

/// <summary>
/// Правила пароля: не короче 8 символов, латинские буквы, цифры и печатные знаки.
/// Заглавные и строчные одновременно не требуем - это злит сильнее, чем защищает.
/// Правила общие для сервера и клиента, поэтому живут в ядре чистой функцией.
/// </summary>
public static class PasswordPolicy
{
    public const int MinLength = 8;

    public const int MaxLength = 100;

    /// <summary>Знаки, которые разрешены вместе с латиницей и цифрами.</summary>
    public const string AllowedSpecials = "!@#$%^&*()-_=+[]{};:'\",.<>/?\\|~";

    /// <summary>
    /// Проверяет пароль и его повтор. Ключи ошибок - имена полей запроса
    /// (<c>password</c>, <c>passwordConfirm</c>), чтобы клиент показал их у полей.
    /// </summary>
    public static Dictionary<string, string[]> Validate(string? password, string? confirmation)
    {
        var errors = new Dictionary<string, string[]>(StringComparer.Ordinal);

        if (string.IsNullOrEmpty(password))
        {
            errors["password"] = ["Придумай пароль."];
        }
        else if (password.Length < MinLength)
        {
            errors["password"] = [$"Пароль должен быть не короче {MinLength} символов."];
        }
        else if (password.Length > MaxLength)
        {
            errors["password"] = [$"Пароль длиннее {MaxLength} символов - сократи."];
        }
        else if (password.Any(character => !IsAllowed(character)))
        {
            errors["password"] = ["Можно латинские буквы, цифры и знаки: " + AllowedSpecials + "."];
        }
        else if (!password.Any(IsLatinLetter))
        {
            errors["password"] = ["Добавь хотя бы одну латинскую букву."];
        }
        else if (!password.Any(char.IsAsciiDigit))
        {
            errors["password"] = ["Добавь хотя бы одну цифру."];
        }

        if (string.IsNullOrEmpty(confirmation))
        {
            errors["passwordConfirm"] = ["Повтори пароль."];
        }
        else if (!string.Equals(password, confirmation, StringComparison.Ordinal))
        {
            errors["passwordConfirm"] = ["Пароли не совпадают."];
        }

        return errors;
    }

    /// <summary>Латиница только латинская: кириллическая «а» в пароле - частая опечатка.</summary>
    public static bool IsLatinLetter(char character) =>
        character is >= 'a' and <= 'z' or >= 'A' and <= 'Z';

    private static bool IsAllowed(char character) =>
        IsLatinLetter(character) || char.IsAsciiDigit(character) || AllowedSpecials.Contains(character);
}
