import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/nutrition_ring.dart';
import '../../widgets/weight_chart.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  bool _loading = true;
  String? _error;
  Plan? _plan;
  WeightList? _weights;
  WaterDay? _water;
  ActivityDay? _activity;
  DiaryDay? _diary;
  bool _waterBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final api = AppScope.of(context).api;
    final today = todayIso();

    try {
      final values = await Future.wait<dynamic>([
        api.planIfReady(),
        api.weights(),
        api.water(today),
        api.activity(today),
        api.diary(today),
      ]);

      if (!mounted) return;
      setState(() {
        _plan = values[0] as Plan?;
        _weights = values[1] as WeightList;
        _water = values[2] as WaterDay;
        _activity = values[3] as ActivityDay;
        _diary = values[4] as DiaryDay;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Не удалось загрузить данные: $error';
      });
    }
  }

  Future<void> _reloadWater() async {
    try {
      final water = await AppScope.of(context).api.water(todayIso());
      if (mounted) setState(() => _water = water);
    } on ApiException catch (error) {
      if (mounted) _toast(error.message);
    }
  }

  Future<void> _changeWater({required bool add}) async {
    if (_waterBusy) return;
    setState(() => _waterBusy = true);
    try {
      final api = AppScope.of(context).api;
      if (add) {
        await api.addWater(250, todayIso());
      } else {
        await api.removeLastWater(todayIso());
      }
      await _reloadWater();
    } on ApiException catch (error) {
      if (mounted) _toast(error.message);
    } finally {
      if (mounted) setState(() => _waterBusy = false);
    }
  }

  Future<void> _addActivity() async {
    var kind = 'Walking';
    final minutes = TextEditingController(text: '30');

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Записать активность'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Вид'),
                items: [
                  for (final entry in activityKindTitles.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => kind = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Минуты',
                  suffixText: 'мин',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, '$kind|${minutes.text}'),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );

    if (value == null || !mounted) return;
    final parts = value.split('|');
    final activityKind = parts[0];
    final count = int.tryParse(parts[1].trim());
    if (count == null || count < 1 || count > 1440) {
      _toast('Минуты должны быть от 1 до 1440');
      return;
    }

    try {
      final api = AppScope.of(context).api;
      await api.addActivity(activityKind, count, todayIso());
      final day = await api.activity(todayIso());
      if (mounted) setState(() => _activity = day);
    } on ApiException catch (error) {
      if (mounted) _toast(error.message);
    }
  }

  Future<void> _addWeight() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Зафиксировать вес'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Вес, кг',
            hintText: '62,5',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (value == null || !mounted) return;
    final kg = double.tryParse(value.trim().replaceAll(',', '.'));
    if (kg == null || kg < 20 || kg > 400) {
      _toast('Введи вес от 20 до 400 кг');
      return;
    }

    try {
      final app = AppScope.of(context);
      await app.api.addWeight(kg, todayIso());
      final weights = await app.api.weights();
      await app.refreshStatus();
      if (mounted) setState(() => _weights = weights);
    } on ApiException catch (error) {
      if (mounted) _toast(error.message);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final name = app.me?.displayName ?? '';
    final today = todayIso();
    final now = DateTime.now();

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 54,
                color: NormaColors.fat,
              ),
              const SizedBox(height: 14),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: mutedStyle(context, size: 14),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _load();
                },
                child: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }

    final eaten =
        _diary?.totals ?? DiaryTotals(kcal: 0, protein: 0, fat: 0, carbs: 0);
    final weights = _weights?.items ?? const <WeightEntry>[];
    final currentKg = weights.isEmpty ? null : weights.first.kg;
    final previousKg = weights.length > 1 ? weights[1].kg : null;
    final water = _water;
    final activity = _activity;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          Text(
            '${greetingFor(now)}, $name',
            style: titleStyle(context, size: 24),
          ),
          const SizedBox(height: 4),
          Text(prettyDate(today), style: mutedStyle(context, size: 13)),
          const SizedBox(height: 14),
          if (_plan == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: NormaColors.violetSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.person_outline_rounded,
                        color: NormaColors.violet,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Нужны профиль и вес',
                            style: titleStyle(context, size: 15),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Заполни их в профиле, чтобы посчитать норму КБЖУ.',
                            style: mutedStyle(context, size: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          _WeightHomeCard(
            weights: weights,
            currentKg: currentKg,
            previousKg: previousKg,
            today: now,
            onAdd: _addWeight,
          ),
          const SizedBox(height: 12),
          _NutritionHomeCard(eaten: eaten, plan: _plan),
          const SizedBox(height: 12),
          _WaterHomeCard(
            water: water,
            busy: _waterBusy,
            onAdd: () => _changeWater(add: true),
            onRemove: () => _changeWater(add: false),
          ),
          const SizedBox(height: 12),
          _ActivityHomeCard(activity: activity, onAdd: _addActivity),
        ],
      ),
    );
  }
}

class _WeightHomeCard extends StatelessWidget {
  const _WeightHomeCard({
    required this.weights,
    required this.currentKg,
    required this.previousKg,
    required this.today,
    required this.onAdd,
  });

  final List<WeightEntry> weights;
  final double? currentKg;
  final double? previousKg;
  final DateTime today;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final delta = currentKg != null && previousKg != null
        ? currentKg! - previousKg!
        : null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('График веса', style: titleStyle(context, size: 17)),
          const SizedBox(height: 6),
          if (weights.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Замеров пока нет - добавь первый, и здесь появится график.',
                style: mutedStyle(context, size: 13),
              ),
            )
          else
            WeightChart(weights: weights, today: today),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Текущий вес',
                      style: mutedStyle(
                        context,
                        size: 11,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          currentKg == null ? '—' : '${number1(currentKg!)} кг',
                          style: titleStyle(context, size: 24),
                        ),
                        if (delta != null) ...[
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '${delta < 0 ? '↓' : '↑'} ${number1(delta.abs())} кг',
                              style: TextStyle(
                                color: delta < 0
                                    ? NormaColors.leafDark
                                    : NormaColors.fat,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: onAdd,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('Зафиксировать вес'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NutritionHomeCard extends StatelessWidget {
  const _NutritionHomeCard({required this.eaten, required this.plan});

  final DiaryTotals eaten;
  final Plan? plan;

  @override
  Widget build(BuildContext context) {
    final proteinKcal = eaten.protein * 4;
    final fatKcal = eaten.fat * 9;
    final carbsKcal = eaten.carbs * 4;
    final total = proteinKcal + fatKcal + carbsKcal;
    int share(double value) => total > 0 ? (value / total * 100).round() : 0;

    Widget macro(String title, double grams, int percent, Color color) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${number0(grams)} г · $percent%',
                    style: mutedStyle(context, size: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'КБЖУ за день',
                  style: titleStyle(context, size: 17),
                ),
              ),
              if (plan != null)
                Text(
                  'цель ${number0(plan!.targetKcal)} ккал',
                  style: mutedStyle(context, size: 11),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              NutritionRing(
                kcal: eaten.kcal,
                protein: eaten.protein,
                fat: eaten.fat,
                carbs: eaten.carbs,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    macro(
                      'Белки',
                      eaten.protein,
                      share(proteinKcal),
                      NormaColors.protein,
                    ),
                    macro('Жиры', eaten.fat, share(fatKcal), NormaColors.fat),
                    macro(
                      'Углеводы',
                      eaten.carbs,
                      share(carbsKcal),
                      NormaColors.carbs,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WaterHomeCard extends StatelessWidget {
  const _WaterHomeCard({
    required this.water,
    required this.busy,
    required this.onAdd,
    required this.onRemove,
  });

  final WaterDay? water;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  String _liters(double? ml) =>
      ml == null ? '0' : (ml / 1000).toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final drunk = water?.drunkMl ?? 0;
    final norm = water?.normMl;
    final progress = norm == null || norm <= 0
        ? 0.0
        : (drunk / norm).clamp(0.0, 1.0);
    final remaining = water?.remainingMl;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8EFFD),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.water_drop_outlined,
                  color: NormaColors.water,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Вода', style: titleStyle(context, size: 17)),
              ),
              IconButton(
                onPressed: busy || drunk <= 0 ? null : onRemove,
                icon: const Icon(Icons.remove_circle_outline_rounded),
                color: NormaColors.water,
                tooltip: 'Убрать стакан',
              ),
              IconButton(
                onPressed: busy ? null : onAdd,
                icon: const Icon(Icons.add_circle_rounded),
                color: NormaColors.violet,
                tooltip: 'Добавить 250 мл',
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${_liters(drunk.toDouble())} / ${_liters(norm)} л',
            style: titleStyle(context, size: 24),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF2A2740)
                  : const Color(0xFFE8EFFD),
              color: NormaColors.water,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            remaining == null
                ? 'Норма воды появится после заполнения профиля'
                : remaining >= 0
                ? 'осталось ${_liters(remaining)} л'
                : 'норма перевыполнена',
            style: mutedStyle(context, size: 12),
          ),
        ],
      ),
    );
  }
}

class _ActivityHomeCard extends StatelessWidget {
  const _ActivityHomeCard({required this.activity, required this.onAdd});

  final ActivityDay? activity;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final items = activity?.items ?? const <ActivityRecord>[];
    final minutes = activity?.totalMinutes ?? 0;
    final maxMinutes = items.isEmpty
        ? 1
        : items.map((item) => item.minutes).reduce(math.max);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF3A2B26)
                      : const Color(0xFFFFF1EC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.directions_run_rounded,
                  color: NormaColors.fat,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Активность', style: titleStyle(context, size: 17)),
              ),
              IconButton(
                onPressed: onAdd,
                icon: const Icon(Icons.add_circle_rounded),
                color: NormaColors.violet,
                tooltip: 'Записать активность',
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$minutes мин', style: titleStyle(context, size: 24)),
                    const SizedBox(height: 2),
                    Text(
                      minutes > 0
                          ? 'примерно ${number0(activity?.totalKcal ?? 0)} ккал за сегодня'
                          : 'Пока нет записей за день',
                      style: mutedStyle(context, size: 12),
                    ),
                  ],
                ),
              ),
              if (items.isNotEmpty)
                SizedBox(
                  height: 46,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final item in items)
                        Container(
                          width: 9,
                          height: 12 + (item.minutes / maxMinutes) * 30,
                          margin: const EdgeInsets.only(left: 4),
                          decoration: BoxDecoration(
                            color: NormaColors.leaf,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
