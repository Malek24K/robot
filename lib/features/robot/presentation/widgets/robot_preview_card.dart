import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/robot/domain/catalogs/expression_catalog.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';

/// A display stage around the original avatar. The robot, expressions and
/// connection action are intentionally the same as in the supplied app.
class RobotPreviewCard extends StatelessWidget {
  const RobotPreviewCard({
    super.key,
    required this.personality,
    required this.connected,
    required this.selected,
    required this.onConnect,
  });
  final String personality;
  final bool connected;
  final RobotExpression selected;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Reveal(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              Color.lerp(p.surface, p.primary, p.isDark ? .24 : .09)!,
              p.surface,
            ],
          ),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: p.primaryBright.withValues(alpha: p.isDark ? .32 : .22),
          ),
          boxShadow: [
            BoxShadow(
              color: p.primary.withValues(alpha: p.isDark ? .14 : .08),
              blurRadius: 32,
              offset: const Offset(0, 12),
              spreadRadius: -7,
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _DisplayStagePainter(
                      accent: p.primaryBright,
                      dark: p.isDark,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 21, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PreviewHeader(connected: connected, onConnect: onConnect),
                  SizedBox(
                    height: 222,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          bottom: 13,
                          child: Container(
                            width: 180,
                            height: 25,
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                colors: [
                                  p.primaryBright.withValues(alpha: .22),
                                  p.primary.withValues(alpha: .03),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(100),
                              border: Border.all(
                                color: p.primaryBright.withValues(alpha: .18),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: p.primary.withValues(alpha: .16),
                                  blurRadius: 24,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.contain,
                          child: RobotAvatar(
                            height: 212,
                            personality: personality,
                            expression: selected.id,
                            sleeping: false,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface.withValues(alpha: p.isDark ? .65 : .82),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: p.primaryBright.withValues(alpha: .14),
                      ),
                    ),
                    child: Column(
                      children: [
                        AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          child: Text(
                            selected.label,
                            key: ValueKey(selected.id),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.primaryBright,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'اختر تعبيرًا أدناه لمعاينته، ثم أرسله لفيمو.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.muted,
                            height: 1.7,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewHeader extends StatelessWidget {
  const _PreviewHeader({required this.connected, required this.onConnect});
  final bool connected;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'فيمو',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.ink,
                fontSize: 27,
                fontWeight: FontWeight.w800,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 13,
                  color: p.primaryBright,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    'معاينة التعبير',
                    style: TextStyle(color: p.muted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        );
        final status = StatusPill(online: connected, onTap: onConnect);
        if (constraints.maxWidth < 250 ||
            MediaQuery.textScalerOf(context).scale(14) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              const SizedBox(height: 12),
              Align(alignment: AlignmentDirectional.centerStart, child: status),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: title),
            const SizedBox(width: 10),
            status,
          ],
        );
      },
    );
  }
}

/// Static, decorative light and perspective lines. No animation ticker or
/// network work is added to the existing robot preview.
class _DisplayStagePainter extends CustomPainter {
  const _DisplayStagePainter({required this.accent, required this.dark});
  final Color accent;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .5, size.height * .44);
    final radius = math.min(size.width * .49, size.height * .48);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: dark ? .12 : .08),
            accent.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    final outline = Paint()
      ..color = accent.withValues(alpha: dark ? .12 : .10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (final scale in [.73, .91]) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * scale),
        math.pi * 1.05,
        math.pi * 1.9,
        false,
        outline,
      );
    }
    final floorY = size.height * .7;
    final floorBottom = size.height * .8;
    outline.color = accent.withValues(alpha: .055);
    for (var i = 0; i <= 8; i++) {
      final x = size.width * i / 8;
      canvas.drawLine(
        Offset(size.width * .5 + (x - size.width * .5) * .4, floorY),
        Offset(x, floorBottom),
        outline,
      );
    }
    for (final t in [.0, .3, .65, 1.0]) {
      final y = floorY + (floorBottom - floorY) * t;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), outline);
    }
  }

  @override
  bool shouldRepaint(covariant _DisplayStagePainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.dark != dark;
}
