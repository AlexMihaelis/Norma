import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/theme.dart';

/// Фиксация приема: блюда и граммовки из меню можно поправить, потом всё уйдёт
/// в дневник на дату дня меню. Возвращает список позиций или `null` (отмена).
class MenuFixSheet extends StatefulWidget {
  const MenuFixSheet({
    super.key,
    required this.title,
    required this.date,
    required this.dishes,
  });

  final String title;
  final String date;
  final List<MenuMealEntry> dishes;

  @override
  State<MenuFixSheet> createState() => _MenuFixSheetState();
}

class _MenuFixSheetState extends State<MenuFixSheet> {
  late final List<TextEditingController> _grams;
  String? _error;

  @override
  void initState() {
    super.initState();
    _grams = [
      for (final dish in widget.dishes)
        TextEditingController(text: '${dish.grams.round()}'),
    ];
  }

  @override
  void dispose() {
    for (final controller in _grams) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final items = <MenuFixItem>[];

    for (var index = 0; index < widget.dishes.length; index++) {
      final raw = _grams[index].text.trim().replaceAll(',', '.');
      final grams = double.tryParse(raw);

      if (grams == null || grams < 1 || grams > 5000) {
        setState(() => _error = 'Граммовка должна быть от 1 до 5000.');
        return;
      }

      items.add(
        MenuFixItem(sourceId: widget.dishes[index].recipeId, grams: grams),
      );
    }

    Navigator.of(context).pop(items);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 10,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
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
          Text(widget.title, style: titleStyle(context, size: 19)),
          const SizedBox(height: 2),
          Text(
            'В дневник уйдёт то, что стоит здесь · ${widget.date}',
            style: mutedStyle(context, size: 12.5),
          ),
          const SizedBox(height: 14),
          for (var index = 0; index < widget.dishes.length; index++) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.dishes[index].recipeName,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _grams[index],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    textAlign: TextAlign.right,
                    decoration: InputDecoration(
                      isDense: true,
                      suffixText: unitRu(widget.dishes[index].unit),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (_error != null) ...[
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Отмена'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: _submit,
                  child: const Text('Зафиксировать'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

