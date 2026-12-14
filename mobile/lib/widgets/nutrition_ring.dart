import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';
import '../core/theme.dart';

/// Кольцо КБЖУ: доли макросов в калориях, как в веб-версии.
class NutritionRing extends StatelessWidget {
  const NutritionRing({
    super.key,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    this.size = 168,
    this.strokeWidth = 16,
  });

  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final track = dark ? const Color(0xFF2A2740) : const Color(0xFFF2F1F9);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _NutritionRingPainter(
              protein: protein,
              fat: fat,
              carbs: carbs,
              track: track,
              strokeWidth: strokeWidth,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                number0(kcal),
                style: titleStyle(
                  context,
                  size: size * 0.2,
                ).copyWith(height: 1),
              ),
              const SizedBox(height: 2),
              Text('ккал', style: mutedStyle(context, size: size * 0.075)),
            ],
          ),
        ],
      ),
    );
  }
}

class _NutritionRingPainter extends CustomPainter {
  _NutritionRingPainter({
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.track,
    required this.strokeWidth,
  });

  final double protein;
  final double fat;
  final double carbs;
  final Color track;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect =
        Offset(strokeWidth / 2, strokeWidth / 2) &
        Size(size.width - strokeWidth, size.height - strokeWidth);

    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final proteinKcal = protein * 4;
    final fatKcal = fat * 9;
    final carbsKcal = carbs * 4;
    final total = proteinKcal + fatKcal + carbsKcal;
    if (total <= 0) return;

    final segments = [
      (proteinKcal, NormaColors.protein),
      (fatKcal, NormaColors.fat),
      (carbsKcal, NormaColors.carbs),
    ];

    var start = -math.pi / 2;

    for (final (value, color) in segments) {
      final sweep = math.pi * 2 * (value / total);
      if (sweep <= 0) continue;

      final gap = segments.length > 1 ? 0.025 : 0.0;

      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt,
      );

      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _NutritionRingPainter oldDelegate) =>
      oldDelegate.protein != protein ||
      oldDelegate.fat != fat ||
      oldDelegate.carbs != carbs ||
      oldDelegate.track != track;
}
