import 'package:flutter/material.dart';
import 'package:vimo/core/domain/value_objects/routine_time.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'parents_form_pair.dart';

/// Manual clock entry only. RoutineTime owns the noon/midnight conversion.
class ParentsTimeFields extends StatelessWidget {
  const ParentsTimeFields({
    super.key,
    required this.label,
    required this.keyPrefix,
    required this.hour,
    required this.minute,
    required this.period,
    required this.onPeriod,
    required this.enabled,
  });
  final String label, keyPrefix;
  final TextEditingController hour, minute;
  final RoutinePeriod period;
  final ValueChanged<RoutinePeriod> onPeriod;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ProSurface(
    radius: 20,
    accent: true,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: context.vimo.ink,
          ),
        ),
        const SizedBox(height: 16),
        ParentsFormPair(
          breakpoint: 300,
          first: NumberField(
            key: ValueKey('$keyPrefix-hour'),
            controller: hour,
            label: 'الساعة',
            min: 1,
            max: 12,
            enabled: enabled,
          ),
          second: NumberField(
            key: ValueKey('$keyPrefix-minute'),
            controller: minute,
            label: 'الدقيقة',
            min: 0,
            max: 59,
            enabled: enabled,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: [
            ChoiceChip(
              key: ValueKey('$keyPrefix-am'),
              label: const Text('صباحًا (AM)'),
              selected: period == RoutinePeriod.am,
              onSelected: enabled ? (_) => onPeriod(RoutinePeriod.am) : null,
            ),
            ChoiceChip(
              key: ValueKey('$keyPrefix-pm'),
              label: const Text('مساءً (PM)'),
              selected: period == RoutinePeriod.pm,
              onSelected: enabled ? (_) => onPeriod(RoutinePeriod.pm) : null,
            ),
          ],
        ),
      ],
    ),
  );
}
