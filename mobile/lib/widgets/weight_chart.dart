import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

/// График веса за текущую неделю (пн-вс), как на Главной в веб-версии.
class WeightChart extends StatelessWidget {
  const WeightChart({super.key, required this.weights, required this.today});

  final List<WeightEntry> weights;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final line = dark ? const Color(0xFF9B8CF5) : const Color(0xFF6C5CE7);
    final grid = dark ? const Color(0xFF2F2B45) : const Color(0xFFEFECF8);
    final text = dark ? const Color(0xFFA6A1BF) : const Color(0xFF6B6B85);

    return SizedBox(
      height: 190,
      child: CustomPaint(
        painter: _WeightChartPainter(
          weights: weights,
          today: today,
          line: line,
          grid: grid,
          text: text,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  _WeightChartPainter({
    required this.weights,
    required this.today,
    required this.line,
    required this.grid,
    required this.text,
  });

  final List<WeightEntry> weights;
  final DateTime today;
  final Color line;
  final Color grid;
  final Color text;

  @override
  void paint(Canvas canvas, Size size) {
    final sorted = [...weights]..sort((a, b) => a.date.compareTo(b.date));
    final measuredDates = sorted.map((entry) => entry.date).toSet();
    final todayIso = _iso(today);
    final monday = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(Duration(days: (today.weekday - 1)));

    final days = <DateTime>[];
    for (var i = 0; i < 7; i++) {
      days.add(monday.add(Duration(days: i)));
    }

    final values = <double?>[];
    for (final day in days) {
      final iso = _iso(day);
      if (iso.compareTo(todayIso) > 0) {
        values.add(null);
        continue;
      }

      final found = sorted.lastWhere(
        (entry) => entry.date.compareTo(iso) <= 0,
        orElse: () => WeightEntry(id: '', date: '', kg: 0),
      );
      values.add(found.id.isEmpty ? null : found.kg);
    }

    final known = values.whereType<double>().toList();
    if (known.isEmpty) return;

    const left = 38.0;
    final right = size.width - 14;
    const top = 14.0;
    final bottom = size.height - 26;
    final plotWidth = right - left;
    final plotHeight = bottom - top;

    var minValue = known.reduce(math.min) - 0.4;
    var maxValue = known.reduce(math.max) + 0.4;
    final span = (maxValue - minValue) == 0 ? 1.0 : maxValue - minValue;
    maxValue = maxValue;

    double yFor(double kg) => bottom - ((kg - minValue) / span) * plotHeight;
    double xFor(int index) => left + (plotWidth / 6) * index;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;

    final labelStyle = TextStyle(
      color: text,
      fontSize: 10,
      fontWeight: FontWeight.w500,
    );

    for (var i = 0; i < 4; i++) {
      final value = maxValue - span * i / 3;
      final y = yFor(value);
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
      _text(
        canvas,
        _kgLabel(value),
        Offset(0, y - 7),
        labelStyle,
        width: left - 8,
        align: TextAlign.right,
      );
    }

    const weekday = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    for (var i = 0; i < 7; i++) {
      final x = xFor(i);
      canvas.drawLine(Offset(x, top), Offset(x, bottom), gridPaint);
      _text(
        canvas,
        weekday[i],
        Offset(x - 14, bottom + 8),
        labelStyle,
        width: 28,
        align: TextAlign.center,
      );
    }

    final points = <Offset>[];
    final measured = <Offset>[];

    for (var i = 0; i < values.length; i++) {
      final kg = values[i];
      if (kg == null) continue;
      final point = Offset(xFor(i), yFor(kg));
      points.add(point);
      if (measuredDates.contains(_iso(days[i]))) {
        measured.add(point);
      }
    }

    if (points.isEmpty) return;

    final areaPath = Path()..moveTo(points.first.dx, bottom);
    for (final point in points) {
      areaPath.lineTo(point.dx, point.dy);
    }
    areaPath
      ..lineTo(points.last.dx, bottom)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [line.withValues(alpha: 0.22), line.withValues(alpha: 0.01)],
      ).createShader(Rect.fromLTWH(left, top, plotWidth, plotHeight));

    canvas.drawPath(areaPath, areaPaint);

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      linePath.lineTo(point.dx, point.dy);
    }

    canvas.drawPath(
      linePath,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (final point in measured) {
      canvas.drawCircle(point, 4.5, Paint()..color = Colors.white);
      canvas.drawCircle(
        point,
        4.5,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    final last = points.last;
    canvas.drawCircle(last, 6, Paint()..color = line);
    canvas.drawCircle(last, 2.5, Paint()..color = Colors.white);
  }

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

  String _kgLabel(double value) {
    final rounded = value.roundToDouble();
    return rounded == value
        ? rounded.toInt().toString()
        : value.toStringAsFixed(1);
  }

  String _iso(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  bool shouldRepaint(covariant _WeightChartPainter oldDelegate) =>
      oldDelegate.weights != weights ||
      oldDelegate.today != today ||
      oldDelegate.line != line;
}
