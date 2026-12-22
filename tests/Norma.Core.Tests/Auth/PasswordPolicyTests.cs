using Norma.Core.Auth;

namespace Norma.Core.Tests.Auth;

/// <summary>Правила пароля: длина, латиница, цифры и повтор.</summary>
public sealed class PasswordPolicyTests
{
    [Fact]
    public void Standard_password_is_accepted()
    {
        var errors = PasswordPolicy.Validate("norma2026", "norma2026");

        Assert.Empty(errors);
    }

    [Fact]
    public void Special_characters_are_allowed()
    {
        var errors = PasswordPolicy.Validate("Norma!2026#ok", "Norma!2026#ok");

        Assert.Empty(errors);
    }

    [Fact]
    public void Short_password_is_rejected()
    {
        var errors = PasswordPolicy.Validate("norma26", "norma26");

        Assert.True(errors.ContainsKey("password"));
        Assert.Contains("8", errors["password"][0]);
    }

    [Fact]
    public void Password_without_digit_is_rejected()
    {
        var errors = PasswordPolicy.Validate("norma-norma", "norma-norma");

        Assert.Contains("цифру", errors["password"][0]);
    }

    [Fact]
    public void Password_without_latin_letter_is_rejected()
    {
        var errors = PasswordPolicy.Validate("12345678", "12345678");

        Assert.Contains("букву", errors["password"][0]);
    }

    [Fact]
    public void Cyrillic_password_is_rejected()
    {
        var errors = PasswordPolicy.Validate("норма2026", "норма2026");

        Assert.Contains("латинские", errors["password"][0]);
    }

    [Fact]
    public void Space_inside_password_is_rejected()
    {
        var errors = PasswordPolicy.Validate("norma 2026", "norma 2026");

        Assert.Contains("латинские", errors["password"][0]);
    }

    [Fact]
    public void Mismatched_confirmation_is_rejected()
    {
        var errors = PasswordPolicy.Validate("norma2026", "norma2027");

        Assert.Contains("не совпадают", errors["passwordConfirm"][0]);
    }

    [Fact]
    public void Empty_confirmation_is_rejected()
    {
        var errors = PasswordPolicy.Validate("norma2026", null);

        Assert.Contains("Повтори", errors["passwordConfirm"][0]);
    }

    [Fact]
    public void Too_long_password_is_rejected()
    {
        var password = "a1" + new string('b', PasswordPolicy.MaxLength);

        var errors = PasswordPolicy.Validate(password, password);

        Assert.Contains("длиннее", errors["password"][0]);
    }
}
