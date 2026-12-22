/// Правила пароля - те же, что на сервере (`Norma.Core/Auth/PasswordPolicy`):
/// минимум 8 символов, хотя бы одна латинская буква и хотя бы одна цифра.
/// Функция чистая, поэтому её удобно проверить тестом без приложения.
library;

final _letter = RegExp(r'[A-Za-z]');
final _digit = RegExp(r'\d');

/// Первая проблема пароля простыми словами или `null`, если пароль готов.
String? describePasswordProblem(String password, String confirm) {
  if (password.isEmpty) {
    return 'Придумай пароль.';
  }

  if (password.length < 8) {
    return 'Минимум 8 символов.';
  }

  if (password.length > 100) {
    return 'Не больше 100 символов.';
  }

  if (!_letter.hasMatch(password)) {
    return 'Добавь хотя бы одну латинскую букву.';
  }

  if (!_digit.hasMatch(password)) {
    return 'Добавь хотя бы одну цифру.';
  }

  if (password != confirm) {
    return 'Пароли не совпадают.';
  }

  return null;
}
