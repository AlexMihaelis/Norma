import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

/// Окно добавления продукта или рецепта в конкретный прием дневника.
class AddEntrySheet extends StatefulWidget {
  const AddEntrySheet({super.key, required this.meal, required this.date});

  final String meal;
  final String date;

  @override
  State<AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends State<AddEntrySheet> {
  final _search = TextEditingController();
  final _quantity = TextEditingController(text: '100');
  Timer? _debounce;

  bool _foods = true;
  bool _loadingRecipes = true;
  bool _searchingFoods = false;
  bool _adding = false;
  String? _error;
  List<RecipeSummary> _recipes = const [];
  List<FoodSummary> _foodResults = const [];
  List<FoodSummary> _favorites = const [];
  List<FoodPortion> _portions = const [];
  FoodSummary? _selectedFood;
  RecipeSummary? _selectedRecipe;
  String? _notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadRecipes();
      _loadFavorites();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _loadRecipes() async {
    try {
      final list = await AppScope.of(context).api.recipes();
      if (!mounted) return;
      setState(() {
        _recipes = list.items;
        _loadingRecipes = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingRecipes = false;
        _error = error.message;
      });
    }
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    setState(() {});

    if (!_foods) return;

    if (value.trim().length < 2) {
      setState(() {
        _foodResults = const [];
        _searchingFoods = false;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _searchingFoods = true);
      try {
        final result = await AppScope.of(context).api.searchFoods(value.trim());
        if (!mounted) return;
        setState(() {
          _foodResults = result.items;
          _searchingFoods = false;
        });
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() {
          _searchingFoods = false;
          _error = error.message;
        });
      }
    });
  }

  Future<void> _loadFavorites() async {
    try {
      final items = await AppScope.of(context).api.favorites();
      if (!mounted) return;
      setState(() => _favorites = items);
    } catch (_) {
      // Без избранного окно работает: поиск и штрихкод на месте.
    }
  }

  Future<void> _loadPortions(FoodSummary food) async {
    setState(() => _portions = const []);

    try {
      final items = await AppScope.of(context).api.portions(food.id);
      if (!mounted) return;
      setState(() => _portions = items);
    } catch (_) {
      // Порции - подсказка, а не обязательное поле.
    }
  }

  void _selectFood(FoodSummary food) {
    setState(() {
      _selectedFood = food;
      _selectedRecipe = null;
      _quantity.text = food.baseUnit == 'Milliliter' ? '200' : '100';
      _error = null;
      _notice = null;
    });
    _loadPortions(food);
  }

  /// Штрихкод: сервер сам решает, взять продукт из кэша или из Open Food Facts.
  Future<void> _openBarcode() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Штрихкод'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 14,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Цифры с упаковки',
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Найти'),
          ),
        ],
      ),
    );

    if (code == null || code.length < 8 || !mounted) return;

    setState(() => _error = null);

    try {
      final food = await AppScope.of(context).api.lookupBarcode(code);
      if (!mounted) return;
      _selectFood(food);
      setState(() => _notice = 'Продукт найден по штрихкоду: ${food.name}');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _toggleFavorite(FoodSummary food) async {
    final api = AppScope.of(context).api;
    final exists = _favorites.any((item) => item.id == food.id);

    try {
      if (exists) {
        await api.deleteFavorite(food.id);
      } else {
        await api.addFavorite(food.id);
      }

      await _loadFavorites();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _addPortion() async {
    final food = _selectedFood;
    if (food == null) return;

    final name = TextEditingController();
    final amount = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Своя порция'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Название'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Вес',
                suffixText: food.baseUnit == 'Milliliter' ? 'мл' : 'г',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(
                amount.text.trim().replaceAll(',', '.'),
              );

              if (name.text.trim().length < 2 || value == null) {
                return;
              }

              Navigator.pop(dialogContext, true);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (result != true || !mounted) return;

    try {
      await AppScope.of(context).api.addPortion(
        food.id,
        name.text.trim(),
        double.parse(amount.text.trim().replaceAll(',', '.')),
      );
      await _loadPortions(food);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _deletePortion(FoodPortion portion) async {
    final food = _selectedFood;
    if (food == null) return;

    try {
      await AppScope.of(context).api.deletePortion(food.id, portion.id);
      await _loadPortions(food);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  void _selectRecipe(RecipeSummary recipe) {
    setState(() {
      _selectedRecipe = recipe;
      _selectedFood = null;
      _quantity.text = '100';
      _error = null;
    });
  }

  Future<void> _add() async {
    final food = _selectedFood;
    final recipe = _selectedRecipe;
    if (food == null && recipe == null) return;

    final quantity = double.tryParse(
      _quantity.text.trim().replaceAll(',', '.'),
    );
    if (quantity == null || quantity < 0.1 || quantity > 5000) {
      setState(() => _error = 'Количество должно быть от 0,1 до 5000');
      return;
    }

    setState(() {
      _adding = true;
      _error = null;
    });

    try {
      await AppScope.of(context).api.addDiaryEntry(
        meal: widget.meal,
        date: widget.date,
        quantity: quantity,
        foodId: food?.id,
        recipeId: recipe?.id,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _adding = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.84;
    final query = _search.text.trim().toLowerCase();
    final recipes = _recipes
        .where(
          (recipe) =>
              query.isEmpty || recipe.name.toLowerCase().contains(query),
        )
        .toList();
    final selectedName = _selectedFood?.name ?? _selectedRecipe?.name;
    final isLiquid = _selectedFood?.baseUnit == 'Milliliter';

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: height,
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
              padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Добавить в ${mealTitle(widget.meal)}',
                          style: titleStyle(context, size: 20),
                        ),
                        Text(
                          prettyDate(widget.date),
                          style: mutedStyle(context, size: 12),
                        ),
                      ],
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
                  ButtonSegment(
                    value: true,
                    label: Text('Продукты'),
                    icon: Icon(Icons.shopping_basket_outlined),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text('Рецепты'),
                    icon: Icon(Icons.menu_book_outlined),
                  ),
                ],
                selected: {_foods},
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                onSelectionChanged: (value) => setState(() {
                  _foods = value.first;
                  _selectedFood = null;
                  _selectedRecipe = null;
                }),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        hintText: _foods ? 'Найти продукт' : 'Найти рецепт',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _search.clear();
                                  _onSearchChanged('');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                  ),
                  if (_foods) ...[
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Найти по штрихкоду',
                      onPressed: _openBarcode,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                    ),
                  ],
                ],
              ),
            ),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                child: Text(_notice!, style: mutedStyle(context, size: 12)),
              ),
            Expanded(
              child: _foods
                  ? _foodList(context)
                  : _recipeList(context, recipes),
            ),
            if (selectedName != null)
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF242138)
                      : const Color(0xFFFBFAFF),
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF322E49)
                          : const Color(0xFFEDE9F9),
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            selectedName,
                            style: titleStyle(context, size: 15),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 110,
                          child: TextField(
                            controller: _quantity,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Кол-во',
                              suffixText: isLiquid ? 'мл' : 'г',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                    if (_portions.isNotEmpty || _selectedFood != null) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 30,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final portion in _portions)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InputChip(
                                  label: Text(
                                    '${portion.name} · ${number0(portion.amount)} ${isLiquid ? 'мл' : 'г'}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () => setState(
                                    () => _quantity.text = '${portion.amount.round()}',
                                  ),
                                  onDeleted: () => _deletePortion(portion),
                                  deleteIcon: const Icon(Icons.close, size: 14),
                                ),
                              ),
                            if (_selectedFood != null)
                              ActionChip(
                                avatar: const Icon(Icons.add, size: 14),
                                label: const Text(
                                  'своя порция',
                                  style: TextStyle(fontSize: 11),
                                ),
                                onPressed: _addPortion,
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: _adding ? null : _add,
                      child: _adding
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Добавить в прием'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _foodList(BuildContext context) {
    if (_search.text.trim().length < 2) {
      return _favoritesList(context);
    }

    if (_searchingFoods) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_foodResults.isEmpty) {
      return Center(
        child: Text('Ничего не найдено', style: mutedStyle(context)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
      itemCount: _foodResults.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final food = _foodResults[index];
        return _foodRow(context, food, selected: _selectedFood?.id == food.id);
      },
    );
  }

  /// Строка продукта: название, калорийность, звездочка избранного и выбор.
  Widget _foodRow(
    BuildContext context,
    FoodSummary food, {
    required bool selected,
  }) {
    final favorite = _favorites.any((item) => item.id == food.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? NormaColors.violetSoft
            : Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1F1C2B)
            : Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _selectFood(food),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        food.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${number0(food.kcalPer100g)} ккал / 100 ${unitRu(food.baseUnit)}',
                        style: mutedStyle(context, size: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: favorite ? 'Убрать из избранного' : 'В избранное',
                  onPressed: () => _toggleFavorite(food),
                  icon: Icon(
                    favorite
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: favorite
                        ? NormaColors.carbs
                        : mutedStyle(context).color,
                    size: 20,
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.add_circle_outline_rounded,
                  color: NormaColors.violet,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Избранное до начала поиска: самые частые продукты в один тап.
  Widget _favoritesList(BuildContext context) {
    if (_favorites.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Введи хотя бы 2 буквы названия продукта или найди по штрихкоду.',
            textAlign: TextAlign.center,
            style: mutedStyle(context),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
      children: [
        Text(
          'Избранное',
          style: mutedStyle(context, size: 12, weight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (final food in _favorites)
          _foodRow(context, food, selected: _selectedFood?.id == food.id),
      ],
    );
  }
  Widget _recipeList(BuildContext context, List<RecipeSummary> recipes) {
    if (_loadingRecipes) {
      return const Center(child: CircularProgressIndicator());
    }

    if (recipes.isEmpty) {
      return Center(
        child: Text('Рецепты не найдены', style: mutedStyle(context)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
      itemCount: recipes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final recipe = recipes[index];
        final selected = _selectedRecipe?.id == recipe.id;
        return Material(
          color: selected
              ? NormaColors.violetSoft
              : Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF1F1C2B)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _selectRecipe(recipe),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          recipe.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${number0(recipe.kcalPer100g)} ккал / 100 г · ${number0(recipe.grams)} г',
                          style: mutedStyle(context, size: 11),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.add_circle_outline_rounded,
                    color: NormaColors.violet,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
