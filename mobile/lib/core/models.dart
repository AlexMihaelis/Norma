import 'dates.dart';

double _double(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0;
}

double? _doubleOrNull(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

int _int(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

List<String> _strings(dynamic value) {
  if (value is List) {
    return value.map((item) => '$item').toList();
  }
  return const [];
}

class AuthResponse {
  AuthResponse({
    required this.userId,
    required this.email,
    required this.token,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) => AuthResponse(
    userId: '${json['userId']}',
    email: '${json['email']}',
    token: '${json['token']}',
  );

  final String userId;
  final String email;
  final String token;
}

class Me {
  Me({
    required this.userId,
    required this.email,
    required this.nickname,
    required this.avatarDataUrl,
  });

  factory Me.fromJson(Map<String, dynamic> json) => Me(
    userId: '${json['userId']}',
    email: '${json['email']}',
    nickname: json['nickname'] as String?,
    avatarDataUrl: json['avatarDataUrl'] as String?,
  );

  final String userId;
  final String email;
  final String? nickname;
  final String? avatarDataUrl;

  String get displayName {
    final nick = nickname?.trim();
    if (nick != null && nick.isNotEmpty) return nick;
    final local = email.split('@').first;
    return local.isEmpty ? 'Друг' : local[0].toUpperCase() + local.substring(1);
  }
}

class Profile {
  Profile({
    required this.sex,
    required this.birthDate,
    required this.heightCm,
    required this.activity,
    required this.goal,
    required this.targetWeightKg,
    required this.kgPerWeek,
  });

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    sex: json['sex'] as String?,
    birthDate: json['birthDate'] as String?,
    heightCm: _doubleOrNull(json['heightCm']),
    activity: json['activity'] as String?,
    goal: json['goal'] as String?,
    targetWeightKg: _doubleOrNull(json['targetWeightKg']),
    kgPerWeek: _doubleOrNull(json['kgPerWeek']),
  );

  final String? sex;
  final String? birthDate;
  final double? heightCm;
  final String? activity;
  final String? goal;
  final double? targetWeightKg;
  final double? kgPerWeek;

  bool get isFilled =>
      sex != null &&
      birthDate != null &&
      heightCm != null &&
      activity != null &&
      goal != null;
}

class Plan {
  Plan({
    required this.targetKcal,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
  });

  factory Plan.fromJson(Map<String, dynamic> json) {
    final macros = json['macros'] is Map ? json['macros'] as Map : const {};
    return Plan(
      targetKcal: _double(json['targetKcal']),
      proteinG: _double(macros['proteinG']),
      fatG: _double(macros['fatG']),
      carbsG: _double(macros['carbsG']),
    );
  }

  final double targetKcal;
  final double proteinG;
  final double fatG;
  final double carbsG;
}

class WeightEntry {
  WeightEntry({required this.id, required this.date, required this.kg});

  factory WeightEntry.fromJson(Map<String, dynamic> json) => WeightEntry(
    id: '${json['id']}',
    date: '${json['date']}',
    kg: _double(json['kg']),
  );

  final String id;
  final String date;
  final double kg;
}

class WeightList {
  WeightList({required this.items});

  factory WeightList.fromJson(Map<String, dynamic> json) => WeightList(
    items: ((json['items'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => WeightEntry.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
  );

  final List<WeightEntry> items;
}

class WeightTrend {
  WeightTrend({
    required this.currentEmaKg,
    required this.rateKgPerWeek,
    required this.targetKg,
    required this.bmi,
    required this.bmiCategory,
  });

  factory WeightTrend.fromJson(Map<String, dynamic> json) => WeightTrend(
    currentEmaKg: _doubleOrNull(json['currentEmaKg']),
    rateKgPerWeek: _doubleOrNull(json['rateKgPerWeek']),
    targetKg: _doubleOrNull(json['targetKg']),
    bmi: _doubleOrNull(json['bmi']),
    bmiCategory: json['bmiCategory'] as String?,
  );

  final double? currentEmaKg;
  final double? rateKgPerWeek;
  final double? targetKg;
  final double? bmi;
  final String? bmiCategory;
}

class DiaryTotals {
  DiaryTotals({
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
  });

  factory DiaryTotals.fromJson(Map<String, dynamic> json) => DiaryTotals(
    kcal: _double(json['kcal']),
    protein: _double(json['protein']),
    fat: _double(json['fat']),
    carbs: _double(json['carbs']),
  );

  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
}

class DiaryEntry {
  DiaryEntry({
    required this.id,
    required this.foodName,
    required this.quantity,
    required this.unit,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
  });

  factory DiaryEntry.fromJson(Map<String, dynamic> json) => DiaryEntry(
    id: '${json['id']}',
    foodName: '${json['foodName']}',
    quantity: _double(json['quantity']),
    unit: '${json['unit']}',
    kcal: _double(json['kcal']),
    protein: _double(json['protein']),
    fat: _double(json['fat']),
    carbs: _double(json['carbs']),
  );

  final String id;
  final String foodName;
  final double quantity;
  final String unit;
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
}

class DiaryMeal {
  DiaryMeal({required this.kind, required this.items, required this.totals});

  factory DiaryMeal.fromJson(Map<String, dynamic> json) => DiaryMeal(
    kind: '${json['kind']}',
    items: ((json['items'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => DiaryEntry.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    totals: DiaryTotals.fromJson(
      (json['totals'] as Map?)?.cast<String, dynamic>() ?? const {},
    ),
  );

  final String kind;
  final List<DiaryEntry> items;
  final DiaryTotals totals;
}

class DiaryDay {
  DiaryDay({required this.date, required this.meals, required this.totals});

  factory DiaryDay.fromJson(Map<String, dynamic> json) => DiaryDay(
    date: '${json['date']}',
    meals: ((json['meals'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => DiaryMeal.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    totals: DiaryTotals.fromJson(
      (json['totals'] as Map?)?.cast<String, dynamic>() ?? const {},
    ),
  );

  final String date;
  final List<DiaryMeal> meals;
  final DiaryTotals totals;
}

class WaterDay {
  WaterDay({
    required this.drunkMl,
    required this.normMl,
    required this.remainingMl,
  });

  factory WaterDay.fromJson(Map<String, dynamic> json) => WaterDay(
    drunkMl: _int(json['drunkMl']),
    normMl: _doubleOrNull(json['normMl']),
    remainingMl: _doubleOrNull(json['remainingMl']),
  );

  final int drunkMl;
  final double? normMl;
  final double? remainingMl;
}

class ActivityRecord {
  ActivityRecord({
    required this.id,
    required this.date,
    required this.kind,
    required this.minutes,
    required this.kcal,
  });

  factory ActivityRecord.fromJson(Map<String, dynamic> json) => ActivityRecord(
    id: '${json['id']}',
    date: '${json['date']}',
    kind: '${json['kind']}',
    minutes: _int(json['minutes']),
    kcal: _double(json['kcal']),
  );

  final String id;
  final String date;
  final String kind;
  final int minutes;
  final double kcal;
}

class ActivityDay {
  ActivityDay({
    required this.date,
    required this.items,
    required this.totalKcal,
  });

  factory ActivityDay.fromJson(Map<String, dynamic> json) => ActivityDay(
    date: '${json['date']}',
    items: ((json['items'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => ActivityRecord.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    totalKcal: _double(json['totalKcal']),
  );

  final String date;
  final List<ActivityRecord> items;
  final double totalKcal;

  int get totalMinutes => items.fold(0, (sum, item) => sum + item.minutes);
}

const activityKindTitles = <String, String>{
  'Walking': 'Ходьба',
  'Running': 'Бег',
  'Cycling': 'Велосипед',
  'Swimming': 'Плавание',
  'StrengthTraining': 'Силовая',
  'Yoga': 'Йога',
  'Dancing': 'Танцы',
  'Hiking': 'Поход',
  'RowingMachine': 'Гребной тренажер',
  'DownhillSkiing': 'Горные лыжи',
};

class FoodSummary {
  FoodSummary({
    required this.id,
    required this.name,
    required this.baseUnit,
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.fatPer100g,
    required this.carbsPer100g,
  });

  factory FoodSummary.fromJson(Map<String, dynamic> json) => FoodSummary(
    id: '${json['id']}',
    name: '${json['name']}',
    baseUnit: '${json['baseUnit'] ?? 'Gram'}',
    kcalPer100g: _double(json['kcalPer100g']),
    proteinPer100g: _double(json['proteinPer100g']),
    fatPer100g: _double(json['fatPer100g']),
    carbsPer100g: _double(json['carbsPer100g']),
  );

  final String id;
  final String name;
  final String baseUnit;
  final double kcalPer100g;
  final double proteinPer100g;
  final double fatPer100g;
  final double carbsPer100g;
}

class FoodSearchResponse {
  FoodSearchResponse({required this.items});

  factory FoodSearchResponse.fromJson(Map<String, dynamic> json) =>
      FoodSearchResponse(
        items: ((json['items'] as List?) ?? [])
            .whereType<Map>()
            .map(
              (item) => FoodSummary.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(),
      );

  final List<FoodSummary> items;
}

class RecipeIngredient {
  RecipeIngredient({
    required this.foodId,
    required this.name,
    required this.grams,
    required this.kcal,
  });

  factory RecipeIngredient.fromJson(Map<String, dynamic> json) =>
      RecipeIngredient(
        foodId: '${json['foodId']}',
        name: '${json['name']}',
        grams: _double(json['grams']),
        kcal: _double(json['kcal']),
      );

  final String foodId;
  final String name;
  final double grams;
  final double kcal;
}

class RecipeDetail {
  RecipeDetail({
    required this.id,
    required this.name,
    required this.grams,
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.fatPer100g,
    required this.carbsPer100g,
    required this.kcal,
    required this.tags,
    required this.cookingMinutes,
    required this.instructions,
    required this.ingredients,
    required this.isFavorite,
    required this.isOwn,
    required this.isPublic,
    required this.hasShareLink,
  });

  factory RecipeDetail.fromJson(Map<String, dynamic> json) => RecipeDetail(
    id: '${json['id']}',
    name: '${json['name']}',
    grams: _double(json['grams']),
    kcalPer100g: _double(json['kcalPer100g']),
    proteinPer100g: _double(json['proteinPer100g']),
    fatPer100g: _double(json['fatPer100g']),
    carbsPer100g: _double(json['carbsPer100g']),
    kcal: _double(json['kcal']),
    tags: _strings(json['tags']),
    cookingMinutes: json['cookingMinutes'] == null
        ? null
        : _int(json['cookingMinutes']),
    instructions: json['instructions'] as String?,
    ingredients: ((json['ingredients'] as List?) ?? [])
        .whereType<Map>()
        .map(
          (item) => RecipeIngredient.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(),
    isFavorite: json['isFavorite'] == true,
    isOwn: json['isOwn'] == true,
    isPublic: json['isPublic'] == true,
    hasShareLink: json['hasShareLink'] == true,
  );

  final String id;
  final String name;
  final double grams;
  final double kcalPer100g;
  final double proteinPer100g;
  final double fatPer100g;
  final double carbsPer100g;
  final double kcal;
  final List<String> tags;
  final int? cookingMinutes;
  final String? instructions;
  final List<RecipeIngredient> ingredients;
  final bool isFavorite;
  final bool isOwn;
  final bool isPublic;
  final bool hasShareLink;
}

class RecipeSummary {
  RecipeSummary({
    required this.id,
    required this.name,
    required this.grams,
    required this.kcalPer100g,
    required this.kcal,
    required this.tags,
    required this.cookingMinutes,
    required this.photoDataUrl,
    required this.isFavorite,
    required this.isOwn,
    required this.isPublic,
    required this.authorName,
    required this.hasShareLink,
  });

  factory RecipeSummary.fromJson(Map<String, dynamic> json) => RecipeSummary(
    id: '${json['id']}',
    name: '${json['name']}',
    grams: _double(json['grams']),
    kcalPer100g: _double(json['kcalPer100g']),
    kcal: _double(json['kcal']),
    tags: _strings(json['tags']),
    cookingMinutes: json['cookingMinutes'] == null
        ? null
        : _int(json['cookingMinutes']),
    photoDataUrl: json['photoDataUrl'] as String?,
    isFavorite: json['isFavorite'] == true,
    isOwn: json['isOwn'] == true,
    isPublic: json['isPublic'] == true,
    authorName: json['authorName'] as String?,
    hasShareLink: json['hasShareLink'] == true,
  );

  final String id;
  final String name;
  final double grams;
  final double kcalPer100g;
  final double kcal;
  final List<String> tags;
  final int? cookingMinutes;
  final String? photoDataUrl;
  final bool isFavorite;
  final bool isOwn;
  final bool isPublic;
  final String? authorName;
  final bool hasShareLink;
}

class RecipeList {
  RecipeList({required this.items});

  factory RecipeList.fromJson(Map<String, dynamic> json) => RecipeList(
    items: ((json['items'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => RecipeSummary.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
  );

  final List<RecipeSummary> items;
}

class MenuAllergen {
  MenuAllergen({required this.code, required this.title});

  factory MenuAllergen.fromJson(Map<String, dynamic> json) =>
      MenuAllergen(code: '${json['code']}', title: '${json['title']}');

  final String code;
  final String title;
}

class MenuMealEntry {
  MenuMealEntry({
    required this.meal,
    required this.recipeId,
    required this.recipeName,
    required this.grams,
    required this.kcal,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
    required this.unit,
  });

  factory MenuMealEntry.fromJson(Map<String, dynamic> json) => MenuMealEntry(
    meal: '${json['meal']}',
    recipeId: '${json['recipeId']}',
    recipeName: '${json['recipeName']}',
    grams: _double(json['grams']),
    kcal: _double(json['kcal']),
    proteinG: _double(json['proteinG']),
    fatG: _double(json['fatG']),
    carbsG: _double(json['carbsG']),
    unit: '${json['unit'] ?? 'Gram'}',
  );

  final String meal;

  /// Идентификатор источника: рецепт или продукт. По нему блюдо фиксируется
  /// в дневнике и попадает в снимок меню.
  final String recipeId;
  final String recipeName;
  final double grams;
  final double kcal;
  final double proteinG;
  final double fatG;
  final double carbsG;
  final String unit;
}

class MenuDay {
  MenuDay({
    required this.dayNumber,
    required this.meals,
    required this.kcal,
    required this.proteinG,
    required this.fatG,
    required this.carbsG,
  });

  factory MenuDay.fromJson(Map<String, dynamic> json) => MenuDay(
    dayNumber: _int(json['dayNumber']),
    meals: ((json['meals'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => MenuMealEntry.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    kcal: _double(json['kcal']),
    proteinG: _double(json['proteinG']),
    fatG: _double(json['fatG']),
    carbsG: _double(json['carbsG']),
  );

  final int dayNumber;
  final List<MenuMealEntry> meals;
  final double kcal;
  final double proteinG;
  final double fatG;
  final double carbsG;
}

class MenuShoppingItem {
  MenuShoppingItem({
    required this.foodId,
    required this.name,
    required this.grams,
    required this.unit,
  });

  factory MenuShoppingItem.fromJson(Map<String, dynamic> json) =>
      MenuShoppingItem(
        foodId: '${json['foodId']}',
        name: '${json['name']}',
        grams: _double(json['grams']),
        unit: '${json['unit'] ?? 'Gram'}',
      );

  final String foodId;
  final String name;
  final double grams;
  final String unit;
}

class MenuResponse {
  MenuResponse({
    required this.fitsCorridor,
    required this.message,
    required this.days,
    required this.shoppingList,
    required this.averageKcal,
    required this.averageProteinG,
    required this.averageFatG,
    required this.averageCarbsG,
  });

  factory MenuResponse.fromJson(Map<String, dynamic> json) => MenuResponse(
    fitsCorridor: json['fitsCorridor'] == true,
    message: json['message'] as String?,
    days: ((json['days'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => MenuDay.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    shoppingList: ((json['shoppingList'] as List?) ?? [])
        .whereType<Map>()
        .map(
          (item) => MenuShoppingItem.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(),
    averageKcal: _double(json['averageKcal']),
    averageProteinG: _double(json['averageProteinG']),
    averageFatG: _double(json['averageFatG']),
    averageCarbsG: _double(json['averageCarbsG']),
  );

  final bool fitsCorridor;
  final String? message;
  final List<MenuDay> days;
  final List<MenuShoppingItem> shoppingList;
  final double averageKcal;
  final double averageProteinG;
  final double averageFatG;
  final double averageCarbsG;
}

String mealTitle(String kind) => switch (kind) {
  'Breakfast' => 'Завтрак',
  'MorningSnack' => 'Утренний перекус',
  'Lunch' => 'Обед',
  'AfternoonSnack' => 'Дневной перекус',
  'Dinner' => 'Ужин',
  'EveningSnack' => 'Вечерний перекус',
  _ => kind,
};

String weightBmiTitle(String? category) => switch (category) {
  'Low' => 'ниже нормы',
  'Normal' => 'норма',
  'High' => 'выше нормы',
  'VeryHigh' => 'высокий',
  _ => '',
};

/// Зафиксированный прием: все блюда приема совпали с дневником.
class MenuFixedMeal {
  MenuFixedMeal({
    required this.dayNumber,
    required this.meal,
    required this.fixed,
  });

  factory MenuFixedMeal.fromJson(Map<String, dynamic> json) => MenuFixedMeal(
    dayNumber: _int(json['dayNumber']),
    meal: '${json['meal']}',
    fixed: json['fixed'] == true,
  );

  final int dayNumber;
  final String meal;
  final bool fixed;
}

/// Прогресс по меню: сколько блюд уже попало в дневник.
class MenuProgress {
  MenuProgress({
    required this.percent,
    required this.matchedItems,
    required this.totalItems,
    required this.meals,
  });

  factory MenuProgress.fromJson(Map<String, dynamic> json) => MenuProgress(
    percent: _int(json['percent']),
    matchedItems: _int(json['matchedItems']),
    totalItems: _int(json['totalItems']),
    meals: ((json['meals'] as List?) ?? [])
        .map((item) => MenuFixedMeal.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList(),
  );

  final int percent;
  final int matchedItems;
  final int totalItems;
  final List<MenuFixedMeal> meals;

  bool isFixed(int dayNumber, String meal) => meals.any(
    (item) => item.dayNumber == dayNumber && item.meal == meal && item.fixed,
  );
}

/// Сохраненное меню: снимок дней плюс прогресс по дневнику.
class SavedMenu {
  SavedMenu({
    required this.id,
    required this.title,
    required this.startDate,
    required this.daysCount,
    required this.days,
    required this.isOwn,
    required this.authorName,
    required this.hasShareLink,
    required this.progress,
  });

  factory SavedMenu.fromJson(Map<String, dynamic> json) => SavedMenu(
    id: '${json['id']}',
    title: '${json['title']}',
    startDate: '${json['startDate']}',
    daysCount: _int(json['daysCount']),
    days: ((json['days'] as List?) ?? [])
        .map((item) => MenuDay.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList(),
    isOwn: json['isOwn'] == true,
    authorName: json['authorName'] as String?,
    hasShareLink: json['hasShareLink'] == true,
    progress: MenuProgress.fromJson(
      Map<String, dynamic>.from(json['progress'] as Map? ?? const {}),
    ),
  );

  final String id;
  final String title;
  final String startDate;
  final int daysCount;
  final List<MenuDay> days;
  final bool isOwn;
  final String? authorName;
  final bool hasShareLink;
  final MenuProgress progress;

  /// Дата дня меню: день 1 - день сохранения.
  String dateForDay(int dayNumber) {
    final start = parseIsoDate(startDate);
    return isoDate(start.add(Duration(days: dayNumber - 1)));
  }
}

/// Строка истории меню.
class SavedMenuSummary {
  SavedMenuSummary({
    required this.id,
    required this.title,
    required this.startDate,
    required this.daysCount,
    required this.averageKcal,
    required this.hasShareLink,
  });

  factory SavedMenuSummary.fromJson(Map<String, dynamic> json) =>
      SavedMenuSummary(
        id: '${json['id']}',
        title: '${json['title']}',
        startDate: '${json['startDate']}',
        daysCount: _int(json['daysCount']),
        averageKcal: _double(json['averageKcal']),
        hasShareLink: json['hasShareLink'] == true,
      );

  final String id;
  final String title;
  final String startDate;
  final int daysCount;
  final double averageKcal;
  final bool hasShareLink;
}

/// Блюдо при фиксации приема: id источника и граммовка.
class MenuFixItem {
  MenuFixItem({required this.sourceId, required this.grams});

  final String sourceId;
  final double grams;

  Map<String, dynamic> toJson() => {'sourceId': sourceId, 'grams': grams};
}

/// Один день периода: столько съедено, столько потрачено, такая цель.
class StatsDay {
  StatsDay({
    required this.date,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.entries,
    required this.weightKg,
    required this.activityKcal,
    required this.targetKcal,
    required this.diffKcal,
  });

  factory StatsDay.fromJson(Map<String, dynamic> json) => StatsDay(
    date: '${json['date']}',
    kcal: _int(json['kcal']),
    protein: _double(json['protein']),
    fat: _double(json['fat']),
    carbs: _double(json['carbs']),
    entries: _int(json['entries']),
    weightKg: _doubleOrNull(json['weightKg']),
    activityKcal: _int(json['activityKcal']),
    targetKcal: json['targetKcal'] == null ? null : _int(json['targetKcal']),
    diffKcal: json['diffKcal'] == null ? null : _int(json['diffKcal']),
  );

  final String date;
  final int kcal;
  final double protein;
  final double fat;
  final double carbs;
  final int entries;
  final double? weightKg;
  final int activityKcal;
  final int? targetKcal;
  final int? diffKcal;
}

/// Средние по дням с записями: пустые дни в среднее не входят.
class StatsAverages {
  StatsAverages({
    required this.daysWithEntries,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.activityKcal,
    required this.targetKcal,
  });

  factory StatsAverages.fromJson(Map<String, dynamic> json) => StatsAverages(
    daysWithEntries: _int(json['daysWithEntries']),
    kcal: _double(json['kcal']),
    protein: _double(json['protein']),
    fat: _double(json['fat']),
    carbs: _double(json['carbs']),
    activityKcal: _int(json['activityKcal']),
    targetKcal: json['targetKcal'] == null ? null : _int(json['targetKcal']),
  );

  final int daysWithEntries;
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
  final int activityKcal;
  final int? targetKcal;
}

/// Отклонение среднего факта от средней цели за период.
class StatsDeviation {
  StatsDeviation({
    required this.targetKcal,
    required this.diffKcal,
    required this.diffPercent,
  });

  factory StatsDeviation.fromJson(Map<String, dynamic> json) => StatsDeviation(
    targetKcal: _int(json['targetKcal']),
    diffKcal: _int(json['diffKcal']),
    diffPercent: _double(json['diffPercent']),
  );

  final int targetKcal;
  final int diffKcal;
  final double diffPercent;
}

/// Статистика за период целиком.
class StatsPeriod {
  StatsPeriod({
    required this.from,
    required this.to,
    required this.days,
    required this.averages,
    required this.deviation,
    required this.targetHint,
    required this.targetNote,
  });

  factory StatsPeriod.fromJson(Map<String, dynamic> json) => StatsPeriod(
    from: '${json['from']}',
    to: '${json['to']}',
    days: ((json['days'] as List?) ?? [])
        .map((item) => StatsDay.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList(),
    averages: StatsAverages.fromJson(
      Map<String, dynamic>.from(json['averages'] as Map? ?? const {}),
    ),
    deviation: json['deviation'] == null
        ? null
        : StatsDeviation.fromJson(
            Map<String, dynamic>.from(json['deviation'] as Map),
          ),
    targetHint: json['targetHint'] as String?,
    targetNote: json['targetNote'] as String? ?? '',
  );

  final String from;
  final String to;
  final List<StatsDay> days;
  final StatsAverages averages;
  final StatsDeviation? deviation;
  final String? targetHint;
  final String targetNote;

  bool get isEmpty => days.isEmpty;
}

/// Результат «повторить день»: сколько позиций скопировали и подсказка.
class RepeatDayResult {
  RepeatDayResult({
    required this.date,
    required this.copiedCount,
    required this.hint,
  });

  factory RepeatDayResult.fromJson(Map<String, dynamic> json) =>
      RepeatDayResult(
        date: '${json['date']}',
        copiedCount: _int(json['copiedCount']),
        hint: json['hint'] as String?,
      );

  final String date;
  final int copiedCount;
  final String? hint;
}

/// Порция продукта: «яйцо» = 55 г (или мл для жидкостей).
class FoodPortion {
  FoodPortion({
    required this.id,
    required this.foodId,
    required this.name,
    required this.amount,
  });

  factory FoodPortion.fromJson(Map<String, dynamic> json) => FoodPortion(
    id: '${json['id']}',
    foodId: '${json['foodId']}',
    name: '${json['name']}',
    amount: _double(json['amount']),
  );

  final String id;
  final String foodId;
  final String name;
  final double amount;
}

/// Последний обхват вида и предыдущий: из пары видно изменение.
class BodyMeasurementLatest {
  BodyMeasurementLatest({
    required this.kind,
    required this.date,
    required this.cm,
    required this.previousDate,
    required this.previousCm,
    required this.deltaCm,
  });

  factory BodyMeasurementLatest.fromJson(Map<String, dynamic> json) =>
      BodyMeasurementLatest(
        kind: '${json['kind']}',
        date: '${json['date']}',
        cm: _double(json['cm']),
        previousDate: json['previousDate'] as String?,
        previousCm: _doubleOrNull(json['previousCm']),
        deltaCm: _doubleOrNull(json['deltaCm']),
      );

  final String kind;
  final String date;
  final double cm;
  final String? previousDate;
  final double? previousCm;
  final double? deltaCm;
}

/// Название обхвата по-русски: в API приходит английский enum.
String bodyKindTitle(String kind) => switch (kind) {
  'Chest' => 'Грудь',
  'Waist' => 'Талия',
  'Hips' => 'Бёдра',
  'Thigh' => 'Бедро',
  'Shoulder' => 'Плечи',
  'Calf' => 'Голень',
  _ => kind,
};

/// Метка рецепта из справочника: код, подпись и признак автоматической.
class RecipeTag {
  RecipeTag({required this.code, required this.title, required this.auto});

  factory RecipeTag.fromJson(Map<String, dynamic> json) => RecipeTag(
    code: '${json['code']}',
    title: '${json['title']}',
    auto: json['auto'] == true,
  );

  final String code;
  final String title;
  final bool auto;
}

/// Строка состава в черновике: продукт и граммы.
class RecipeDraftIngredient {
  RecipeDraftIngredient({
    required this.foodId,
    required this.name,
    required this.grams,
  });

  final String foodId;
  final String name;
  final double grams;
}

/// Черновик рецепта: им же создаем и полностью заменяем рецепт.
class RecipeDraft {
  RecipeDraft({
    required this.name,
    required this.instructions,
    required this.tags,
    required this.cookingMinutes,
    required this.ingredients,
    required this.isPublic,
  });

  final String name;
  final String instructions;
  final List<String> tags;
  final int? cookingMinutes;
  final List<RecipeDraftIngredient> ingredients;
  final bool isPublic;

  Map<String, dynamic> toJson() => {
    'name': name,
    'instructions': instructions,
    'tags': tags,
    'cookingMinutes': cookingMinutes,
    'isPublic': isPublic,
    'ingredients': ingredients
        .map((item) => {'foodId': item.foodId, 'grams': item.grams})
        .toList(),
  };
}
