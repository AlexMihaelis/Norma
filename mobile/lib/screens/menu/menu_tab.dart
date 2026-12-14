import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import 'menu_custom_screen.dart';

class MenuTab extends StatefulWidget {
  const MenuTab({super.key});

  @override
  State<MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<MenuTab> {
  final _random = Random();
  int _days = 1;
  List<MenuAllergen> _allergens = const [];
  final Set<String> _selected = {};
  MenuResponse? _menu;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAllergens());
  }

  Future<void> _loadAllergens() async {
    try {
      final items = await AppScope.of(context).api.menuAllergens();
      if (!mounted) return;
      setState(() => _allergens = items);
    } catch (_) {
      // Справочник аллергенов не критичен для генерации.
    }
  }

  Future<void> _generate() async {
    final api = AppScope.of(context).api;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final menu = await api.generateMenu(
        days: _days,
        allergens: _selected.toList(),
        seed: _random.nextInt(2000000000) + 1,
      );
      if (!mounted) return;
      setState(() {
        _menu = menu;
        _busy = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  Future<void> _openCustomMenu() async {
    final result = await Navigator.of(context).push<MenuResponse>(
      MaterialPageRoute<MenuResponse>(
        builder: (_) => MenuCustomScreen(days: _days),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _menu = result;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF2A2740)
                          : const Color(0xFFF2F1F9),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      children: [
                        _segment(
                          'День',
                          _days == 1,
                          () => setState(() => _days = 1),
                        ),
                        _segment(
                          'Неделя',
                          _days == 7,
                          () => setState(() => _days = 7),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _busy ? null : _generate,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _menu == null ? 'Составить меню' : 'Пересобрать',
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _openCustomMenu,
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Составить своё меню'),
                ),
              ),
              if (_allergens.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Исключить аллергены',
                  style: mutedStyle(context, size: 12, weight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final allergen in _allergens)
                      FilterChip(
                        label: Text(
                          allergen.title,
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: _selected.contains(allergen.code),
                        onSelected: (value) => setState(() {
                          if (value) {
                            _selected.add(allergen.code);
                          } else {
                            _selected.remove(allergen.code);
                          }
                        }),
                      ),
                  ],
                ),
              ],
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
        ),
        if (_busy && _menu == null) ...[
          const SizedBox(height: 40),
          const Center(child: CircularProgressIndicator()),
        ],
        if (_menu != null) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Row(
              children: [
                Icon(
                  _menu!.fitsCorridor
                      ? Icons.check_circle_rounded
                      : Icons.info_rounded,
                  color: _menu!.fitsCorridor
                      ? NormaColors.leafDark
                      : NormaColors.carbs,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _menu!.fitsCorridor
                            ? 'В коридоре'
                            : 'Ближайший вариант',
                        style: titleStyle(context, size: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'В среднем ${number0(_menu!.averageKcal)} ккал · Б ${number0(_menu!.averageProteinG)} · Ж ${number0(_menu!.averageFatG)} · У ${number0(_menu!.averageCarbsG)}',
                        style: mutedStyle(context, size: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_menu!.message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AppCard(
                child: Text(
                  _menu!.message!,
                  style: mutedStyle(context, size: 13),
                ),
              ),
            ),
          for (final day in _menu!.days) ...[
            const SizedBox(height: 12),
            _MenuDayCard(day: day),
          ],
          if (_menu!.shoppingList.isNotEmpty) ...[
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Список покупок', style: titleStyle(context, size: 17)),
                  const SizedBox(height: 10),
                  for (final item in _menu!.shoppingList)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Expanded(child: Text(item.name)),
                          Text(
                            '${number0(item.grams)} ${unitRu(item.unit)}',
                            style: mutedStyle(context),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _segment(String label, bool active, VoidCallback onTap) {
    final primary = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : mutedStyle(context).color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _MenuDayCard extends StatelessWidget {
  const _MenuDayCard({required this.day});

  final MenuDay day;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<MenuMealEntry>>{};
    for (final meal in day.meals) {
      groups.putIfAbsent(meal.meal, () => []).add(meal);
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'День ${day.dayNumber}',
                  style: titleStyle(context, size: 18),
                ),
              ),
              Text(
                '${number0(day.kcal)} ккал',
                style: titleStyle(context, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Б ${number0(day.proteinG)} · Ж ${number0(day.fatG)} · У ${number0(day.carbsG)}',
            style: mutedStyle(context, size: 11),
          ),
          const SizedBox(height: 12),
          for (final entry in groups.entries) ...[
            Text(
              mealTitle(entry.key),
              style: mutedStyle(context, size: 11, weight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            for (final dish in entry.value)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        dish.recipeName,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                    Text(
                      '${number0(dish.grams)} ${unitRu(dish.unit)} · ${number0(dish.kcal)} ккал',
                      style: mutedStyle(context, size: 11),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}
