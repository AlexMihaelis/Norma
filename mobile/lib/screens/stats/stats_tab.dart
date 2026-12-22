import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/calories_chart.dart';

/// Периоды статистики: столько дней назад от сегодняшнего.
enum _Period {
  week(7, 'Неделя'),
  month(30, 'Месяц'),
  year(366, 'Год');

  const _Period(this.days, this.title);

  final int days;
  final String title;
}

/// Вкладка «Статистика»: KPI за период, график калорий и история по дням.
/// Повторяет веб-версию, но компактнее - экран телефона.
class StatsTab extends StatefulWidget {
  const StatsTab({super.key});

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> {
  _Period _period = _Period.week;

  /// Смещение конца периода назад: 0 - сегодня, 1 - предыдущий период.
  int _shift = 0;

  bool _loading = true;
  String? _error;
  StatsPeriod? _stats;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final today = DateTime.now();
    final end = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: _period.days * _shift));
    final start = end.subtract(Duration(days: _period.days - 1));

    try {
      final stats = await AppScope.of(context).api.stats(
        isoDate(start),
        isoDate(end),
      );

      if (!mounted) return;

      setState(() {
        _stats = stats;
        _loading = false;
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
        _error = 'Не получилось загрузить статистику: $error';
      });
    }
  }

  void _setPeriod(_Period period) {
    if (_period == period) return;

    setState(() {
      _period = period;
      _shift = 0;
    });
    _load();
  }

  void _move(int shift) {
    final next = _shift + shift;

    if (next < 0) return;

    _shift = next;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _header(),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            _errorCard()
          else if (_stats != null)
            ..._content(_stats!),
        ],
      ),
    );
  }

  Widget _header() {
    final stats = _stats;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Статистика', style: titleStyle(context, size: 20)),
              ),
              IconButton(
                tooltip: 'Прошлый период',
                onPressed: () => _move(1),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: 'Следующий период',
                onPressed: _shift == 0 ? null : () => _move(-1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          if (stats != null)
            Text(
              '${shortDate(stats.from)} — ${shortDate(stats.to)}',
              style: mutedStyle(context, size: 12.5),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF2A2740)
                  : const Color(0xFFF2F1F9),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                for (final period in _Period.values)
                  Expanded(
                    child: _segment(period),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _segment(_Period period) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selected = _period == period;

    return Material(
      color: selected
          ? (dark ? const Color(0xFF1F1C2B) : Colors.white)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => _setPeriod(period),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(
            period.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected
                  ? (dark ? Colors.white : const Color(0xFF1B1B33))
                  : mutedStyle(context).color,
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(StatsPeriod stats) {
    if (stats.isEmpty) {
      return [
        AppCard(
          child: Column(
            children: [
              Icon(
                Icons.insights_rounded,
                size: 40,
                color: mutedStyle(context).color,
              ),
              const SizedBox(height: 12),
              Text(
                'За этот период записей нет.',
                style: titleStyle(context, size: 16),
              ),
              const SizedBox(height: 6),
              Text(
                'Запиши еду в дневнике - здесь появятся средние, график и дни.',
                textAlign: TextAlign.center,
                style: mutedStyle(context, size: 13),
              ),
            ],
          ),
        ),
      ];
    }

    final averages = stats.averages;
    final totals = stats.days.fold<_Totals>(
      _Totals.zero(),
      (sum, day) => sum.add(day),
    );

    return [
      _kpiGrid(averages, totals),
      const SizedBox(height: 12),
      if (stats.deviation != null) _deviationCard(stats.deviation!),
      if (stats.targetHint != null) ...[
        const SizedBox(height: 12),
        _hintCard(stats.targetHint!),
      ],
      const SizedBox(height: 12),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Калории по дням',
                    style: titleStyle(context, size: 16),
                  ),
                ),
                if (averages.targetKcal != null)
                  Text(
                    'цель ${number0(averages.targetKcal!)}',
                    style: mutedStyle(context, size: 12),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            CaloriesChart(period: stats, targetKcal: averages.targetKcal),
            const SizedBox(height: 6),
            Text(
              stats.targetNote,
              style: mutedStyle(context, size: 11),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _historyCard(stats),
    ];
  }

  Widget _kpiGrid(StatsAverages averages, _Totals totals) {
    final items = [
      _Kpi('Калории', 'ккал', totals.kcal, averages.kcal, NormaColors.violet),
      _Kpi('Белки', 'г', totals.protein, averages.protein, NormaColors.protein),
      _Kpi('Жиры', 'г', totals.fat, averages.fat, NormaColors.fat),
      _Kpi('Углеводы', 'г', totals.carbs, averages.carbs, NormaColors.carbs),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.32,
      children: [
        for (final item in items)
          AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: item.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(item.title, style: mutedStyle(context, size: 12.5)),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${number0(item.total)} ${item.unit}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle(context, size: 18),
                ),
                const SizedBox(height: 2),
                Text(
                  '≈ ${number0(item.average)} / день',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mutedStyle(context, size: 11),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _deviationCard(StatsDeviation deviation) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final near = deviation.diffPercent.abs() <= 10;
    final color = near
        ? (dark ? const Color(0xFF9BE0BB) : NormaColors.leafDark)
        : (dark ? const Color(0xFFF0A18F) : NormaColors.fat);
    final sign = deviation.diffKcal > 0 ? '+' : '';

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            near ? Icons.check_circle_outline : Icons.trending_up,
            color: color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Отклонение от цели', style: titleStyle(context, size: 14)),
                const SizedBox(height: 2),
                Text(
                  '$sign${deviation.diffKcal} ккал ($sign${number1(deviation.diffPercent)}%) '
                  'при цели ${number0(deviation.targetKcal)} ккал',
                  style: mutedStyle(context, size: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hintCard(String hint) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: NormaColors.violet.withValues(alpha: dark ? 0.2 : 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        hint,
        style: TextStyle(
          fontSize: 12.5,
          color: dark ? const Color(0xFFE4DEFF) : const Color(0xFF3B2FA0),
        ),
      ),
    );
  }

  Widget _historyCard(StatsPeriod stats) {
    final days = [...stats.days]..sort((a, b) => b.date.compareTo(a.date));

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('История по дням', style: titleStyle(context, size: 16)),
          const SizedBox(height: 4),
          Text(
            'дней с записями: ${stats.averages.daysWithEntries} · '
            'расход ${number0(stats.averages.activityKcal)} ккал',
            style: mutedStyle(context, size: 12),
          ),
          const SizedBox(height: 8),
          for (final day in days) _historyRow(day),
        ],
      ),
    );
  }

  Widget _historyRow(StatsDay day) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final over = day.diffKcal != null && day.diffKcal! > 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 74,
                child: Text(
                  '${weekdayShort(day.date)}, ${shortDate(day.date)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: dark ? const Color(0xFFF3F1FB) : const Color(0xFF1B1B33),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${number0(day.kcal)} ккал · Б ${number0(day.protein)} · '
                  'Ж ${number0(day.fat)} · У ${number0(day.carbs)}',
                  style: mutedStyle(context, size: 12),
                ),
              ),
              if (day.diffKcal != null)
                Text(
                  '${day.diffKcal! > 0 ? '+' : ''}${day.diffKcal}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: over
                        ? (dark ? const Color(0xFFF0A18F) : NormaColors.fat)
                        : (dark ? const Color(0xFF9BE0BB) : NormaColors.leafDark),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (day.weightKg != null) 'вес ${number1(day.weightKg!)} кг',
              if (day.activityKcal > 0) 'расход ${number0(day.activityKcal)} ккал',
              'позиций ${day.entries}',
            ].join(' · '),
            style: mutedStyle(context, size: 11),
          ),
        ],
      ),
    );
  }

  Widget _errorCard() {
    return AppCard(
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 36,
            color: mutedStyle(context).color,
          ),
          const SizedBox(height: 10),
          Text('Не получилось', style: titleStyle(context, size: 16)),
          const SizedBox(height: 6),
          Text(
            _error ?? '',
            textAlign: TextAlign.center,
            style: mutedStyle(context, size: 13),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _load, child: const Text('Повторить')),
        ],
      ),
    );
  }
}

/// Суммы за период: KPI показывает сумму и среднее в день.
class _Totals {
  const _Totals(this.kcal, this.protein, this.fat, this.carbs);

  factory _Totals.zero() => const _Totals(0, 0, 0, 0);

  final double kcal;
  final double protein;
  final double fat;
  final double carbs;

  _Totals add(StatsDay day) => _Totals(
    kcal + day.kcal,
    protein + day.protein,
    fat + day.fat,
    carbs + day.carbs,
  );
}

class _Kpi {
  const _Kpi(this.title, this.unit, this.total, this.average, this.color);

  final String title;
  final String unit;
  final double total;
  final double average;
  final Color color;
}
