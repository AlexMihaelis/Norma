import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/theme.dart';

/// Столбики калорий по дням периода с пунктиром цели. Пустые дни остаются
/// дырками: так видно, что в этот день просто не записывали еду.
class CaloriesChart extends StatelessWidget {
  const CaloriesChart({
    super.key,
    required this.period,
    required this.targetKcal,
  });

  final StatsPeriod period;
  final int? targetKcal;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 180,
      child: CustomPaint(
        painter: _CaloriesChartPainter(
          period: period,
          targetKcal: targetKcal,
          bar: dark ? const Color(0xFF9B8CF5) : NormaColors.violet,
          over: dark ? const Color(0xFFF0A18F) : NormaColors.fat,
          grid: dark ? const Color(0xFF2F2B45) : const Color(0xFFEFECF8),
          text: dark ? const Color(0xFFA6A1BF) : const Color(0xFF6B6B85),
          target: dark ? const Color(0xFF7CC39A) : NormaColors.leafDark,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _CaloriesChartPainter extends CustomPainter {
  _CaloriesChartPainter({
    required this.period,
    required this.targetKcal,
    required this.bar,
    required this.over,
    required this.grid,
    required this.text,
    required this.target,
  });

  final StatsPeriod period;
  final int? targetKcal;
  final Color bar;
  final Color over;
  final Color grid;
  final Color text;
  final Color target;

  @override
  void paint(Canvas canvas, Size size) {
    final first = DateTime.tryParse(period.from);
    final last = DateTime.tryParse(period.to);

    if (first == null || last == null || last.isBefore(first)) {
      return;
    }

    final totalDays = last.difference(first).inDays + 1;
    final values = List<int?>.filled(totalDays, null);

    for (final day in period.days) {
      final date = DateTime.tryParse(day.date);

      if (date == null) {
        continue;
      }

      final index = date.difference(first).inDays;

      if (index >= 0 && index < totalDays) {
        values[index] = day.kcal;
      }
    }

    final known = values.whereType<int>().toList();

    if (known.isEmpty) {
      return;
    }

    const left = 38.0;
    final right = size.width - 10;
    const top = 16.0;
    final bottom = size.height - 24;
    final plotWidth = right - left;
    final plotHeight = bottom - top;

    // Шкала: максимум из данных и цели, чтобы пунктир цели всегда был виден.
    final peak = math.max(
      known.reduce(math.max),
      targetKcal ?? 0,
    );
    final maxValue = math.max(peak.toDouble() * 1.1, 100);

    double yFor(double value) => bottom - (value / maxValue) * plotHeight;

    final labelStyle = TextStyle(
      color: text,
      fontSize: 10,
      fontWeight: FontWeight.w500,
    );

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;

    for (var i = 0; i < 4; i++) {
      final value = maxValue - maxValue * i / 3;
      final y = yFor(value);
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
      _text(
        canvas,
        '${value.round()}',
        Offset(0, y - 7),
        labelStyle,
        width: left - 8,
        align: TextAlign.right,
      );
    }

    final slot = plotWidth / totalDays;
    final barWidth = math.max(2.0, math.min(slot * 0.62, 22.0));

    for (var i = 0; i < totalDays; i++) {
      final kcal = values[i];

      if (kcal == null || kcal == 0) {
        continue;
      }

      final x = left + slot * i + slot / 2;
      final y = yFor(kcal.toDouble());
      final isOver = targetKcal != null && kcal > targetKcal!;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x - barWidth / 2, y, x + barWidth / 2, bottom),
          const Radius.circular(4),
        ),
        Paint()..color = isOver ? over : bar,
      );
    }

    // Пунктир цели: рисуем короткими штрихами вручную.
    if (targetKcal != null) {
      final y = yFor(targetKcal!.toDouble());
      final paint = Paint()
        ..color = target
        ..strokeWidth = 1.6;

      for (var x = left; x < right; x += 8) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 4, right), y),
          paint,
        );
      }
    }

    // Подписи по низу: для недели - дни недели, для месяца - числа, для года -
    // месяцы. Метка ставится не на каждый день, иначе текст сливается.
    final step = switch (totalDays) {
      <= 7 => 1,
      <= 31 => 7,
      _ => 30,
    };

    for (var i = 0; i < totalDays; i += step) {
      final date = first.add(Duration(days: i));
      final label = switch (totalDays) {
        <= 7 => _weekday(date),
        <= 31 => '${date.day}',
        _ => _month(date.month),
      };

      final x = left + slot * i + slot / 2;
      _text(
        canvas,
        label,
        Offset(x - 16, bottom + 8),
        labelStyle,
        width: 32,
        align: TextAlign.center,
      );
    }
  }

  static const _weekdays = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
  static const _months = [
    'янв', 'фев', 'мар', 'апр', 'май', 'июн',
    'июл', 'авг', 'сен', 'окт', 'ноя', 'дек',
  ];

  String _weekday(DateTime date) => _weekdays[date.weekday - 1];

  String _month(int month) => _months[month - 1];

  void _text(
    Canvas canvas,
    String value,
    Offset offset,
    TextStyle style, {
    required double width,
    required TextAlign align,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
    )..layout(minWidth: width, maxWidth: width);

    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _CaloriesChartPainter oldDelegate) =>
      oldDelegate.period != period ||
      oldDelegate.targetKcal != targetKcal ||
      oldDelegate.bar != bar;
}
