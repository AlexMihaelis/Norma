import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:norma_mobile/core/api_client.dart';
import 'package:norma_mobile/core/app_state.dart';
import 'package:norma_mobile/core/theme.dart';
import 'package:norma_mobile/screens/auth/login_screen.dart';

/// Экран входа теперь многошаговый: проверяем, что шаги переключаются и что
/// пустая почта не отправляет запрос в сеть (у теста сети нет вообще -
/// адрес API указывает на закрытый порт).
void main() {
  Future<void> pumpLogin(WidgetTester tester) async {
    final app = AppState(
      apiClient: ApiClient(baseUrl: 'http://127.0.0.1:9/api/v1'),
    );

    await tester.pumpWidget(
      AppScope(
        notifier: app,
        child: MaterialApp(
          theme: buildNormaLightTheme(),
          home: const LoginScreen(),
        ),
      ),
    );
  }

  testWidgets('регистрация начинается с почты', (tester) async {
    await pumpLogin(tester);

    expect(find.text('Войти'), findsOneWidget);
    expect(find.text('Забыли пароль?'), findsOneWidget);

    await tester.tap(find.text('Регистрация'));
    await tester.pumpAndSettle();

    // Первый шаг - только почта: пароля на экране еще нет.
    expect(find.text('Получить код'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Пароль'), findsNothing);
    expect(find.text('Назад'), findsOneWidget);
  });

  testWidgets('пустая почта не уходит в сеть', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Регистрация'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Получить код'));
    await tester.pump();

    expect(find.text('Введи email полностью'), findsOneWidget);
  });

  testWidgets('сброс пароля открывается ссылкой на входе', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Забыли пароль?'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Сброс пароля'), findsOneWidget);
    expect(find.text('Получить код'), findsOneWidget);
    expect(find.text('Назад'), findsOneWidget);
  });

  testWidgets('с шага почты можно вернуться ко входу', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Регистрация'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Назад'));
    await tester.pumpAndSettle();

    expect(find.text('Войти'), findsOneWidget);
    expect(find.text('Получить код'), findsNothing);
  });
}
