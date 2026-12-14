import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

class DiaryTab extends StatefulWidget {
  const DiaryTab({super.key});

  @override
  State<DiaryTab> createState() => _DiaryTabState();
}

class _DiaryTabState extends State<DiaryTab> {
  DateTime _date = DateTime.now();
  DiaryDay? _day;
  bool _loading = true;
  String? _error;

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
      final day = await api.diary(isoDate(_date));
      if (!mounted) return;
      setState(() {
        _day = day;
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

  void _move(int days) {
    final next = _date.add(Duration(days: days));
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    if (next.isAfter(todayDate)) return;
    setState(() => _date = next);
    _load();
  }

  Future<void> _delete(DiaryEntry entry) async {
    final api = AppScope.of(context).api;
    try {
      await api.deleteDiaryEntry(entry.id);
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final isToday = isoDate(_date) == isoDate(today);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Row(
            children: [
              IconButton(
                onPressed: () => _move(-1),
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: 'Предыдущий день',
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      prettyDate(isoDate(_date)),
                      textAlign: TextAlign.center,
                      style: titleStyle(context, size: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isToday ? 'Сегодня' : weekdayShort(isoDate(_date)),
                      style: mutedStyle(context, size: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: isToday ? null : () => _move(1),
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: 'Следующий день',
              ),
            ],
          ),
        ),
        if (_loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (_error != null)
          Expanded(
            child: Center(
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
            ),
          )
        else
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                children: [
                  AppCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Съедено за день',
                                style: mutedStyle(context, size: 12),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${number0(_day?.totals.kcal ?? 0)} ккал',
                                style: titleStyle(context, size: 28),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Б ${number0(_day?.totals.protein ?? 0)} · Ж ${number0(_day?.totals.fat ?? 0)} · У ${number0(_day?.totals.carbs ?? 0)}',
                                style: mutedStyle(context, size: 12),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.local_fire_department_rounded,
                          color: NormaColors.fat,
                          size: 36,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final meal in _day?.meals ?? const <DiaryMeal>[]) ...[
                    _MealCard(meal: meal, onDelete: _delete),
                    const SizedBox(height: 10),
                  ],
                  if ((_day?.meals.isEmpty ?? false))
                    AppCard(
                      child: Text(
                        'За этот день записей нет.',
                        style: mutedStyle(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({required this.meal, required this.onDelete});

  final DiaryMeal meal;
  final ValueChanged<DiaryEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final title = mealTitle(meal.kind);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: titleStyle(context, size: 16)),
              ),
              Text(
                '${number0(meal.totals.kcal)} ккал',
                style: mutedStyle(context, size: 12, weight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (meal.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Пока пусто', style: mutedStyle(context, size: 12)),
            )
          else
            for (final item in meal.items)
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: dark
                          ? const Color(0xFF2C2842)
                          : const Color(0xFFF3F0FB),
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.foodName,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${number1(item.quantity)} ${unitRu(item.unit)} · ${number0(item.kcal)} ккал',
                            style: mutedStyle(context, size: 11),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _confirmDelete(context, item),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: mutedStyle(context).color,
                      ),
                      tooltip: 'Удалить',
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, DiaryEntry item) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить запись?'),
        content: Text('«${item.foodName}» пропадет из дневника за этот день.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              onDelete(item);
            },
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
  }
}
