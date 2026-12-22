import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:norma_mobile/core/api_client.dart';
import 'package:norma_mobile/core/app_state.dart';
import 'package:norma_mobile/core/models.dart';
import 'package:norma_mobile/core/theme.dart';
import 'package:norma_mobile/screens/stats/stats_tab.dart';

/// Ответ /stats в том виде, в каком его отдает API.
Map<String, dynamic> statsJson() => {
  'from': '2026-12-16',
  'to': '2026-12-22',
  'days': [
    {
      'date': '2026-12-21',
      'kcal': 1900,
      'protein': 120.0,
      'fat': 60.0,
      'carbs': 210.0,
      'entries': 5,
      'weightKg': 70.5,
      'activityKcal': 240,
      'targetKcal': 2000,
      'diffKcal': -100,
    },
    {
      'date': '2026-12-22',
      'kcal': 2300,
      'protein': 130.0,
      'fat': 80.0,
      'carbs': 250.0,
      'entries': 6,
      'weightKg': 70.6,
      'activityKcal': 0,
      'targetKcal': 2000,
      'diffKcal': 300,
    },
  ],
  'averages': {
    'daysWithEntries': 2,
    'kcal': 2100.0,
    'protein': 125.0,
    'fat': 70.0,
    'carbs': 230.0,
    'activityKcal': 240,
    'targetKcal': 2000,
  },
  'deviation': {'targetKcal': 2000, 'diffKcal': 100, 'diffPercent': 5.0},
  'targetHint': null,
  'targetNote': 'Цель на каждую дату считается по весу и снимку профиля.',
};

Future<void> pumpStats(WidgetTester tester, Map<String, dynamic> payload) async {
  // Высокий экран: ListView строит только видимые элементы, а тест проверяет
  // и блоки ниже первого экрана.
  tester.view.physicalSize = const Size(430, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final client = MockClient((request) async {
    expect(request.url.path, endsWith('/stats'));
    return http.Response(
      jsonEncode(payload),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });

  final app = AppState(
    apiClient: ApiClient(
      baseUrl: 'http://127.0.0.1:9/api/v1',
      httpClient: client,
    ),
  );

  await tester.pumpWidget(
    AppScope(
      notifier: app,
      child: MaterialApp(
        theme: buildNormaLightTheme(),
        home: const Scaffold(body: StatsTab()),
      ),
    ),
  );

  // Запрос запускается после первого кадра.
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  // Даты форматируются по-русски («22 дек»), для этого нужны данные локали -
  // в приложении их подключает main.dart, в тесте включаем сами.
  setUpAll(() => initializeDateFormatting('ru_RU'));

  test('разбор ответа статистики', () {
    final stats = StatsPeriod.fromJson(statsJson());

    expect(stats.days.length, 2);
    expect(stats.days.first.kcal, 1900);
    expect(stats.averages.targetKcal, 2000);
    expect(stats.deviation!.diffKcal, 100);
    expect(stats.isEmpty, isFalse);
  });

  testWidgets('показывает KPI, отклонение и дни', (tester) async {
    await pumpStats(tester, statsJson());

    expect(find.text('Статистика'), findsOneWidget);
    expect(find.text('Калории'), findsOneWidget);
    // Сумма 1900 + 2300; ru_RU разделяет тысячи неразрывным пробелом.
    expect(find.textContaining(RegExp(r'4[\s\u00A0]200')), findsWidgets);
    expect(find.text('Отклонение от цели'), findsOneWidget);
    expect(find.textContaining('История по дням'), findsOneWidget);
    expect(find.textContaining('дней с записями: 2'), findsOneWidget);
  });

  testWidgets('пустой период объясняет, что делать', (tester) async {
    await pumpStats(tester, {
      'from': '2026-12-16',
      'to': '2026-12-22',
      'days': <Object>[],
      'averages': {
        'daysWithEntries': 0,
        'kcal': 0.0,
        'protein': 0.0,
        'fat': 0.0,
        'carbs': 0.0,
        'activityKcal': 0,
        'targetKcal': null,
      },
      'deviation': null,
      'targetHint': null,
      'targetNote': 'Заметка',
    });

    expect(find.text('За этот период записей нет.'), findsOneWidget);
  });
}
