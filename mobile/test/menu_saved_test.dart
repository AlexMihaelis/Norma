import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:norma_mobile/core/api_client.dart';
import 'package:norma_mobile/core/app_state.dart';
import 'package:norma_mobile/core/theme.dart';
import 'package:norma_mobile/screens/menu/menu_tab.dart';

/// Меню из одного дня и одного приема: этого хватает, чтобы проверить
/// сохранение, прогресс и фиксацию приема.
Map<String, dynamic> menuJson() => {
  'fitsCorridor': true,
  'meetsVariety': true,
  'message': null,
  'days': [
    {
      'dayNumber': 1,
      'meals': [
        {
          'meal': 'Lunch',
          'recipeId': '11111111-1111-1111-1111-111111111111',
          'recipeName': 'Овсянка',
          'grams': 300.0,
          'kcal': 450.0,
          'proteinG': 18.0,
          'fatG': 9.0,
          'carbsG': 70.0,
          'unit': 'Gram',
        },
      ],
      'kcal': 450.0,
      'proteinG': 18.0,
      'fatG': 9.0,
      'carbsG': 70.0,
    },
  ],
  'shoppingList': <Object>[],
  'averageKcal': 450.0,
  'averageProteinG': 18.0,
  'averageFatG': 9.0,
  'averageCarbsG': 70.0,
  'distinctRecipes': 1,
  'varietyTarget': 1,
};

Map<String, dynamic> savedMenuJson({int matched = 0}) => {
  'id': '22222222-2222-2222-2222-222222222222',
  'title': 'Меню на день',
  'startDate': '2026-12-22',
  'daysCount': 1,
  'days': menuJson()['days'],
  'isOwn': true,
  'authorName': null,
  'hasShareLink': false,
  'progress': {
    'percent': matched == 0 ? 0 : 100,
    'matchedItems': matched,
    'totalItems': 1,
    'meals': [
      {'dayNumber': 1, 'meal': 'Lunch', 'fixed': matched > 0},
    ],
  },
};

/// Ответ JSON: без charset в заголовке `http.Response` не сможет закодировать
/// кириллицу и упадет с "Contains invalid characters".
http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> pumpMenu(WidgetTester tester) async {
  tester.view.physicalSize = const Size(430, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final client = MockClient((request) async {
    final path = request.url.path;

    if (path.endsWith('/menu/allergens')) {
      return jsonResponse({'items': <Object>[]}, 200);
    }

    if (path.endsWith('/menu') && request.method == 'POST') {
      return jsonResponse(menuJson(), 200);
    }

    if (path.endsWith('/menus') && request.method == 'POST') {
      return jsonResponse(savedMenuJson(), 201);
    }

    if (path.contains('/menus/') && path.endsWith('/fix')) {
      return jsonResponse(savedMenuJson(matched: 1), 200);
    }

    if (path.contains('/menus/') && path.endsWith('/fix-day')) {
      return jsonResponse(savedMenuJson(matched: 1), 200);
    }

    if (path.endsWith('/menus') && request.method == 'GET') {
      return jsonResponse({'items': <Object>[]}, 200);
    }

    return jsonResponse({'title': 'not found'}, 404);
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
        home: const Scaffold(body: MenuTab()),
      ),
    ),
  );

  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  testWidgets('сохранение показывает прогресс по меню', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Составить'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('В коридоре'), findsOneWidget);
    expect(find.text('Овсянка'), findsOneWidget);

    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Прогресс по меню'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.textContaining('Совпадений с дневником: 0 из 1'), findsOneWidget);
  });

  testWidgets('фиксация приема обновляет прогресс', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Составить'));
    await tester.pump();
    await tester.pumpAndSettle();

    // Сначала сохраняем: фиксация работает по снимку меню.
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Зафиксировать прием'));
    await tester.pumpAndSettle();

    // В окне фиксации та же кнопка подтверждает запись.
    await tester.tap(find.widgetWithText(ElevatedButton, 'Зафиксировать'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('100%'), findsOneWidget);
    // Зафиксированный прием больше не предлагает «плюсик».
    expect(find.byTooltip('Зафиксировать прием'), findsNothing);
  });

  testWidgets('плюсик у дня фиксирует весь рацион', (tester) async {
    await pumpMenu(tester);

    await tester.tap(find.text('Составить'));
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Зафиксировать весь рацион'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('100%'), findsOneWidget);
    expect(find.textContaining('Рацион дня 1 записан'), findsOneWidget);
  });
}
