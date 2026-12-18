import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vimo/features/robot/domain/catalogs/expression_catalog.dart';
import 'package:vimo/core/theme/app_theme.dart';

class RobotExpressionPicker extends StatelessWidget {
  const RobotExpressionPicker({
    super.key,
    required this.expressions,
    required this.selectedId,
    required this.motion,
    required this.onSelected,
  });
  final List<RobotExpression> expressions;
  final String selectedId;
  final Animation<double> motion;
  final ValueChanged<String> onSelected;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = constraints.maxWidth >= 600
          ? 5
          : constraints.maxWidth < 320 || scale > 1.35
          ? 2
          : 3;
      const gap = 10.0;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < expressions.length; i++)
            SizedBox(
              width: width,
              child: _ExpressionTile(
                expression: expressions[i],
                selected: expressions[i].id == selectedId,
                motion: motion,
                seed: i / expressions.length,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelected(expressions[i].id);
                },
              ),
            ),
        ],
      );
    },
  );
}

class _ExpressionTile extends StatelessWidget {
  const _ExpressionTile({
    required this.expression,
    required this.selected,
    required this.motion,
    required this.seed,
    required this.onTap,
  });
  final RobotExpression expression;
  final bool selected;
  final Animation<double> motion;
  final double seed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Semantics(
      button: true,
      selected: selected,
      label: 'معاينة تعبير ${expression.label}',
      onTap: onTap,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: selected
                  ? [
                      Color.lerp(p.surface, p.primary, p.isDark ? .42 : .12)!,
                      p.primarySoft,
                    ]
                  : [p.surfaceAlt, p.surface],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected
                  ? p.primaryBright.withValues(alpha: .8)
                  : p.line.withValues(alpha: .8),
              width: selected ? 1.4 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: p.primary.withValues(alpha: p.isDark ? .2 : .1),
                      blurRadius: 20,
                      offset: const Offset(0, 7),
                      spreadRadius: -4,
                    ),
                  ]
                : const [],
          ),
          child: Material(
            color: AppColors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 15,
                ),
                child: Column(
                  children: [
                    RepaintBoundary(
                      child: Container(
                        width: 65,
                        height: 43,
                        decoration: BoxDecoration(
                          color: AppColors.expressionSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? p.primaryBright.withValues(alpha: .46)
                                : AppColors.expressionBorder,
                          ),
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: p.primary.withValues(alpha: .16),
                                    blurRadius: 16,
                                    spreadRadius: -4,
                                  ),
                                ]
                              : const [],
                        ),
                        child: CustomPaint(
                          painter: _FacePainter(
                            expression.id,
                            motion: motion,
                            seed: seed,
                            color: selected
                                ? AppColors.expressionSelected
                                : AppColors.expressionEyes,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Text(
                      expression.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selected ? p.primaryBright : p.ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      height: 3,
                      width: selected ? 22 : 10,
                      decoration: BoxDecoration(
                        color: selected
                            ? p.primaryBright
                            : p.line.withValues(alpha: .6),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small vector OLED faces; one shared ticker, no network or per-card timers.
class _FacePainter extends CustomPainter {
  _FacePainter(
    this.expression, {
    required this.motion,
    required this.seed,
    required this.color,
  }) : super(repaint: motion);
  final String expression;
  final Animation<double> motion;
  final double seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 65, size.height / 43);
    final phase = (motion.value + seed) % 1;
    final blink = phase > .88 && phase < .94;
    final id = switch (expression) {
      'smile' => 'happy',
      'heart' => 'love',
      'blink' => 'wink',
      _ => expression,
    };
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    void line(double x1, double y1, double x2, double y2, [double width = 3]) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = width;
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    }

    void arc(double x, double y, bool up) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      final path = Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x + 5, y + (up ? -7 : 7), x + 10, y);
      canvas.drawPath(path, paint);
    }

    void heart(double x, double y) {
      paint.style = PaintingStyle.fill;
      final path = Path()
        ..moveTo(x + 5, y + 11)
        ..cubicTo(x - 7, y + 3, x - 1, y - 5, x + 5, y)
        ..cubicTo(x + 11, y - 5, x + 17, y + 3, x + 5, y + 11)
        ..close();
      canvas.drawPath(path, paint);
    }

    for (var i = 0; i < 2; i++) {
      final x = i == 0 ? 16.0 : 40.0;
      if (id == 'love') {
        heart(x - 1, 14);
      } else if (id == 'dizzy') {
        line(x, 15, x + 9, 24);
        line(x + 9, 15, x, 24);
      } else if (id == 'happy' || id == 'laugh' || id == 'excited') {
        arc(x, 22 - math.sin(phase * math.pi * 2), true);
      } else if (id == 'sleep_face' || id == 'sleepy') {
        arc(x, 19, false);
      } else if (id == 'sad' || id == 'cry') {
        arc(x, 17, false);
        if (id == 'cry') {
          line(x + 5, 25, x + 5, 29 + phase * 4, 2);
        }
      } else if (blink ||
          id == 'wink' && i == 1 && phase > .32 && phase < .41) {
        line(x, 20, x + 9, 20);
      } else if (id == 'surprised') {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5;
        canvas.drawOval(Rect.fromLTWH(x, 14, 10, 13), paint);
      } else if (id == 'focus' || id == 'angry') {
        line(x, i == 0 ? 16 : 20, x + 10, i == 0 ? 20 : 16, 4);
      } else if (id == 'suspicious') {
        line(x, i == 0 ? 17 : 20, x + 10, i == 0 ? 14 : 23, 3.5);
      } else {
        paint.style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 2, 14, 7, 14),
            const Radius.circular(4),
          ),
          paint,
        );
      }
    }
    if (id == 'surprised' || id == 'laugh') {
      paint.style = PaintingStyle.fill;
      canvas.drawOval(Rect.fromLTWH(30, 28, 5, id == 'laugh' ? 5 : 4), paint);
    } else if (id != 'sleep_face' && id != 'cry' && id != 'sad') {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawArc(
        const Rect.fromLTWH(29, 26, 7, 5),
        0,
        math.pi,
        false,
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FacePainter old) =>
      old.expression != expression ||
      old.color != color ||
      old.seed != seed ||
      old.motion != motion;
}
