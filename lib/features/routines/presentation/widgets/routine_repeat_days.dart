import 'package:flutter/material.dart';
import 'package:vimo/core/domain/entities/robot_models.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';

class RoutineRepeatDays extends StatelessWidget {
  const RoutineRepeatDays({
    super.key,
    required this.days,
    required this.enabled,
    required this.showError,
    required this.onToggle,
    required this.onToggleAll,
  });
  final int days;
  final bool enabled, showError;
  final ValueChanged<int> onToggle;
  final VoidCallback onToggleAll;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionLabel(
        'أيام التكرار',
        action: TextButton(
          onPressed: enabled ? onToggleAll : null,
          child: Text(days == 127 ? 'إلغاء الكل' : 'كل الأيام'),
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var day = 0; day < dayNames.length; day++)
            FilterChip(
              label: Text(dayNames[day]),
              selected: (days & (1 << day)) != 0,
              onSelected: enabled ? (_) => onToggle(day) : null,
            ),
        ],
      ),
      AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? const Duration(milliseconds: 1)
            : const Duration(milliseconds: 180),
        alignment: Alignment.topCenter,
        child: showError
            ? Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'اختر يومًا واحدًا على الأقل',
                  style: TextStyle(color: context.vimo.error, fontSize: 12),
                ),
              )
            : const SizedBox.shrink(),
      ),
    ],
  );
}
