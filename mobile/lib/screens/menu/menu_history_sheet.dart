import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

/// История меню: список сохранённых снимков. Возвращает id выбранного меню,
/// чтобы экран меню сам его загрузил.
class MenuHistorySheet extends StatefulWidget {
  const MenuHistorySheet({super.key});

  @override
  State<MenuHistorySheet> createState() => _MenuHistorySheetState();
}

class _MenuHistorySheetState extends State<MenuHistorySheet> {
  bool _loading = true;
  String? _error;
  List<SavedMenuSummary> _items = const [];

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
      final items = await AppScope.of(context).api.menuHistory();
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('История меню', style: titleStyle(context, size: 19)),
            const SizedBox(height: 4),
            Text(
              'Снимки дней, которые уже сохранены. Открой, чтобы посмотреть прогресс и фиксировать приёмы.',
              style: mutedStyle(context, size: 12.5),
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Column(
                children: [
                  Text(_error!, style: mutedStyle(context)),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _load,
                    child: const Text('Повторить'),
                  ),
                ],
              )
            else if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Пока пусто. Собери меню и нажми «Сохранить в историю» или «Поделиться».',
                  textAlign: TextAlign.center,
                  style: mutedStyle(context, size: 13),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = _items[index];

                    return AppCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => Navigator.of(context).pop(item.id),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: titleStyle(context, size: 15),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${shortDate(item.startDate)} · '
                                  '${item.daysCount} '
                                  '${item.daysCount == 1 ? 'день' : 'дней'} · '
                                  '${number0(item.averageKcal)} ккал',
                                  style: mutedStyle(context, size: 12),
                                ),
                              ],
                            ),
                          ),
                          if (item.hasShareLink)
                            Icon(
                              Icons.link_rounded,
                              size: 18,
                              color: mutedStyle(context).color,
                            ),
                          const SizedBox(width: 6),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
