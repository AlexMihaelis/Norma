import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import 'menu_custom_screen.dart';
import 'menu_fix_sheet.dart';
import 'menu_history_sheet.dart';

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

  /// Сохранённый снимок: прогресс и фиксация работают только с ним.
  SavedMenu? _saved;
  bool _savedBusy = false;
  String? _notice;

  List<MenuDay>? get _visibleDays => _saved?.days ?? _menu?.days;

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
      _notice = null;
      _saved = null;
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
        _saved = null;
        _notice = null;
        _error = null;
      });
    }
  }

  /// Меню без снимка не имеет прогресса и фиксации: сохраняем перед первым
  /// действием, а не отдельной кнопкой «сначала сохрани».
  Future<SavedMenu> _ensureSaved() async {
    final existing = _saved;

    if (existing != null) {
      return existing;
    }

    final menu = _menu;

    if (menu == null) {
      throw const ApiException(0, 'Сначала собери меню.');
    }

    final saved = await AppScope.of(context).api.saveMenu(menu.days);

    if (mounted) {
      setState(() => _saved = saved);
    }

    return saved;
  }

  Future<void> _saveMenu() async {
    setState(() {
      _savedBusy = true;
      _error = null;
    });

    try {
      await _ensureSaved();
      if (!mounted) return;
      setState(() => _notice = 'Меню сохранено в историю.');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _savedBusy = false);
    }
  }

  Future<void> _shareMenu() async {
    setState(() {
      _savedBusy = true;
      _error = null;
    });

    try {
      final app = AppScope.of(context);
      final saved = await _ensureSaved();
      final token = await app.api.shareSavedMenu(saved.id);
      final webBase = app.apiClient.baseUrl.replaceAll(RegExp(r'/api/v1/?$'), '');
      final url = '$webBase/shared/menu/$token';

      await Clipboard.setData(ClipboardData(text: url));

      if (!mounted) return;
      setState(() {
        _saved = SavedMenu(
          id: saved.id,
          title: saved.title,
          startDate: saved.startDate,
          daysCount: saved.daysCount,
          days: saved.days,
          isOwn: saved.isOwn,
          authorName: saved.authorName,
          hasShareLink: true,
          progress: saved.progress,
        );
        _notice = 'Ссылка скопирована: $url';
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _savedBusy = false);
    }
  }

  Future<void> _openHistory() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => const MenuHistorySheet(),
    );

    if (id == null || !mounted) return;

    try {
      final saved = await AppScope.of(context).api.savedMenu(id);
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _menu = null;
        _notice = 'Открыто меню из истории: ${saved.title}.';
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  /// Фиксация всего рациона: одно нажатие записывает все приемы дня в дневник.
  Future<void> _fixDay(int dayNumber) async {
    setState(() {
      _savedBusy = true;
      _error = null;
    });

    final app = AppScope.of(context);

    try {
      final saved = await _ensureSaved();
      final updated = await app.api.fixMenuDay(saved.id, dayNumber);

      if (!mounted) return;
      setState(() {
        _saved = updated;
        _notice = 'Рацион дня $dayNumber записан в Питание - прогресс обновился.';
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _savedBusy = false);
    }
  }

  Future<void> _fixMeal(
    int dayNumber,
    String meal,
    List<MenuMealEntry> dishes,
  ) async {
    final date = _saved?.dateForDay(dayNumber) ?? todayIso();

    final items = await showModalBottomSheet<List<MenuFixItem>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => MenuFixSheet(
        title: '${mealTitle(meal)} · ${shortDate(date)}',
        date: prettyDate(date),
        dishes: dishes,
      ),
    );

    if (items == null || !mounted) return;

    // api берем до await: после него context может уже не быть в дереве.
    final app = AppScope.of(context);

    setState(() {
      _savedBusy = true;
      _error = null;
    });

    try {
      final saved = await _ensureSaved();
      final updated = await app.api.fixMenuMeal(
        saved.id,
        dayNumber,
        meal,
        items,
      );

      if (!mounted) return;
      setState(() {
        _saved = updated;
        _notice = 'Приём зафиксирован в дневнике - прогресс обновился.';
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _savedBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = _visibleDays;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        _controls(),
        if (_busy && _menu == null && _saved == null) ...[
          const SizedBox(height: 40),
          const Center(child: CircularProgressIndicator()),
        ],
        if (_saved != null) ...[
          const SizedBox(height: 12),
          _savedHeader(_saved!),
          const SizedBox(height: 12),
          _progressCard(_saved!),
        ],
        if (_menu != null) ...[
          const SizedBox(height: 12),
          _verdictCard(_menu!),
        ],
        if (days != null)
          for (final day in days) ...[
            const SizedBox(height: 12),
            _MenuDayCard(
              day: day,
              date: _saved?.dateForDay(day.dayNumber),
              progress: _saved?.progress,
              busy: _savedBusy,
              onFix: (meal, dishes) => _fixMeal(day.dayNumber, meal, dishes),
              onFixDay: () => _fixDay(day.dayNumber),
            ),
          ],
        if (days != null) ...[
          const SizedBox(height: 12),
          _actions(),
        ],
        if (_menu != null && _menu!.shoppingList.isNotEmpty) ...[
          const SizedBox(height: 12),
          _shoppingCard(_menu!),
        ],
      ],
    );
  }

  Widget _controls() {
    return AppCard(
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
                    _segment('День', _days == 1, () => _setDays(1)),
                    _segment('Неделя', _days == 7, () => _setDays(7)),
                  ],
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'История меню',
                onPressed: _savedBusy ? null : _openHistory,
                icon: const Icon(Icons.history_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Две кнопки в ряд: на узком экране они делят ширину, а не спорят с
          // сегментами за место в одной строке.
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _openCustomMenu,
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Своё меню'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: _busy ? null : _generate,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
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
                          _visibleDays == null ? 'Составить' : 'Пересобрать',
                        ),
                ),
              ),
            ],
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
          if (_notice != null) ...[
            const SizedBox(height: 12),
            _noticeBox(_notice!),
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
    );
  }

  Widget _noticeBox(String text) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: NormaColors.violet.withValues(alpha: dark ? 0.22 : 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: dark ? const Color(0xFFE4DEFF) : const Color(0xFF3B2FA0),
        ),
      ),
    );
  }

  Widget _savedHeader(SavedMenu saved) {
    return AppCard(
      child: Row(
        children: [
          Icon(
            Icons.bookmark_added_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(saved.title, style: titleStyle(context, size: 15)),
                const SizedBox(height: 2),
                Text(
                  '${saved.isOwn ? 'Своё меню' : 'Меню от ${saved.authorName ?? 'пользователя'}'} · '
                  '${shortDate(saved.startDate)} · ${saved.daysCount} '
                  '${saved.daysCount == 1 ? 'день' : 'дней'}',
                  style: mutedStyle(context, size: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressCard(SavedMenu saved) {
    final progress = saved.progress;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Прогресс по меню',
                  style: mutedStyle(context, size: 12.5),
                ),
              ),
              Text(
                '${progress.percent}%',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.percent / 100,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Совпадений с дневником: ${progress.matchedItems} из ${progress.totalItems}. '
            'Граммовки можно немного менять.',
            style: mutedStyle(context, size: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _verdictCard(MenuResponse menu) {
    return AppCard(
      child: Row(
        children: [
          Icon(
            menu.fitsCorridor ? Icons.check_circle_rounded : Icons.info_rounded,
            color: menu.fitsCorridor ? NormaColors.leafDark : NormaColors.carbs,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  menu.fitsCorridor ? 'В коридоре' : 'Ближайший вариант',
                  style: titleStyle(context, size: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  'В среднем ${number0(menu.averageKcal)} ккал · Б ${number0(menu.averageProteinG)} · Ж ${number0(menu.averageFatG)} · У ${number0(menu.averageCarbsG)}',
                  style: mutedStyle(context, size: 12),
                ),
                if (menu.message != null) ...[
                  const SizedBox(height: 4),
                  Text(menu.message!, style: mutedStyle(context, size: 12)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _savedBusy || _saved != null ? null : _saveMenu,
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: Text(_saved != null ? 'Сохранено' : 'Сохранить'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _savedBusy ? null : _shareMenu,
            icon: const Icon(Icons.share_outlined, size: 18),
            label: Text(_saved?.hasShareLink == true ? 'Скопировать' : 'Поделиться'),
          ),
        ),
      ],
    );
  }

  Widget _shoppingCard(MenuResponse menu) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Список покупок', style: titleStyle(context, size: 17)),
          const SizedBox(height: 10),
          for (final item in menu.shoppingList)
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
    );
  }

  void _setDays(int value) {
    if (_days == value) return;

    setState(() => _days = value);

    if (_visibleDays != null) {
      _generate();
    }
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
  const _MenuDayCard({
    required this.day,
    required this.date,
    required this.progress,
    required this.busy,
    required this.onFix,
    required this.onFixDay,
  });

  final MenuDay day;
  final String? date;
  final MenuProgress? progress;
  final bool busy;
  final void Function(String meal, List<MenuMealEntry> dishes) onFix;
  final VoidCallback onFixDay;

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
                  'День ${day.dayNumber}'
                  '${date == null ? '' : ' · ${shortDate(date!)}'}',
                  style: titleStyle(context, size: 17),
                ),
              ),
              // «Плюсик» у названия рациона: сразу записать весь день в Питание.
              IconButton(
                onPressed: busy ? null : onFixDay,
                tooltip: 'Зафиксировать весь рацион',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_circle_rounded, size: 24),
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
          const SizedBox(height: 10),
          for (final entry in groups.entries) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    mealTitle(entry.key),
                    style: mutedStyle(
                      context,
                      size: 11,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
                if (progress != null)
                  _fixButton(context, entry.key, entry.value),
              ],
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

  Widget _fixButton(
    BuildContext context,
    String meal,
    List<MenuMealEntry> dishes,
  ) {
    final fixed = progress!.isFixed(day.dayNumber, meal);

    if (fixed) {
      return const Padding(
        padding: EdgeInsets.only(right: 6),
        child: Icon(Icons.check_circle_rounded, size: 16),
      );
    }

    return IconButton(
      onPressed: busy ? null : () => onFix(meal, dishes),
      tooltip: 'Зафиксировать прием',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      icon: const Icon(Icons.add_rounded, size: 18),
    );
  }
}
