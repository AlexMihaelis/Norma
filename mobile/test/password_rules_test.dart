import 'package:flutter_test/flutter_test.dart';
import 'package:norma_mobile/core/password_rules.dart';

/// Правила пароля в мобильном клиенте повторяют серверную политику
/// (`Norma.Core/Auth/PasswordPolicy`): тест держит их синхронными.
void main() {
  test('короткий пароль не проходит', () {
    expect(describePasswordProblem('Ab1', 'Ab1'), 'Минимум 8 символов.');
  });

  test('без латинской буквы не проходит', () {
    expect(describePasswordProblem('12345678', '12345678'),
        'Добавь хотя бы одну латинскую букву.');
  });

  test('без цифры не проходит', () {
    expect(describePasswordProblem('correct-horse', 'correct-horse'),
        'Добавь хотя бы одну цифру.');
  });

  test('повтор должен совпадать', () {
    expect(describePasswordProblem('correct-horse-1', 'correct-horse-2'),
        'Пароли не совпадают.');
  });

  test('пустой пароль просит придумать', () {
    expect(describePasswordProblem('', ''), 'Придумай пароль.');
  });

  test('годный пароль проходит', () {
    expect(describePasswordProblem('correct-horse-battery-1', 'correct-horse-battery-1'),
        isNull);
  });
}
