import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import 'recipe_form_screen.dart';
import 'recipe_detail_screen.dart';

class RecipesTab extends StatefulWidget {
  const RecipesTab({super.key});

  @override
  State<RecipesTab> createState() => _RecipesTabState();
}

class _RecipesTabState extends State<RecipesTab> {
  List<RecipeSummary> _recipes = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _scope = 'mine';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final list = await api.recipes(scope: _scope);
      if (!mounted) return;
      setState(() {
        _recipes = list.items;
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

  Future<void> _create() async {
    final created = await Navigator.of(context).push<RecipeDetail>(
      MaterialPageRoute<RecipeDetail>(builder: (_) => const RecipeFormScreen()),
    );

    if (created != null && mounted) {
      setState(() => _scope = 'mine');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = _recipes
        .where(
          (recipe) =>
              query.isEmpty || recipe.name.toLowerCase().contains(query),
        )
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'mine', label: Text('Мои')),
                        ButtonSegment(value: 'public', label: Text('Общие')),
                      ],
                      selected: {_scope},
                      showSelectedIcon: false,
                      expandedInsets: EdgeInsets.zero,
                      onSelectionChanged: (value) {
                        if (_scope == value.first) return;

                        setState(() => _scope = value.first);
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Новый рецепт',
                    onPressed: _create,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Поиск рецептов',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: visible.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(16, 40, 16, 24),
                          children: [
                            Text(
                              _scope == 'mine'
                                  ? 'Своих рецептов пока нет. Нажми «+», чтобы создать первый.'
                                  : 'Публичных рецептов пока нет.',
                              textAlign: TextAlign.center,
                              style: mutedStyle(context),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                          itemCount: visible.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) => _RecipeCard(
                            recipe: visible[index],
                            onChanged: _load,
                          ),
                        ),
                ),
        ),
      ],
    );
  }
}

class _RecipeCard extends StatelessWidget {
  const _RecipeCard({required this.recipe, required this.onChanged});

  final RecipeSummary recipe;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final tags = recipe.tags.map(_tagTitle).take(3).toList();

    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => RecipeDetailScreen(recipeId: recipe.id),
          ),
        );
        // После карточки рецепт мог измениться или удалиться - перечитываем.
        onChanged();
      },
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: NormaColors.violetSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: Text(
              recipe.name.isEmpty ? '?' : recipe.name[0].toUpperCase(),
              style: const TextStyle(
                color: NormaColors.violetDark,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recipe.name,
                  style: titleStyle(context, size: 15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${number0(recipe.kcalPer100g)} ккал / 100 г · ${number0(recipe.grams)} г'
                  '${recipe.cookingMinutes == null ? '' : ' · ${recipe.cookingMinutes} мин'}',
                  style: mutedStyle(context, size: 11),
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      for (final tag in tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF2B2741)
                                : const Color(0xFFEEF0FD),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tag,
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
              ],
            ),
          ),
          if (recipe.isFavorite)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(
                Icons.favorite_rounded,
                color: NormaColors.fat,
                size: 18,
              ),
            ),
        ],
      ),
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
