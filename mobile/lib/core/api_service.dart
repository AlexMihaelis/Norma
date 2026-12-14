import 'api_client.dart';
import 'models.dart';

/// Методы API, которые нужны мобильным экранам.
class NormaApi {
  NormaApi(this.client);

  final ApiClient client;

  Future<Me> me() async =>
      Me.fromJson(Map<String, dynamic>.from(await client.get('/me') as Map));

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

  Future<WeightEntry> addWeight(double kg, String date) async =>
      WeightEntry.fromJson(
        Map<String, dynamic>.from(
          await client.post('/weight', body: {'kg': kg, 'date': date}) as Map,
        ),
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

  Future<RecipeList> recipes() async => RecipeList.fromJson(
    Map<String, dynamic>.from(await client.get('/recipes') as Map),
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
