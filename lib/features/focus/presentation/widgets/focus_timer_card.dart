import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/utils.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/focus/presentation/manager/focus_draft_cubit.dart';
import 'package:vimo/features/focus/presentation/widgets/focus_ring_painter.dart';

class FocusTimerCard extends StatelessWidget {
  const FocusTimerCard({
    super.key,
    required this.focus,
    required this.remainingSeconds,
    required this.draft,
  });
  final FocusState focus;
  final int remainingSeconds;
  final FocusDraftState draft;
  @override
  Widget build(BuildContext context) {
    final f = focus;
    final p = context.vimo;
    final useDeviceTime = f.active || f.status == 'completed';
    final validInput = draft.validDuration;
    final duration = useDeviceTime
        ? f.duration
        : (validInput ? draft.focusValue! : 0) * 60;
    final remaining = useDeviceTime ? remainingSeconds : duration;
    final displayTime = useDeviceTime || validInput
        ? clockText(remaining)
        : '—:—';
    final fraction = duration > 0
        ? (remaining / duration).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final inBreak = f.active && f.phase == 'break';
    final paused = f.status == 'paused';
    final completed = f.status == 'completed';
    final status = switch (f.status) {
      'running' => inBreak ? 'استراحة قصيرة، ثم نكمل' : 'خطوة أقرب لإنجازك',
      'paused' => 'وقفة قصيرة، تركيزك بانتظارك',
      'completed' => 'أُنجزت الجلسة، أحسنت',
      'waiting_clock' => 'بانتظار ضبط ساعة الروبوت',
      _ => 'امنح مهمتك وقتًا واضحًا',
    };
    final ringColor = paused
        ? p.warning
        : inBreak
        ? p.success
        : p.primaryBright;
    return ProSurface(
      accent: true,
      radius: 30,
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          Color.alphaBlend(
            p.primary.withValues(alpha: p.isDark ? .17 : .07),
            p.surface,
          ),
          p.surface,
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: ringColor.withValues(alpha: p.isDark ? .10 : .07),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: ringColor.withValues(alpha: .18)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    completed
                        ? Icons.task_alt_rounded
                        : paused
                        ? Icons.pause_circle_outline_rounded
                        : Icons.center_focus_strong_rounded,
                    color: ringColor,
                    size: 16,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      completed
                          ? 'جلسة مكتملة'
                          : paused
                          ? 'متوقفة مؤقتًا'
                          : inBreak
                          ? 'وقت الاستراحة'
                          : 'مساحتك للتركيز',
                      style: TextStyle(
                        color: ringColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 15),
          LayoutBuilder(
            builder: (context, bounds) {
              final side = math.min(264.0, bounds.maxWidth);
              return Semantics(
                label: inBreak
                    ? 'الوقت المتبقي للاستراحة'
                    : 'الوقت المتبقي للتركيز',
                value: displayTime,
                readOnly: true,
                child: ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: side,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: fraction, end: fraction),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) => RepaintBoundary(
                        child: CustomPaint(
                          painter: FocusRingPainter(
                            progress: value,
                            color: ringColor,
                            track: p.line,
                            dark: p.isDark,
                          ),
                          child: child,
                        ),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(side * .17),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: side * .66,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: ringColor.withValues(alpha: .09),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    inBreak
                                        ? Icons.free_breakfast_outlined
                                        : Icons.hourglass_bottom_rounded,
                                    color: ringColor,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      displayTime,
                                      style: TextStyle(
                                        fontFamily: AppTypography.latinFamily,
                                        color: p.ink,
                                        fontSize: 53,
                                        height: 1.15,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -2,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  inBreak ? 'دقائق استراحة' : 'دقائق تركيز',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: p.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 15),
          Text(
            status,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.ink,
              fontWeight: FontWeight.w700,
              fontSize: 15,
              height: 1.6,
            ),
          ),
          if (f.active && f.title.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              f.title,
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, height: 1.6),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            f.active ? 'المؤقّت يعمل على فيمو' : 'اضبط المدة، ثم ابدأ مع فيمو',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 11, height: 1.6),
          ),
        ],
      ),
    );
  }
}
