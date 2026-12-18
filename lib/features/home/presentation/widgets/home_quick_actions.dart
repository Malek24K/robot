import 'package:flutter/material.dart';

import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';

class HomeQuickActions extends StatelessWidget {
  const HomeQuickActions({
    super.key,
    required this.onFocus,
    required this.onRoutines,
  });
  final VoidCallback onFocus, onRoutines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final actions = [
        _QuickAction(
          title: 'جلسة تركيز',
          subtitle: 'حدد وقتًا لهدف واحد.',
          icon: Icons.center_focus_strong_outlined,
          onTap: onFocus,
        ),
        _QuickAction(
          title: 'رتّب روتينك',
          subtitle: 'مواعيدك اليومية في مكان واحد.',
          icon: Icons.calendar_month_outlined,
          onTap: onRoutines,
          cool: true,
        ),
      ];
      final stacked =
          constraints.maxWidth < 295 ||
          MediaQuery.textScalerOf(context).scale(14) > 22;
      if (stacked) {
        return Column(
          children: [actions[0], const SizedBox(height: 12), actions[1]],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: actions[0]),
            const SizedBox(width: 12),
            Expanded(child: actions[1]),
          ],
        ),
      );
    },
  );
}

/// The two existing shortcuts, presented as a compact responsive tile pair.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.cool = false,
  });
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool cool;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final accent = cool
        ? (p.isDark ? AppColors.accentCool : p.success)
        : p.primaryBright;
    return PressableTile(
      onTap: onTap,
      radius: 24,
      border: BorderSide(color: accent.withValues(alpha: p.isDark ? .25 : .2)),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [accent.withValues(alpha: .09), p.surface],
          ),
        ),
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(icon, color: accent, size: 42),
                const Spacer(),
                Icon(Icons.arrow_outward_rounded, size: 17, color: accent),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: TextStyle(
                color: p.ink,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: TextStyle(color: p.muted, fontSize: 10.5, height: 1.8),
            ),
          ],
        ),
      ),
    );
  }
}
