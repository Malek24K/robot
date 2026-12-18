import 'package:flutter/material.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/routines/presentation/widgets/routine_icon.dart';

class RoutineKindSelector extends StatelessWidget {
  const RoutineKindSelector({
    super.key,
    required this.action,
    required this.enabled,
    required this.onChanged,
  });
  final String action;
  final bool enabled;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionLabel('نوع التذكير'),
      Wrap(
        spacing: 9,
        runSpacing: 9,
        children: [
          for (final entry in routineNames.entries)
            ChoiceChip(
              avatar: Icon(routineIcon(entry.key), size: 18),
              label: Text(entry.value),
              selected: action == entry.key,
              showCheckmark: false,
              onSelected: enabled
                  ? (selected) {
                      if (selected) onChanged(entry.key);
                    }
                  : null,
            ),
        ],
      ),
    ],
  );
}
