import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

/// Обхваты тела: последние замеры по видам и добавление нового.
/// Один замер вида в день перезаписывает значение - так решает сервер.
class BodyMeasurementsScreen extends StatefulWidget {
  const BodyMeasurementsScreen({super.key});

  @override
  State<BodyMeasurementsScreen> createState() => _BodyMeasurementsScreenState();
}

class _BodyMeasurementsScreenState extends State<BodyMeasurementsScreen> {
  static const _kinds = ['Chest', 'Waist', 'Hips', 'Thigh', 'Shoulder', 'Calf'];

  bool _loading = true;
  String? _error;
  List<BodyMeasurementLatest> _items = const [];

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

    try {
      final items = await AppScope.of(context).api.bodyMeasurements();
      if (!mounted) return;
      setState(() {
        _items = items;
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

  Future<void> _add() async {
    var kind = _kinds.first;
    final cm = TextEditingController();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 14,
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 18,
        ),
        child: StatefulBuilder(
          builder: (context, setSheetState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Новый замер', style: titleStyle(context, size: 19)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Что измеряем'),
                items: [
                  for (final value in _kinds)
                    DropdownMenuItem(
                      value: value,
                      child: Text(bodyKindTitle(value)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setSheetState(() => kind = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cm,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Сантиметры',
                  hintText: '72,5',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Запишем на сегодня: ${prettyDate(todayIso())}',
                style: mutedStyle(context, size: 12),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('Отмена'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        final value = double.tryParse(
                          cm.text.trim().replaceAll(',', '.'),
                        );

                        if (value == null || value < 20 || value > 250) {
                          return;
                        }

                        Navigator.pop(sheetContext, true);
                      },
                      child: const Text('Сохранить'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (saved != true || !mounted) return;

    final value = double.parse(cm.text.trim().replaceAll(',', '.'));

    try {
      await AppScope.of(context).api.addBodyMeasurement(
        kind,
        value,
        todayIso(),
      );
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Обхваты')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Последние замеры',
                    style: titleStyle(context, size: 17),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Один замер вида в день: повторная запись заменяет значение.',
                    style: mutedStyle(context, size: 12),
                  ),
                  const SizedBox(height: 12),
                  if (_loading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_error != null)
                    Column(
                      children: [
                        Text(_error!, style: mutedStyle(context)),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _load,
                          child: const Text('Повторить'),
                        ),
                      ],
                    )
                  else if (_items.isEmpty)
                    Text(
                      'Пока нет замеров. Добавь первый - и здесь появятся изменения.',
                      style: mutedStyle(context, size: 13),
                    )
                  else
                    for (final item in _items) _row(item),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.straighten_rounded),
              label: const Text('Добавить замер'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BodyMeasurementLatest item) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final delta = item.deltaCm;
    final color = delta == null
        ? mutedStyle(context).color
        : (delta > 0
              ? (dark ? const Color(0xFFF0A18F) : NormaColors.fat)
              : (dark ? const Color(0xFF9BE0BB) : NormaColors.leafDark));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bodyKindTitle(item.kind),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${shortDate(item.date)}'
                  '${item.previousDate == null ? '' : ' · до этого ${shortDate(item.previousDate!)}'}',
                  style: mutedStyle(context, size: 11),
                ),
              ],
            ),
          ),
          Text(
            '${number1(item.cm)} см',
            style: titleStyle(context, size: 15),
          ),
          if (delta != null) ...[
            const SizedBox(width: 8),
            Text(
              '${delta > 0 ? '+' : ''}${number1(delta)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
