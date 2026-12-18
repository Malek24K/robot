import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_colors.dart';

/// Decorative progress only. Duration is always entered in the numeric fields.
class FocusRingPainter extends CustomPainter {
  const FocusRingPainter({
    required this.progress,
    required this.color,
    required this.track,
    required this.dark,
  });
  final double progress;
  final Color color, track;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 19;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final value = progress.clamp(0.0, 1.0);

    // A soft, bounded halo keeps the center calm and the digits legible.
    canvas.drawCircle(
      center,
      radius - 9,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: dark ? .10 : .045),
            color.withValues(alpha: .015),
          ],
        ).createShader(rect),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: dark ? .13 : .10);
    canvas.drawCircle(center, radius - 16, line);

    // Fine markers are deliberately subordinate to the continuous progress arc.
    final marker = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi / 30 - math.pi / 2;
      final a = Offset(math.cos(angle), math.sin(angle));
      final major = i % 5 == 0;
      marker
        ..strokeWidth = major ? 1.8 : 1.1
        ..color = i / 60 < value
            ? color.withValues(alpha: major ? .65 : .28)
            : track.withValues(alpha: major ? .8 : .55);
      canvas.drawLine(
        center + a * (radius + 11),
        center + a * (radius + (major ? 17 : 14)),
        marker,
      );
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = track.withValues(alpha: dark ? .65 : .7);
    canvas.drawCircle(center, radius, stroke);
    if (value <= 0) return;
    final sweep = math.pi * 2 * value;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: dark ? .24 : .12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    stroke.shader = SweepGradient(
      colors: [
        Color.lerp(color, const Color(0xFF6959C8), .5)!,
        color,
        Color.lerp(color, AppColors.white, .42)!,
      ],
      stops: const [0, .7, 1],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, stroke);
    final angle = -math.pi / 2 + sweep;
    final tip = center + Offset(math.cos(angle), math.sin(angle)) * radius;
    canvas.drawCircle(tip, 8, Paint()..color = color.withValues(alpha: .17));
    canvas.drawCircle(tip, 4.5, Paint()..color = color);
    canvas.drawCircle(tip, 2.1, Paint()..color = AppColors.white);
  }

  @override
  bool shouldRepaint(covariant FocusRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.track != track ||
      oldDelegate.dark != dark;
}
