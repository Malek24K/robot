import 'package:flutter/material.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/core/theme/app_theme.dart';

class RoutineTimeLabel extends StatelessWidget {
  const RoutineTimeLabel({super.key, required this.time, this.enabled = true});
  final RoutineTime time;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Semantics(
      label: time.displayLabel,
      child: ExcludeSemantics(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Wrap(
            spacing: 8,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                time.clockLabel,
                style: TextStyle(
                  color: enabled ? p.ink : p.muted,
                  fontFamily: AppTypography.latinFamily,
                  fontSize: 31,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  border: Border.all(
                    color: p.primaryBright.withValues(alpha: .14),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  time.periodLabel,
                  style: TextStyle(
                    color: p.primaryBright,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
