import 'dart:convert';

import 'api_client.dart';
import 'models.dart';

/// Методы API, которые нужны мобильным экранам.
class NormaApi {
  NormaApi(this.client);

  final ApiClient client;

  Future<Me> me() async =>
      Me.fromJson(Map<String, dynamic>.from(await client.get('/me') as Map));

  /// Регистрация идёт тремя шагами: код на почту, проверка кода, пароль.
  /// Раньше здесь был один запрос `email + пароль`, но сервер теперь создаёт
  /// аккаунт только по билету с подтверждённой почтой.
  Future<void> requestRegisterCode(String email) async {
    await client.post('/auth/register/code', body: {'email': email.trim()});
  }

  Future<String> confirmRegisterCode(String email, String code) async =>
      _ticketFrom(
        await client.post(
          '/auth/register/verify',
          body: {'email': email.trim(), 'code': code},
        ),
      );

  Future<AuthResponse> register(String ticket, String password) async =>
      AuthResponse.fromJson(
        Map<String, dynamic>.from(
          await client.post(
            '/auth/register',
            body: {
              'ticket': ticket,
              'password': password,
              'passwordConfirm': password,
            },
          ) as Map,
        ),
      );

  /// Сброс пароля - те же шаги, но другой срез: код, билет, новый пароль.
  Future<void> requestPasswordCode(String email) async {
    await client.post('/auth/password/code', body: {'email': email.trim()});
  }

  Future<String> confirmPasswordCode(String email, String code) async =>
      _ticketFrom(
        await client.post(
          '/auth/password/verify',
          body: {'email': email.trim(), 'code': code},
        ),
      );

  Future<void> resetPassword(String ticket, String password) async {
    await client.post(
      '/auth/password/reset',
      body: {
        'ticket': ticket,
        'password': password,
        'passwordConfirm': password,
      },
    );
  }

  String _ticketFrom(dynamic payload) {
    final ticket = Map<String, dynamic>.from(payload as Map)['ticket'];

    if (ticket is! String || ticket.isEmpty) {
      throw const ApiException(0, 'Сервер не выдал подтверждение, попробуй ещё раз.');
    }

    return ticket;
  }

  Future<Profile?> profile() async {
    try {
      final payload = await client.get('/me/profile');
      return Profile.fromJson(Map<String, dynamic>.from(payload as Map));
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<Plan> plan() async => Plan.fromJson(
    Map<String, dynamic>.from(await client.get('/plan') as Map),
  );

  Future<WeightList> weights() async => WeightList.fromJson(
    Map<String, dynamic>.from(await client.get('/weight') as Map),
  );

  Future<WeightTrend> weightTrend() async => WeightTrend.fromJson(
    Map<String, dynamic>.from(await client.get('/weight/trend') as Map),
  );

  /// Статистика за период: съеденное по дням, средние, отклонение от цели.
  /// «Повторить день»: по умолчанию копирует предыдущий день в выбранный.
  Future<RepeatDayResult> repeatDiaryDay(String date) async =>
      RepeatDayResult.fromJson(
        Map<String, dynamic>.from(
          await client.post('/diary/repeat', body: {'date': date}) as Map,
        ),
      );

  /// Продукт по штрихкоду: сначала кэш в каталоге, потом Open Food Facts.
  Future<FoodSummary> lookupBarcode(String barcode) async => FoodSummary.fromJson(
    Map<String, dynamic>.from(await client.get('/foods/barcode/$barcode') as Map),
  );

  /// Избранные продукты: сервер отдает foodId вместо id, приводим к FoodSummary.
  Future<List<FoodSummary>> favorites() async {
    final payload = Map<String, dynamic>.from(
      await client.get('/foods/favorites') as Map,
    );

    return ((payload['items'] as List?) ?? [])
        .map((item) {
          final map = Map<String, dynamic>.from(item as Map);
          return FoodSummary.fromJson({...map, 'id': map['foodId']});
        })
        .toList();
  }

  Future<void> addFavorite(String foodId) async {
    await client.post('/foods/favorites', body: {'foodId': foodId});
  }

  Future<void> deleteFavorite(String foodId) async {
    await client.delete('/foods/favorites/$foodId');
  }

  /// Порции выбранного продукта: «яйцо = 55 г».
  Future<List<FoodPortion>> portions(String foodId) async {
    final payload = Map<String, dynamic>.from(
      await client.get('/foods/$foodId/portions') as Map,
    );

    return ((payload['items'] as List?) ?? [])
        .map((item) => FoodPortion.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<FoodPortion> addPortion(
    String foodId,
    String name,
    double amount,
  ) async => FoodPortion.fromJson(
    Map<String, dynamic>.from(
      await client.post(
        '/foods/$foodId/portions',
        body: {'name': name, 'amount': amount},
      ) as Map,
    ),
  );

  Future<void> deletePortion(String foodId, String portionId) async {
    await client.delete('/foods/$foodId/portions/$portionId');
  }

  /// Последние обхваты по видам: то, что показываем в профиле.
  Future<List<BodyMeasurementLatest>> bodyMeasurements() async {
    final payload = Map<String, dynamic>.from(
      await client.get('/body/latest') as Map,
    );

    return ((payload['items'] as List?) ?? [])
        .map(
          (item) => BodyMeasurementLatest.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  Future<BodyMeasurementLatest> addBodyMeasurement(
    String kind,
    double cm,
    String date,
  ) async => BodyMeasurementLatest.fromJson(
    Map<String, dynamic>.from(
      await client.post(
        '/body',
        body: {'kind': kind, 'cm': cm, 'date': date},
      ) as Map,
    ),
  );

  /// Выгрузка всех данных одним JSON: в мобильном кладём текстом в буфер.
  Future<String> exportData() async => jsonEncode(await client.get('/me/export'));

  /// Удаление аккаунта: данные уходят каскадом на сервере.
  Future<void> deleteAccount() async {
    await client.delete('/me');
  }

  Future<StatsPeriod> stats(String from, String to) async =>
      StatsPeriod.fromJson(
        Map<String, dynamic>.from(
          await client.get('/stats', query: {'from': from, 'to': to}) as Map,
        ),
      );

  /// Сохраненное меню в историю: снимок дней, который не меняется задним числом.
  Future<SavedMenu> saveMenu(List<MenuDay> days) async => SavedMenu.fromJson(
    Map<String, dynamic>.from(
      await client.post(
        '/menus',
        body: {
          'days': days
              .map(
                (day) => {
                  'dayNumber': day.dayNumber,
                  'meals': day.meals
                      .map(
                        (meal) => {
                          'meal': meal.meal,
                          'recipeId': meal.recipeId,
                          'recipeName': meal.recipeName,
                          'grams': meal.grams,
                          'kcal': meal.kcal,
                          'proteinG': meal.proteinG,
                          'fatG': meal.fatG,
                          'carbsG': meal.carbsG,
                          'unit': meal.unit,
                        },
                      )
                      .toList(),
                  'kcal': day.kcal,
                  'proteinG': day.proteinG,
                  'fatG': day.fatG,
                  'carbsG': day.carbsG,
                },
              )
              .toList(),
        },
      ) as Map,
    ),
  );

  Future<List<SavedMenuSummary>> menuHistory() async {
    final payload = Map<String, dynamic>.from(
      await client.get('/menus') as Map,
    );

    return ((payload['items'] as List?) ?? [])
        .map((item) => SavedMenuSummary.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<SavedMenu> savedMenu(String id) async => SavedMenu.fromJson(
    Map<String, dynamic>.from(await client.get('/menus/$id') as Map),
  );

  /// Ссылка на меню: токен, из которого собирается адрес /shared/menu/{token}.
  Future<String> shareSavedMenu(String id) async {
    final payload = Map<String, dynamic>.from(
      await client.post('/menus/$id/share', body: const <String, dynamic>{}) as Map,
    );

    return '${payload['token']}';
  }

  Future<void> revokeSavedMenuShare(String id) async {
    await client.delete('/menus/$id/share');
  }

  Future<SavedMenu> sharedMenu(String token) async => SavedMenu.fromJson(
    Map<String, dynamic>.from(
      await client.get('/menus/shared/${Uri.encodeComponent(token)}') as Map,
    ),
  );

  /// «Сохранить себе»: копия чужого меню в свою историю.
  Future<SavedMenu> copySharedMenu(String token) async => SavedMenu.fromJson(
    Map<String, dynamic>.from(
      await client.post(
        '/menus/shared/${Uri.encodeComponent(token)}/copy',
        body: const <String, dynamic>{},
      ) as Map,
    ),
  );

  /// Фиксация целого рациона (дня меню): все блюда всех приемов одной операцией.
  Future<SavedMenu> fixMenuDay(String menuId, int dayNumber) async =>
      SavedMenu.fromJson(
        Map<String, dynamic>.from(
          await client.post(
            '/menus/$menuId/fix-day',
            body: {'dayNumber': dayNumber},
          ) as Map,
        ),
      );

  /// Фиксация приема в дневник на дату дня меню. Будущие дни сервер не пустит.
  Future<SavedMenu> fixMenuMeal(
    String menuId,
    int dayNumber,
    String meal,
    List<MenuFixItem> items,
  ) async => SavedMenu.fromJson(
    Map<String, dynamic>.from(
      await client.post(
        '/menus/$menuId/fix',
        body: {
          'dayNumber': dayNumber,
          'meal': meal,
          'items': items.map((item) => item.toJson()).toList(),
        },
      ) as Map,
    ),
  );

  Future<WeightEntry> addWeight(double kg, String date) async =>
      WeightEntry.fromJson(
        Map<String, dynamic>.from(
          await client.post('/weight', body: {'kg': kg, 'date': date}) as Map,
        ),
      );

  Future<Profile> saveProfile({
    required String? sex,
    required String? birthDate,
    required double? heightCm,
    required String? activity,
    required String? goal,
    required double? targetWeightKg,
    required double? kgPerWeek,
  }) async => Profile.fromJson(
    Map<String, dynamic>.from(
      await client.put(
        '/me/profile',
        body: {
          'sex': sex,
          'birthDate': birthDate,
          'heightCm': heightCm,
          'activity': activity,
          'goal': goal,
          'targetWeightKg': targetWeightKg,
          'kgPerWeek': kgPerWeek,
        },
      ) as Map,
    ),
  );

  Future<Me> updateNickname(String nickname) async => Me.fromJson(
    Map<String, dynamic>.from(
      await client.put('/me/nickname', body: {'nickname': nickname}) as Map,
    ),
  );

  Future<Me> uploadAvatar(String dataUrl) async => Me.fromJson(
    Map<String, dynamic>.from(
      await client.put('/me/avatar', body: {'dataUrl': dataUrl}) as Map,
    ),
  );

  Future<Me> removeAvatar() async => Me.fromJson(
    Map<String, dynamic>.from(await client.delete('/me/avatar') as Map),
  );

  Future<DiaryDay> diary(String date) async => DiaryDay.fromJson(
    Map<String, dynamic>.from(
      await client.get('/diary', query: {'date': date}) as Map,
    ),
  );

  Future<void> deleteDiaryEntry(String id) async {
    await client.delete('/diary/$id');
  }

  Future<WaterDay> water(String date) async => WaterDay.fromJson(
    Map<String, dynamic>.from(
      await client.get('/water', query: {'date': date}) as Map,
    ),
  );

  Future<ActivityDay> activity(String date) async => ActivityDay.fromJson(
    Map<String, dynamic>.from(
      await client.get('/activity', query: {'date': date}) as Map,
    ),
  );

  Future<void> addActivity(String kind, int minutes, String date) async {
    await client.post(
      '/activity',
      body: {'kind': kind, 'minutes': minutes, 'date': date},
    );
  }

  Future<void> addWater(int ml, String date) async {
    await client.post('/water', body: {'ml': ml, 'date': date});
  }

  Future<void> removeLastWater(String date) async {
    await client.delete('/water/last?date=$date');
  }

  /// Рецепты: `mine` - только свои, `public` - общие, `all` - оба (дневник и меню).
  Future<RecipeList> recipes({String scope = 'all'}) async =>
      RecipeList.fromJson(
        Map<String, dynamic>.from(
          await client.get('/recipes', query: {'scope': scope}) as Map,
        ),
      );

  Future<List<RecipeTag>> recipeTags() async {
    final payload = Map<String, dynamic>.from(
      await client.get('/recipes/tags') as Map,
    );

    return ((payload['items'] as List?) ?? [])
        .map((item) => RecipeTag.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<RecipeDetail> createRecipe(RecipeDraft draft) async =>
      RecipeDetail.fromJson(
        Map<String, dynamic>.from(
          await client.post('/recipes', body: draft.toJson()) as Map,
        ),
      );

  /// Замена полная: чего нет в черновике, того не будет и в рецепте.
  Future<RecipeDetail> updateRecipe(String id, RecipeDraft draft) async =>
      RecipeDetail.fromJson(
        Map<String, dynamic>.from(
          await client.put('/recipes/$id', body: draft.toJson()) as Map,
        ),
      );

  /// Ссылка на рецепт: токен для адреса /shared/recipe/{token}.
  Future<String> shareRecipe(String id) async {
    final payload = Map<String, dynamic>.from(
      await client.post('/recipes/$id/share', body: const <String, dynamic>{}) as Map,
    );

    return '${payload['token']}';
  }

  Future<void> revokeRecipeShare(String id) async {
    await client.delete('/recipes/$id/share');
  }

  Future<RecipeDetail> recipe(String id) async => RecipeDetail.fromJson(
    Map<String, dynamic>.from(await client.get('/recipes/$id') as Map),
  );

  Future<void> setRecipeFavorite(String id, bool favorite) async {
    await client.put('/recipes/$id/favorite', body: {'isFavorite': favorite});
  }

  Future<FoodSearchResponse> searchFoods(String query) async =>
      FoodSearchResponse.fromJson(
        Map<String, dynamic>.from(
          await client.get('/foods/search', query: {'q': query}) as Map,
        ),
      );

  Future<void> addDiaryEntry({
    required String meal,
    required String date,
    required double quantity,
    String? foodId,
    String? recipeId,
  }) async {
    await client.post(
      '/diary',
      body: {
        'meal': meal,
        'date': date,
        'quantity': quantity,
        'foodId': ?foodId,
        'recipeId': ?recipeId,
      },
    );
  }

  Future<List<FoodSummary>> menuFoods() async {
    final payload = Map<String, dynamic>.from(
      await client.get('/menu/foods') as Map,
    );
    return ((payload['items'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => FoodSummary.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<MenuResponse> customMenu(
    int days,
    List<Map<String, dynamic>> plan,
  ) async => MenuResponse.fromJson(
    Map<String, dynamic>.from(
      await client.post('/menu/custom', body: {'days': days, 'plan': plan})
          as Map,
    ),
  );

  Future<List<MenuAllergen>> menuAllergens() async {
    final payload = Map<String, dynamic>.from(
      await client.get('/menu/allergens') as Map,
    );
    return ((payload['items'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => MenuAllergen.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<MenuResponse> generateMenu({
    required int days,
    required List<String> allergens,
    required int seed,
  }) async => MenuResponse.fromJson(
    Map<String, dynamic>.from(
      await client.post(
        '/menu',
        body: {'days': days, 'allergens': allergens, 'seed': seed},
      ) as Map,
    ),
  );

  /// План, только если профиль и вес уже заполнены: иначе null, без запроса /plan.
  Future<Plan?> planIfReady() async {
    final profileValue = await profile();
    final weightsValue = await weights();

    if (profileValue == null ||
        !profileValue.isFilled ||
        weightsValue.items.isEmpty) {
      return null;
    }

    return plan();
  }
}
