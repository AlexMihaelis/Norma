import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

/// Форма рецепта: создание и полная замена. Состав собирается из продуктов
/// каталога, КБЖУ считает сервер из состава - руками вводить не нужно.
class RecipeFormScreen extends StatefulWidget {
  const RecipeFormScreen({super.key, this.recipe});

  /// Если передан - форма в режиме правки.
  final RecipeDetail? recipe;

  @override
  State<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _RecipeFormScreenState extends State<RecipeFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _instructions;
  late final TextEditingController _minutes;

  final List<RecipeDraftIngredient> _ingredients = [];
  final Set<String> _tags = {};

  List<RecipeTag> _catalog = const [];
  bool _isPublic = false;
  bool _busy = false;
  String? _error;

  bool get _editing => widget.recipe != null;

  @override
  void initState() {
    super.initState();

    final recipe = widget.recipe;

    _name = TextEditingController(text: recipe?.name ?? '');
    _instructions = TextEditingController(text: recipe?.instructions ?? '');
    _minutes = TextEditingController(
      text: recipe?.cookingMinutes == null ? '' : '${recipe!.cookingMinutes}',
    );

    if (recipe != null) {
      _isPublic = recipe.isPublic;
      _tags.addAll(recipe.tags);

      for (final ingredient in recipe.ingredients) {
        _ingredients.add(
          RecipeDraftIngredient(
            foodId: ingredient.foodId,
            name: ingredient.name,
            grams: ingredient.grams,
          ),
        );
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTags());
  }

  @override
  void dispose() {
    _name.dispose();
    _instructions.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _loadTags() async {
    try {
      final tags = await AppScope.of(context).api.recipeTags();
      if (!mounted) return;
      setState(() => _catalog = tags.where((tag) => !tag.auto).toList());
    } catch (_) {
      // Без справочника меток форма работает: метки необязательны.
    }
  }

  Future<void> _addIngredient() async {
    final food = await showModalBottomSheet<FoodSummary>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _FoodPicker(),
    );

    if (food == null || !mounted) return;

    setState(() {
      _ingredients.add(
        RecipeDraftIngredient(
          foodId: food.id,
          name: food.name,
          grams: 100,
        ),
      );
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();

    if (name.length < 2) {
      setState(() => _error = 'Название должно быть не короче 2 символов.');
      return;
    }

    if (_ingredients.isEmpty) {
      setState(() => _error = 'Добавь хотя бы один продукт в состав.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final minutes = int.tryParse(_minutes.text.trim());

    final draft = RecipeDraft(
      name: name,
      instructions: _instructions.text.trim(),
      tags: _tags.toList(),
      cookingMinutes: minutes,
      ingredients: _ingredients,
      isPublic: _isPublic,
    );

    try {
      final api = AppScope.of(context).api;
      final recipe = _editing
          ? await api.updateRecipe(widget.recipe!.id, draft)
          : await api.createRecipe(draft);

      if (!mounted) return;
      Navigator.of(context).pop(recipe);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Изменить рецепт' : 'Новый рецепт'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Название', style: mutedStyle(context, size: 12)),
                const SizedBox(height: 6),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(hintText: 'Овсянка с ягодами'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Время, минут',
                            style: mutedStyle(context, size: 12),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _minutes,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(hintText: '15'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Публичный',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Виден в «Общих»',
                                  style: mutedStyle(context, size: 11),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _isPublic,
                            onChanged: (value) =>
                                setState(() => _isPublic = value),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Состав',
                        style: titleStyle(context, size: 16),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _addIngredient,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Продукт'),
                    ),
                  ],
                ),
                if (_ingredients.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Состав пуст. Добавь продукты - из них посчитаются КБЖУ.',
                      style: mutedStyle(context, size: 12.5),
                    ),
                  )
                else
                  for (var index = 0; index < _ingredients.length; index++)
                    _ingredientRow(index),
              ],
            ),
          ),
          if (_catalog.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Метки', style: titleStyle(context, size: 16)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in _catalog)
                        FilterChip(
                          label: Text(
                            tag.title,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _tags.contains(tag.code),
                          onSelected: (value) => setState(() {
                            if (value) {
                              _tags.add(tag.code);
                            } else {
                              _tags.remove(tag.code);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Как готовить', style: titleStyle(context, size: 16)),
                const SizedBox(height: 8),
                TextField(
                  controller: _instructions,
                  minLines: 4,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    hintText: 'Шаги по строкам',
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
      bottomSheet: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(_editing ? 'Сохранить изменения' : 'Создать рецепт'),
          ),
        ),
      ),
    );
  }

  Widget _ingredientRow(int index) {
    final ingredient = _ingredients[index];

    // Ключ по foodId + позиции: контроллер граммов живет внутри строки, поэтому
    // набор текста не сбрасывается при перерисовке формы.
    return _IngredientRow(
      key: ValueKey('${ingredient.foodId}-$index'),
      name: ingredient.name,
      grams: ingredient.grams,
      onChanged: (grams) => setState(() {
        _ingredients[index] = RecipeDraftIngredient(
          foodId: ingredient.foodId,
          name: ingredient.name,
          grams: grams,
        );
      }),
      onRemove: () => setState(() => _ingredients.removeAt(index)),
    );
  }
}

/// Строка состава: название продукта, граммы и удаление.
class _IngredientRow extends StatefulWidget {
  const _IngredientRow({
    super.key,
    required this.name,
    required this.grams,
    required this.onChanged,
    required this.onRemove,
  });

  final String name;
  final double grams;
  final ValueChanged<double> onChanged;
  final VoidCallback onRemove;

  @override
  State<_IngredientRow> createState() => _IngredientRowState();
}

class _IngredientRowState extends State<_IngredientRow> {
  late final TextEditingController _grams = TextEditingController(
    text: '${widget.grams.round()}',
  );

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5),
            ),
          ),
          SizedBox(
            width: 92,
            child: TextField(
              controller: _grams,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.right,
              decoration: const InputDecoration(isDense: true, suffixText: 'г'),
              onChanged: (value) {
                final grams = double.tryParse(value.trim().replaceAll(',', '.'));

                if (grams != null && grams > 0) {
                  widget.onChanged(grams);
                }
              },
            ),
          ),
          IconButton(
            onPressed: widget.onRemove,
            icon: const Icon(Icons.close_rounded, size: 18),
            tooltip: 'Убрать',
          ),
        ],
      ),
    );
  }
}

/// Поиск продукта для состава: возвращает выбранный продукт.
class _FoodPicker extends StatefulWidget {
  const _FoodPicker();

  @override
  State<_FoodPicker> createState() => _FoodPickerState();
}

class _FoodPickerState extends State<_FoodPicker> {
  final _search = TextEditingController();
  List<FoodSummary> _items = const [];
  bool _loading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _searchFoods(String value) async {
    if (value.trim().length < 2) {
      setState(() => _items = const []);
      return;
    }

    setState(() => _loading = true);

    try {
      final result = await AppScope.of(context).api.searchFoods(value.trim());
      if (!mounted) return;
      setState(() {
        _items = result.items;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            Text('Продукт в состав', style: titleStyle(context, size: 18)),
            const SizedBox(height: 10),
            TextField(
              controller: _search,
              autofocus: true,
              onChanged: _searchFoods,
              decoration: const InputDecoration(
                hintText: 'Название продукта',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final food = _items[index];

                        return ListTile(
                          title: Text(food.name, style: const TextStyle(fontSize: 14)),
                          subtitle: Text(
                            '${number0(food.kcalPer100g)} ккал / 100 г',
                            style: mutedStyle(context, size: 11),
                          ),
                          onTap: () => Navigator.pop(context, food),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
