import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  bool _loading = true;
  Object? _error;
  Plan? _plan;
  WeightList? _weights;
  WaterDay? _water;
  ActivityDay? _activity;
  DiaryDay? _diary;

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

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final name = app.me?.displayName ?? '';
    final today = todayIso();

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
                '$_error',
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

    final consumed = _diary?.totals.kcal ?? 0;
    final target = _plan?.targetKcal ?? 0;
    final latestWeight = (_weights?.items.isNotEmpty ?? false)
        ? _weights!.items.first
        : null;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          Text(
            '${greetingFor(DateTime.now())}, $name',
            style: titleStyle(context, size: 25),
          ),
          const SizedBox(height: 4),
          Text(prettyDate(today), style: mutedStyle(context, size: 13)),
          const SizedBox(height: 16),
          if (_plan == null)
            AppCard(
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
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
                          style: titleStyle(context, size: 16),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Заполни их в профиле, чтобы посчитать норму КБЖУ.',
                          style: mutedStyle(context),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            _TargetCard(plan: _plan!, consumed: consumed),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 12) / 2;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: width,
                    child: _SmallStatCard(
                      icon: Icons.monitor_weight_outlined,
                      title: 'Текущий вес',
                      value: latestWeight == null
                          ? '—'
                          : '${number1(latestWeight.kg)} кг',
                      subtitle: latestWeight == null
                          ? 'Нет замеров'
                          : shortDate(latestWeight.date),
                      color: NormaColors.violet,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _SmallStatCard(
                      icon: Icons.water_drop_outlined,
                      title: 'Вода',
                      value: '${number0(_water?.drunkMl ?? 0)} мл',
                      subtitle: _water?.normMl == null
                          ? 'Нет нормы'
                          : 'из ${number0(_water!.normMl!)} мл',
                      color: NormaColors.water,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _SmallStatCard(
                      icon: Icons.local_fire_department_outlined,
                      title: 'Активность',
                      value: '${number0(_activity?.totalKcal ?? 0)} ккал',
                      subtitle: 'за сегодня',
                      color: NormaColors.fat,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _SmallStatCard(
                      icon: Icons.restaurant_outlined,
                      title: 'Съедено',
                      value: '${number0(consumed)} ккал',
                      subtitle: target > 0
                          ? 'из ${number0(target)} ккал'
                          : 'цель не задана',
                      color: NormaColors.leafDark,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TargetCard extends StatelessWidget {
  const _TargetCard({required this.plan, required this.consumed});

  final Plan plan;
  final double consumed;

  @override
  Widget build(BuildContext context) {
    final progress = plan.targetKcal <= 0
        ? 0.0
        : (consumed / plan.targetKcal).clamp(0.0, 1.0);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Цель на день',
            style: mutedStyle(context, size: 12, weight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                number0(plan.targetKcal),
                style: titleStyle(context, size: 38).copyWith(height: 1),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  'ккал',
                  style: mutedStyle(context, size: 14, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Б ${number0(plan.proteinG)} · Ж ${number0(plan.fatG)} · У ${number0(plan.carbsG)}',
            style: mutedStyle(context, size: 13),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF2A2740)
                  : const Color(0xFFF2F1F9),
              color: NormaColors.violet,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Съедено ${number0(consumed)} ккал',
                style: mutedStyle(context, size: 12),
              ),
              Text(
                '${number0(progress * 100)}%',
                style: mutedStyle(context, size: 12, weight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SmallStatCard extends StatelessWidget {
  const _SmallStatCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          Text(
            title,
            style: mutedStyle(context, size: 11, weight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: titleStyle(context, size: 17),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: mutedStyle(context, size: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (dark) const SizedBox.shrink(),
        ],
      ),
    );
  }
}
