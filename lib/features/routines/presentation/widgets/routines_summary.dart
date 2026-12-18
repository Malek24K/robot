import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';

class RoutinesSummary extends StatelessWidget {
  const RoutinesSummary({
    super.key,
    required this.enabledCount,
    required this.total,
    required this.busy,
    required this.sheetOpen,
    required this.onAdd,
  });
  final int enabledCount, total;
  final bool busy, sheetOpen;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final offset = DateTime.now().timeZoneOffset;
    final zone =
        'UTC${offset.isNegative ? '−' : '+'}${offset.inMinutes.abs() ~/ 60}:${(offset.inMinutes.abs() % 60).toString().padLeft(2, '0')}';
    return ProSurface(
      accent: true,
      radius: 28,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(Icons.calendar_month_outlined, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$enabledCount مواعيد مفعّلة',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'رتّب وقتك، ودع فيمو يذكّرك.',
                      style: TextStyle(color: p.muted, height: 1.6),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: (total / 6).clamp(0.0, 1.0).toDouble(),
              minHeight: 6,
              color: p.primaryBright,
              backgroundColor: p.primary.withValues(alpha: .10),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                '$total من 6 مواعيد',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  zone,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          AnimatedScale(
            scale: sheetOpen ? .975 : 1,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: ProButton(
              label: total >= 6 ? 'اكتملت المواعيد الستة' : 'إضافة روتين',
              icon: Icons.add_rounded,
              onPressed: busy || sheetOpen || total >= 6
                  ? null
                  : () async {
                      onAdd();
                      return null;
                    },
            ),
          ),
        ],
      ),
    );
  }
}
