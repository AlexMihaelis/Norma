import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import 'recipe_form_screen.dart';

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key, required this.recipeId});

  final String recipeId;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  RecipeDetail? _recipe;
  bool _loading = true;
  String? _error;
  bool _favoriteBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final recipe = await AppScope.of(context).api.recipe(widget.recipeId);
      if (!mounted) return;
      setState(() {
        _recipe = recipe;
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

  Future<void> _toggleFavorite() async {
    final recipe = _recipe;
    if (recipe == null || _favoriteBusy) return;
    setState(() => _favoriteBusy = true);

    try {
      await AppScope.of(context).api
          .setRecipeFavorite(recipe.id, !recipe.isFavorite);
      if (!mounted) return;
      setState(() {
        _recipe = RecipeDetail(
          id: recipe.id,
          name: recipe.name,
          grams: recipe.grams,
          kcalPer100g: recipe.kcalPer100g,
          proteinPer100g: recipe.proteinPer100g,
          fatPer100g: recipe.fatPer100g,
          carbsPer100g: recipe.carbsPer100g,
          kcal: recipe.kcal,
          tags: recipe.tags,
          cookingMinutes: recipe.cookingMinutes,
          instructions: recipe.instructions,
          ingredients: recipe.ingredients,
          isFavorite: !recipe.isFavorite,
          isOwn: recipe.isOwn,
          isPublic: recipe.isPublic,
          hasShareLink: recipe.hasShareLink,
        );
        _favoriteBusy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _favoriteBusy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  /// Ссылка на рецепт: доступна только автору. Копируем адрес веб-страницы.
  Future<void> _share() async {
    final recipe = _recipe;
    if (recipe == null) return;

    try {
      final app = AppScope.of(context);
      final token = await app.api.shareRecipe(recipe.id);
      final webBase = app.apiClient.baseUrl.replaceAll(RegExp(r'/api/v1/?$'), '');
      final url = '$webBase/shared/recipe/$token';

      await Clipboard.setData(ClipboardData(text: url));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ссылка скопирована: $url')),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  /// Правка своих: форма полной замены, после сохранения карточка обновляется.
  Future<void> _edit() async {
    final recipe = _recipe;
    if (recipe == null) return;

    final updated = await Navigator.of(context).push<RecipeDetail>(
      MaterialPageRoute<RecipeDetail>(
        builder: (_) => RecipeFormScreen(recipe: recipe),
      ),
    );

    if (updated != null && mounted) {
      setState(() => _recipe = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipe = _recipe;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Рецепт'),
        actions: [
          if (recipe != null) ...[
            if (recipe.isOwn)
              IconButton(
                onPressed: _share,
                tooltip: 'Поделиться ссылкой',
                icon: const Icon(Icons.share_outlined),
              ),
            if (recipe.isOwn)
              IconButton(
                onPressed: _edit,
                tooltip: 'Изменить рецепт',
                icon: const Icon(Icons.edit_outlined),
              ),
            IconButton(
              onPressed: _favoriteBusy ? null : _toggleFavorite,
              tooltip: recipe.isFavorite
                  ? 'Убрать из избранного'
                  : 'В избранное',
              icon: Icon(
                recipe.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: recipe.isFavorite ? NormaColors.fat : null,
              ),
            ),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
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
          : _body(context, recipe!),
    );
  }

  Widget _body(BuildContext context, RecipeDetail recipe) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Container(
          height: 150,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFE9E4FF), Color(0xFFF6F1FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          alignment: Alignment.center,
          child: Text(
            recipe.name.isEmpty ? '?' : recipe.name[0].toUpperCase(),
            style: const TextStyle(
              color: NormaColors.violetDark,
              fontSize: 64,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(recipe.name, style: titleStyle(context, size: 26)),
        if (recipe.tags.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in recipe.tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF2B2741)
                        : const Color(0xFFEEF0FD),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _tagTitle(tag),
                    style: mutedStyle(
                      context,
                      size: 10,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        AppCard(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _macro(
                      context,
                      'Калории',
                      number0(recipe.kcal),
                      'ккал',
                      NormaColors.violet,
                    ),
                  ),
                  Expanded(
                    child: _macro(
                      context,
                      'Вес блюда',
                      number0(recipe.grams),
                      'г',
                      NormaColors.leafDark,
                    ),
                  ),
                  if (recipe.cookingMinutes != null)
                    Expanded(
                      child: _macro(
                        context,
                        'Время',
                        '${recipe.cookingMinutes}',
                        'мин',
                        NormaColors.carbs,
                      ),
                    ),
                ],
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1),
              ),
              Row(
                children: [
                  Expanded(
                    child: _macro(
                      context,
                      'Белки',
                      number1(recipe.proteinPer100g),
                      'на 100 г',
                      NormaColors.protein,
                    ),
                  ),
                  Expanded(
                    child: _macro(
                      context,
                      'Жиры',
                      number1(recipe.fatPer100g),
                      'на 100 г',
                      NormaColors.fat,
                    ),
                  ),
                  Expanded(
                    child: _macro(
                      context,
                      'Углеводы',
                      number1(recipe.carbsPer100g),
                      'на 100 г',
                      NormaColors.carbs,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Состав', style: titleStyle(context, size: 18)),
        const SizedBox(height: 8),
        AppCard(
          child: Column(
            children: [
              for (var i = 0; i < recipe.ingredients.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 16,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF2C2842)
                        : const Color(0xFFF3F0FB),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        recipe.ingredients[i].name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${number0(recipe.ingredients[i].grams)} г · ${number0(recipe.ingredients[i].kcal)} ккал',
                      style: mutedStyle(context, size: 11),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (recipe.instructions != null &&
            recipe.instructions!.trim().isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Как готовить', style: titleStyle(context, size: 18)),
          const SizedBox(height: 8),
          AppCard(
            child: Text(
              recipe.instructions!,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _macro(
    BuildContext context,
    String title,
    String value,
    String unit,
    Color color,
  ) {
    return Column(
      children: [
        Text(
          value,
          style: titleStyle(context, size: 19).copyWith(color: color),
        ),
        const SizedBox(height: 2),
        Text(title, style: mutedStyle(context, size: 11)),
        Text(unit, style: mutedStyle(context, size: 9)),
      ],
    );
  }

  String _tagTitle(String tag) => switch (tag) {
    'Breakfast' => 'Завтрак',
    'Lunch' => 'Обед',
    'Dinner' => 'Ужин',
    'Snack' => 'Перекус',
    'Baking' => 'Выпечка',
    'Quick' => 'Быстро',
    _ => tag,
  };
}
