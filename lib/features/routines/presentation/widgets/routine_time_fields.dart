import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';

class RoutineTimeFields extends StatelessWidget {
  const RoutineTimeFields({
    super.key,
    required this.hour,
    required this.minute,
    required this.period,
    required this.enabled,
    required this.onHour,
    required this.onMinute,
    required this.onPeriod,
  });
  final TextEditingController hour, minute;
  final RoutinePeriod period;
  final bool enabled;
  final ValueChanged<String> onHour, onMinute;
  final ValueChanged<RoutinePeriod> onPeriod;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionLabel(
        'متى يذكّرك فيمو؟',
        subtitle: 'اكتب الساعة والدقيقة، ثم اختر صباحًا أو مساءً.',
      ),
      ProSurface(
        accent: true,
        padding: const EdgeInsets.all(16),
        radius: 22,
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, bounds) {
                final h = NumberField(
                  key: const ValueKey('routine-hour'),
                  controller: hour,
                  label: 'الساعة',
                  min: 1,
                  max: 12,
                  enabled: enabled,
                  onChanged: onHour,
                );
                final m = NumberField(
                  key: const ValueKey('routine-minute'),
                  controller: minute,
                  label: 'الدقيقة',
                  min: 0,
                  max: 59,
                  enabled: enabled,
                  onChanged: onMinute,
                );
                if (bounds.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                  return Column(children: [h, const SizedBox(height: 12), m]);
                }
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: h,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 14,
                        ),
                        child: Text(
                          ':',
                          style: TextStyle(
                            color: context.vimo.primaryBright,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: m,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ChoiceChip(
                  key: const ValueKey('routine-am'),
                  label: const Text('صباحًا (AM)'),
                  avatar: const Icon(Icons.wb_sunny_outlined, size: 18),
                  selected: period == RoutinePeriod.am,
                  onSelected: enabled
                      ? (_) => onPeriod(RoutinePeriod.am)
                      : null,
                ),
                ChoiceChip(
                  key: const ValueKey('routine-pm'),
                  label: const Text('مساءً (PM)'),
                  avatar: const Icon(Icons.nightlight_outlined, size: 18),
                  selected: period == RoutinePeriod.pm,
                  onSelected: enabled
                      ? (_) => onPeriod(RoutinePeriod.pm)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '12 AM = منتصف الليل • 12 PM = الظهر',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.vimo.muted,
                height: 1.7,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
