import 'package:flutter/material.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_icon.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_time_label.dart';

class RoutineCard extends StatelessWidget {
  const RoutineCard({
    required this.routine,
    required this.enabled,
    required this.onEdit,
    required this.onToggle,
  });
  final Routine routine;
  final bool enabled;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final r = routine;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: r.enabled
              ? [
                  Color.alphaBlend(
                    p.primary.withValues(alpha: p.isDark ? .08 : .025),
                    p.surface,
                  ),
                  p.surface,
                ]
              : [p.surfaceAlt, p.surfaceAlt],
        ),
        boxShadow: [
          BoxShadow(
            color: p.shadow.withValues(alpha: p.isDark ? .10 : .035),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: r.enabled ? p.primaryBright.withValues(alpha: .22) : p.line,
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IconBadge(
                routineIcon(r.action),
                color: r.enabled ? p.primaryBright : p.muted,
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.title,
                      style: TextStyle(
                        color: p.ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        height: 1.6,
                      ),
                    ),
                    Text(
                      routineNames[r.action] ?? r.action,
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Semantics(
                label: r.enabled ? 'إيقاف ${r.title}' : 'تفعيل ${r.title}',
                child: Switch.adaptive(
                  value: r.enabled,
                  onChanged: enabled ? onToggle : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, bounds) {
              final largeText =
                  MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                  bounds.maxWidth < 285;
              final time = RoutineTimeLabel(
                time: RoutineTime.fromMinuteOfDay(r.minute),
                enabled: r.enabled,
              );
              final days = Text(
                r.daysLabel,
                style: TextStyle(color: p.muted, fontSize: 12, height: 1.7),
              );
              final edit = IconButton.outlined(
                key: ValueKey('routine-edit-${r.id}'),
                tooltip: 'تعديل ${r.title}',
                onPressed: enabled ? onEdit : null,
                icon: const Icon(Icons.edit_rounded, size: 19),
              );
              if (largeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: time),
                        edit,
                      ],
                    ),
                    const SizedBox(height: 4),
                    days,
                  ],
                );
              }
              return Row(
                children: [
                  time,
                  const SizedBox(width: 16),
                  Expanded(child: days),
                  const SizedBox(width: 8),
                  edit,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
