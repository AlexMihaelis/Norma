import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

class _MenuPick {
  _MenuPick({required this.kind, required this.id, required this.name});

  final String kind;
  final String id;
  final String name;
}

class MenuCustomScreen extends StatefulWidget {
  const MenuCustomScreen({super.key, required this.days});

  final int days;

  @override
  State<MenuCustomScreen> createState() => _MenuCustomScreenState();
}

class _MenuCustomScreenState extends State<MenuCustomScreen> {
  static const _meals = [
    'Breakfast',
    'MorningSnack',
    'Lunch',
    'AfternoonSnack',
    'Dinner',
    'EveningSnack',
  ];

  final Map<int, Map<String, List<_MenuPick>>> _plan = {};
  int _activeDay = 1;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<RecipeSummary> _recipes = const [];
  List<FoodSummary> _foods = const [];

  @override
  void initState() {
    super.initState();
    for (var day = 1; day <= widget.days; day++) {
      _plan[day] = {for (final meal in _meals) meal: <_MenuPick>[]};
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final api = AppScope.of(context).api;
      final values = await Future.wait<dynamic>([
        api.recipes(),
        api.menuFoods(),
      ]);
      if (!mounted) return;
      setState(() {
        _recipes = (values[0] as RecipeList).items;
        _foods = values[1] as List<FoodSummary>;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _add(int day, String meal) async {
    final picked = await showModalBottomSheet<_MenuPick>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _MenuPickSheet(recipes: _recipes, foods: _foods, meal: meal),
    );

    if (picked == null || !mounted) return;
    final list = _plan[day]?[meal];
    if (list == null ||
        list.any((item) => item.kind == picked.kind && item.id == picked.id)) {
      return;
    }

    setState(() {
      list.add(picked);
      _error = null;
    });
  }

  void _remove(int day, String meal, _MenuPick pick) {
    setState(() => _plan[day]?[meal]?.remove(pick));
  }

  /// В дне есть хотя бы одно блюдо: заполнять все шесть приемов не обязательно,
  /// пустые просто не попадут в меню.
  bool _hasDishes(int day) =>
      _meals.any((meal) => (_plan[day]?[meal]?.isNotEmpty ?? false));

  void _copyFirstDay() {
    if (!_hasDishes(1)) return;
    setState(() {
      for (var day = 2; day <= widget.days; day++) {
        for (final meal in _meals) {
          _plan[day]![meal] = [...?_plan[1]?[meal]];
        }
      }
    });
  }

  Future<void> _save() async {
    if (!_plan.keys.every(_hasDishes)) {
      setState(() => _error = 'Добавь хотя бы одно блюдо в каждый день меню.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final plan = [
      for (var day = 1; day <= widget.days; day++)
        {
          'dayNumber': day,
          'meals': [
            for (final meal in _meals)
              for (final pick in _plan[day]![meal]!)
                {'meal': meal, 'kind': pick.kind, 'sourceId': pick.id},
          ],
        },
    ];

    try {
      final menu = await AppScope.of(context).api.customMenu(widget.days, plan);
      if (!mounted) return;
      Navigator.pop(context, menu);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = _plan[_activeDay]!;
    final filled = _plan.keys.where(_hasDishes).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Своё меню'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Сохраняю…' : 'Сохранить'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _recipes.isEmpty && _foods.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: mutedStyle(context),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                if (widget.days > 1)
                  SizedBox(
                    height: 54,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      children: [
                        for (
                          var dayNumber = 1;
                          dayNumber <= widget.days;
                          dayNumber++
                        )
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              selected: _activeDay == dayNumber,
                              onSelected: (_) =>
                                  setState(() => _activeDay = dayNumber),
                              label: Text(
                                'День $dayNumber · ${_meals.where((meal) => _plan[dayNumber]![meal]!.isNotEmpty).length}/6',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                    children: [
                      if (widget.days > 1)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _hasDishes(1)
                                    ? _copyFirstDay
                                    : null,
                                icon: const Icon(
                                  Icons.copy_all_rounded,
                                  size: 18,
                                ),
                                label: const Text('Все дни как день 1'),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 4),
                      for (final meal in _meals) ...[
                        _MealSlot(
                          title: mealTitle(meal),
                          picks: day[meal] ?? const [],
                          onAdd: () => _add(_activeDay, meal),
                          onRemove: (pick) => _remove(_activeDay, meal, pick),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (widget.days > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Дней с блюдами: $filled из ${widget.days}',
                            style: mutedStyle(context, size: 12),
                          ),
                        ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: ElevatedButton(
                      onPressed: _saving || !_plan.keys.every(_hasDishes)
                          ? null
                          : _save,
                      child: Text(_saving ? 'Считаю…' : 'Показать меню'),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MealSlot extends StatelessWidget {
  const _MealSlot({
    required this.title,
    required this.picks,
    required this.onAdd,
    required this.onRemove,
  });

  final String title;
  final List<_MenuPick> picks;
  final VoidCallback onAdd;
  final ValueChanged<_MenuPick> onRemove;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: titleStyle(context, size: 15)),
              ),
              IconButton(
                onPressed: onAdd,
                icon: const Icon(Icons.add_circle_rounded),
                color: NormaColors.violet,
                tooltip: 'Добавить блюдо',
              ),
            ],
          ),
          if (picks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Выбрать блюдо или продукт',
                style: mutedStyle(context, size: 12),
              ),
            )
          else
            for (final pick in picks)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      pick.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Text(
                    pick.kind == 'food' ? 'продукт' : 'рецепт',
                    style: mutedStyle(context, size: 10),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onRemove(pick),
                    icon: const Icon(Icons.close_rounded, size: 17),
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

class _MenuPickSheet extends StatefulWidget {
  const _MenuPickSheet({
    required this.recipes,
    required this.foods,
    required this.meal,
  });

  final List<RecipeSummary> recipes;
  final List<FoodSummary> foods;
  final String meal;

  @override
  State<_MenuPickSheet> createState() => _MenuPickSheetState();
}

class _MenuPickSheetState extends State<_MenuPickSheet> {
  final _query = TextEditingController();
  bool _recipesMode = true;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim().toLowerCase();
    final recipes = widget.recipes
        .where(
          (recipe) =>
              query.isEmpty || recipe.name.toLowerCase().contains(query),
        )
        .toList();
    final foods = widget.foods
        .where(
          (food) => query.isEmpty || food.name.toLowerCase().contains(query),
        )
        .toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFD9D2FF),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'В ${mealTitle(widget.meal)}',
                    style: titleStyle(context, size: 20),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Рецепты')),
                ButtonSegment(value: false, label: Text('Продукты')),
              ],
              selected: {_recipesMode},
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              onSelectionChanged: (value) =>
                  setState(() => _recipesMode = value.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
            child: TextField(
              controller: _query,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _recipesMode ? 'Найти рецепт' : 'Найти продукт',
                prefixIcon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              itemCount: _recipesMode ? recipes.length : foods.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                if (_recipesMode) {
                  final recipe = recipes[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      recipe.name,
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: Text(
                      '${number0(recipe.kcalPer100g)} ккал / 100 г',
                      style: mutedStyle(context, size: 11),
                    ),
                    trailing: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: NormaColors.violet,
                    ),
                    onTap: () => Navigator.pop(
                      context,
                      _MenuPick(
                        kind: 'recipe',
                        id: recipe.id,
                        name: recipe.name,
                      ),
                    ),
                  );
                }

                final food = foods[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(food.name, style: const TextStyle(fontSize: 14)),
                  subtitle: Text(
                    '${number0(food.kcalPer100g)} ккал / 100 ${unitRu(food.baseUnit)}',
                    style: mutedStyle(context, size: 11),
                  ),
                  trailing: const Icon(
                    Icons.add_circle_outline_rounded,
                    color: NormaColors.violet,
                  ),
                  onTap: () => Navigator.pop(
                    context,
                    _MenuPick(kind: 'food', id: food.id, name: food.name),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
