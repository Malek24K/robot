import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/features/home/presentation/models/home_view_data.dart';

class AchievementPanel extends StatelessWidget {
  const AchievementPanel({super.key, required this.data});
  final AchievementData data;
  void _details(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('عن لوحة إنجازك'),
          Text(
            'الجلسات ودقائق التركيز هي الإجماليات التي أعادها فيمو. تُحتسب الجلسة بعد تأكيد اكتمالها على الروبوت.',
            style: TextStyle(height: 1.9, color: context.vimo.ink),
          ),
          const SizedBox(height: 14),
          Text(
            'عدد الروتينات المفعّلة مأخوذ من إعداداتك على الهاتف. عند وجود تعديل لم يصل إلى فيمو، ستظهر إشارة «بانتظار المزامنة».',
            style: TextStyle(height: 1.9, color: context.vimo.muted),
          ),
          const SizedBox(height: 20),
          ProButton(
            label: 'فهمت',
            onPressed: () async {
              Navigator.pop(context);
              return null;
            },
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final stats = [
      (
        data.completedSessions?.toString() ?? '—',
        'جلسات مكتملة',
        Icons.task_alt_outlined,
      ),
      (
        data.focusMinutes?.toString() ?? '—',
        'دقائق تركيز',
        Icons.timelapse_outlined,
      ),
      (
        '${data.enabledRoutines}',
        'روتينات مفعّلة',
        Icons.calendar_month_outlined,
      ),
    ];
    return Container(
      key: const Key('achievement-gradient-border'),
      padding: const EdgeInsets.all(1.2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            p.primaryBright.withValues(alpha: .82),
            p.line,
            p.primaryBright.withValues(alpha: .32),
            p.line,
          ],
          stops: const [0, .45, .8, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: p.primary.withValues(alpha: p.isDark ? .1 : .045),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color.lerp(p.surface, p.primarySoft, .22)!, p.surface],
          ),
          borderRadius: BorderRadius.circular(26.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconBadge(Icons.auto_graph_rounded, size: 40),
                const SizedBox(width: 11),
                const Expanded(
                  child: Text(
                    'لوحة إنجازك',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => _details(context),
                  tooltip: 'كيف تُحتسب الإنجازات؟',
                  icon: Icon(
                    Icons.info_outline_rounded,
                    size: 19,
                    color: p.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    constraints.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(12) > 18;
                Widget stat((String, String, IconData) item) =>
                    _AchievementMetric(
                      value: item.$1,
                      label: item.$2,
                      icon: item.$3,
                      horizontal: stacked,
                    );
                return stacked
                    ? Column(
                        children: [
                          for (var i = 0; i < stats.length; i++) ...[
                            stat(stats[i]),
                            if (i < stats.length - 1) const SizedBox(height: 9),
                          ],
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < stats.length; i++) ...[
                            Expanded(child: stat(stats[i])),
                            if (i < stats.length - 1) const SizedBox(width: 8),
                          ],
                        ],
                      );
              },
            ),
            if (data.routinesDirty || data.stale) ...[
              const SizedBox(height: 15),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.sync_outlined, color: p.warning, size: 16),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      data.routinesDirty
                          ? 'تعديلات الروتين بانتظار المزامنة مع فيمو.'
                          : 'تُعرض آخر بيانات مستلمة. أعد الاتصال لتحديثها.',
                      style: TextStyle(
                        color: p.muted,
                        fontSize: 11,
                        height: 1.7,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AchievementMetric extends StatelessWidget {
  const _AchievementMetric({
    required this.value,
    required this.label,
    required this.icon,
    required this.horizontal,
  });
  final String value, label;
  final IconData icon;
  final bool horizontal;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final number = Text(
      value,
      textDirection: TextDirection.ltr,
      style: TextStyle(
        color: p.ink,
        fontSize: 27,
        height: 1.3,
        fontWeight: FontWeight.w800,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.surfaceAlt.withValues(alpha: .8), p.surface],
        ),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: p.primaryBright.withValues(alpha: .16)),
      ),
      child: horizontal
          ? Row(
              children: [
                IconBadge(icon, size: 30),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(fit: BoxFit.scaleDown, child: number),
                ),
              ],
            )
          : Column(
              children: [
                IconBadge(icon, size: 32),
                const SizedBox(height: 10),
                FittedBox(fit: BoxFit.scaleDown, child: number),
                const SizedBox(height: 5),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 10.5, height: 1.6),
                ),
              ],
            ),
    );
  }
}
