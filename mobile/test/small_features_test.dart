import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:norma_mobile/core/api_client.dart';
import 'package:norma_mobile/core/app_state.dart';
import 'package:norma_mobile/core/theme.dart';
import 'package:norma_mobile/screens/diary/add_entry_sheet.dart';
import 'package:norma_mobile/screens/profile/body_measurements_screen.dart';

/// Заглушки ответов: кириллица требует charset, иначе http.Response не кодирует.
http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> food(String name) => {
  'id': '11111111-1111-1111-1111-111111111111',
  'name': name,
  'baseUnit': 'Gram',
  'kcalPer100g': 120.0,
  'proteinPer100g': 5.0,
  'fatPer100g': 3.0,
  'carbsPer100g': 18.0,
};

Future<void> pumpApp(WidgetTester tester, Widget child, MockClient client) async {
  tester.view.physicalSize = const Size(430, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final app = AppState(
    apiClient: ApiClient(baseUrl: 'http://127.0.0.1:9/api/v1', httpClient: client),
  );

  await tester.pumpWidget(
    AppScope(
      notifier: app,
      child: MaterialApp(
        theme: buildNormaLightTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );

  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  testWidgets('штрихкод подставляет продукт в окно приема', (tester) async {
    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/recipes')) {
        return jsonResponse({'items': <Object>[]}, 200);
      }

      if (path.endsWith('/foods/favorites')) {
        return jsonResponse({'items': <Object>[]}, 200);
      }

      if (path.contains('/foods/barcode/')) {
        return jsonResponse(food('Молоко «Простоквашино»'), 200);
      }

      if (path.contains('/portions')) {
        return jsonResponse({'items': <Object>[]}, 200);
      }

      return jsonResponse({'title': 'not found'}, 404);
    });

    await pumpApp(
      tester,
      AddEntrySheet(meal: 'Breakfast', date: '2026-12-22'),
      client,
    );

    await tester.tap(find.byTooltip('Найти по штрихкоду'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '4600000000000');
    await tester.tap(find.text('Найти'));
    await tester.pumpAndSettle();

    expect(find.text('Молоко «Простоквашино»'), findsWidgets);
    expect(
      find.textContaining('Продукт найден по штрихкоду'),
      findsOneWidget,
    );
  });

  testWidgets('избранное показывается до поиска', (tester) async {
    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/recipes')) {
        return jsonResponse({'items': <Object>[]}, 200);
      }

      if (path.endsWith('/foods/favorites')) {
        return jsonResponse({
          'items': [
            {
              'foodId': '22222222-2222-2222-2222-222222222222',
              'name': 'Творог 5%',
              'baseUnit': 'Gram',
              'kcalPer100g': 121.0,
              'proteinPer100g': 17.0,
              'fatPer100g': 5.0,
              'carbsPer100g': 3.0,
              'addedAt': '2026-12-20T10:00:00+00:00',
            },
          ],
        }, 200);
      }

      return jsonResponse({'title': 'not found'}, 404);
    });

    await pumpApp(
      tester,
      AddEntrySheet(meal: 'Breakfast', date: '2026-12-22'),
      client,
    );

    expect(find.text('Избранное'), findsOneWidget);
    expect(find.text('Творог 5%'), findsOneWidget);
  });

  testWidgets('обхваты показывают последние замеры', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path.endsWith('/body/latest')) {
        return jsonResponse({
          'items': [
            {
              'kind': 'Waist',
              'date': '2026-12-21',
              'cm': 72.5,
              'previousDate': '2026-12-14',
              'previousCm': 73.5,
              'deltaCm': -1.0,
            },
          ],
        }, 200);
      }

      return jsonResponse({'title': 'not found'}, 404);
    });

    await pumpApp(tester, const BodyMeasurementsScreen(), client);

    expect(find.text('Обхваты'), findsOneWidget);
    expect(find.text('Талия'), findsOneWidget);
    expect(find.text('72,5 см'), findsOneWidget);
    expect(find.text('-1'), findsOneWidget);
  });
}
