import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:norma_mobile/core/api_client.dart';
import 'package:norma_mobile/core/app_state.dart';
import 'package:norma_mobile/core/theme.dart';
import 'package:norma_mobile/screens/recipes/recipe_form_screen.dart';
import 'package:norma_mobile/screens/recipes/recipes_tab.dart';

/// Ответ списка рецептов: поле scope проверяет сам тест через MockClient.
http.Response jsonResponse(Object body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> recipeSummary(String name, {bool isOwn = true}) => {
  'id': '11111111-1111-1111-1111-111111111111',
  'name': name,
  'grams': 300.0,
  'kcalPer100g': 120.0,
  'proteinPer100g': 5.0,
  'fatPer100g': 3.0,
  'carbsPer100g': 18.0,
  'kcal': 360.0,
  'ingredientCount': 2,
  'tags': <String>[],
  'autoTags': <String>[],
  'isFavorite': false,
  'manualNutrition': false,
  'cookingMinutes': 15,
  'photoDataUrl': null,
  'createdAt': '2026-12-22T10:00:00+00:00',
  'isPublic': !isOwn,
  'isOwn': isOwn,
  'authorName': isOwn ? null : 'Аня',
  'hasShareLink': false,
};

Map<String, dynamic> recipeDetail(String name) => {
  ...recipeSummary(name),
  'instructions': 'Смешать.',
  'ingredients': [
    {
      'foodId': '22222222-2222-2222-2222-222222222222',
      'name': 'Овсянка',
      'grams': 100.0,
      'kcal': 350.0,
      'kcalPer100g': 350.0,
      'proteinPer100g': 12.0,
      'fatPer100g': 6.0,
      'carbsPer100g': 60.0,
    },
  ],
};

Future<void> pumpScreen(
  WidgetTester tester,
  Widget child,
  MockClient client,
) async {
  tester.view.physicalSize = const Size(430, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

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
        home: Scaffold(body: child),
      ),
    ),
  );

  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  testWidgets('вкладка «Общие» просит scope=public', (tester) async {
    final requestedScopes = <String>[];

    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/recipes')) {
        requestedScopes.add(request.url.queryParameters['scope'] ?? 'all');
        final scope = request.url.queryParameters['scope'];
        return jsonResponse({
          'items': scope == 'public'
              ? [recipeSummary('Сырники', isOwn: false)]
              : <Object>[],
        }, 200);
      }

      return jsonResponse({'title': 'not found'}, 404);
    });

    await pumpScreen(tester, const RecipesTab(), client);

    expect(find.textContaining('Своих рецептов пока нет'), findsOneWidget);

    await tester.tap(find.text('Общие'));
    await tester.pumpAndSettle();

    expect(requestedScopes, contains('public'));
    expect(find.text('Сырники'), findsOneWidget);
  });

  testWidgets('форма создаёт рецепт с составом', (tester) async {
    Map<String, dynamic>? sent;

    final client = MockClient((request) async {
      final path = request.url.path;

      if (path.endsWith('/recipes/tags')) {
        return jsonResponse({'items': <Object>[]}, 200);
      }

      if (path.endsWith('/foods/search') && request.method == 'GET') {
        return jsonResponse({
          'items': [
            {
              'id': '22222222-2222-2222-2222-222222222222',
              'name': 'Овсянка',
              'baseUnit': 'Gram',
              'kcalPer100g': 350.0,
              'proteinPer100g': 12.0,
              'fatPer100g': 6.0,
              'carbsPer100g': 60.0,
            },
          ],
        }, 200);
      }

      if (path.endsWith('/recipes') && request.method == 'POST') {
        sent = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        return jsonResponse(recipeDetail('Моя овсянка'), 201);
      }

      return jsonResponse({'title': 'not found'}, 404);
    });

    await pumpScreen(tester, const RecipeFormScreen(), client);

    await tester.enterText(find.byType(TextField).first, 'Моя овсянка');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Продукт'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'овсян');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Овсянка').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Создать рецепт'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(sent, isNotNull);
    expect(sent!['name'], 'Моя овсянка');
    expect((sent!['ingredients'] as List).length, 1);
    expect(
      (sent!['ingredients'] as List).first['foodId'],
      '22222222-2222-2222-2222-222222222222',
    );
  });
}
