import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

class ProgressTab extends StatefulWidget {
  const ProgressTab({super.key});

  @override
  State<ProgressTab> createState() => _ProgressTabState();
}

class _ProgressTabState extends State<ProgressTab> {
  WeightTrend? _trend;
  WeightList? _weights;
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
      final values = await Future.wait<dynamic>([
        api.weightTrend(),
        api.weights(),
      ]);
      if (!mounted) return;
      setState(() {
        _trend = values[0] as WeightTrend;
        _weights = values[1] as WeightList;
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

  Future<void> _addWeight() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Записать вес'),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Введи вес от 20 до 400 кг')),
        );
      }
      return;
    }

    try {
      final app = AppScope.of(context);
      await app.api.addWeight(kg, todayIso());
      await app.refreshStatus();
      await _load();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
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
              OutlinedButton(onPressed: _load, child: const Text('Повторить')),
            ],
          ),
        ),
      );
    }

    final trend = _trend;
    final weights = _weights?.items ?? const <WeightEntry>[];
    final current =
        trend?.currentEmaKg ?? (weights.isEmpty ? null : weights.first.kg);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Текущий вес',
                  style: mutedStyle(context, size: 12, weight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  current == null ? '—' : '${number1(current)} кг',
                  style: titleStyle(context, size: 36),
                ),
                if (trend?.targetKg != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Цель: ${number1(trend!.targetKg!)} кг',
                    style: mutedStyle(context, size: 12),
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _addWeight,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Записать вес'),
                ),
              ],
            ),
          ),
          if (trend?.bmi != null) ...[
            const SizedBox(height: 12),
            AppCard(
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
                      Icons.monitor_heart_outlined,
                      color: NormaColors.violet,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ИМТ ${number1(trend!.bmi!)}',
                          style: titleStyle(context, size: 17),
                        ),
                        Text(
                          weightBmiTitle(trend.bmiCategory),
                          style: mutedStyle(context, size: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('История веса', style: titleStyle(context, size: 18)),
          const SizedBox(height: 8),
          if (weights.isEmpty)
            AppCard(
              child: Text('Замеров пока нет.', style: mutedStyle(context)),
            )
          else
            for (final entry in weights)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          prettyDate(entry.date),
                          style: mutedStyle(context, size: 13),
                        ),
                      ),
                      Text(
                        '${number1(entry.kg)} кг',
                        style: titleStyle(context, size: 16),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
