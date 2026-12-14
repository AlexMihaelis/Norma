import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

class StatsTab extends StatelessWidget {
  const StatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: NormaColors.violetSoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: NormaColors.violet,
                  size: 34,
                ),
              ),
              const SizedBox(height: 16),
              Text('Статистика', style: titleStyle(context, size: 20)),
              const SizedBox(height: 8),
              Text(
                'Графики калорий, средние за период и история по дням появятся здесь следующим шагом.',
                textAlign: TextAlign.center,
                style: mutedStyle(context, size: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
