import 'package:flutter/material.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/core/theme/app_theme.dart';
import '../../domain/entities/parents_models.dart';

class ParentsOverviewCard extends StatelessWidget {
  const ParentsOverviewCard({
    super.key,
    required this.snapshot,
    required this.busy,
    required this.onActive,
    required this.onClock,
  });
  final ParentsSnapshot snapshot;
  final bool busy;
  final Future<bool?> Function(bool active) onActive;
  final Future<bool?> Function() onClock;

  static String clockLabel(int seconds) {
    final hours = (seconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((seconds ~/ 60) % 60).toString().padLeft(2, '0');
    final remaining = (seconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$remaining';
  }

  String get _reason => switch (snapshot.lockedReason) {
    'clock_required' =>
      'تحتاج ساعة فيمو إلى ضبط لتطبيق وقت النوم. يمكنك مزامنتها مع الهاتف.',
    'bedtime' => 'حان وقت النوم. تبقى الألعاب متوقفة خلال الفترة التي حددتها.',
    'daily_limit' =>
      'اكتمل الوقت اليومي المتاح. يحفظ فيمو تقدم الطفل لليوم التالي.',
    'break' => 'استراحة قصيرة جارية الآن، ثم يمكن متابعة اللعب.',
    'storage' =>
      'تعذّر حفظ البيانات على فيمو. تحتاج ذاكرته إلى فحص قبل متابعة اللعب.',
    'none' => '',
    _ => 'حدّث الحالة لمراجعة وضع فيمو.',
  };

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final progress = snapshot.progress;
    return ProSurface(
      accent: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconBadge(Icons.child_care_outlined, size: 54),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      snapshot.settings.profile.name,
                      key: const ValueKey('parents-child-name'),
                      style: TextStyle(
                        color: p.ink,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      snapshot.active
                          ? 'وضع الأطفال يعمل'
                          : 'فيمو في الوضع الأساسي',
                      key: const ValueKey('parents-active-status'),
                      style: TextStyle(
                        color: snapshot.active ? p.success : p.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'الوقت اليومي المتبقي',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 5),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  clockLabel(snapshot.remainingSeconds),
                  key: const ValueKey('parents-remaining'),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 32,
                    letterSpacing: 2,
                    color: p.primaryBright,
                  ),
                ),
              ),
            ),
          ),
          Text(
            'ساعة : دقيقة : ثانية · آخر قراءة من فيمو',
            style: TextStyle(color: p.muted, fontSize: 11, height: 1.7),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, bounds) {
              final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
              final columns = largeText
                  ? 1
                  : bounds.maxWidth >= 640
                  ? 4
                  : 2;
              final width = (bounds.maxWidth - (columns - 1) * 10) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final stat in [
                    (
                      Icons.stairs_outlined,
                      progress.level.toString(),
                      'المستوى',
                    ),
                    (
                      Icons.auto_awesome_outlined,
                      progress.xp.toString(),
                      'نقاط XP',
                    ),
                    (
                      Icons.workspace_premium_outlined,
                      progress.badgeCount.toString(),
                      'الشارات',
                    ),
                    (
                      Icons.rocket_launch_outlined,
                      progress.chapter.toString() + ' / 6',
                      'قطع السفينة',
                    ),
                  ])
                    SizedBox(
                      width: width,
                      child: _ProgressStat(
                        icon: stat.$1,
                        value: stat.$2,
                        label: stat.$3,
                      ),
                    ),
                ],
              );
            },
          ),
          if (_reason.isNotEmpty) ...[
            const SizedBox(height: 18),
            Notice(
              _reason,
              key: const ValueKey('parents-lock-reason'),
              warning: snapshot.lockedReason == 'storage',
              icon: snapshot.lockedReason == 'bedtime'
                  ? Icons.nightlight_outlined
                  : Icons.info_outline,
            ),
          ] else
            const SizedBox(height: 20),
          ProButton(
            key: ValueKey(snapshot.active ? 'parents-exit' : 'parents-enter'),
            label: snapshot.active
                ? 'العودة إلى الوضع الأساسي'
                : 'بدء وضع الأطفال',
            icon: snapshot.active
                ? Icons.logout_outlined
                : Icons.play_circle_outline,
            secondary: snapshot.active,
            busy: busy,
            onPressed: () => onActive(!snapshot.active),
          ),
          const SizedBox(height: 10),
          ProButton(
            key: const ValueKey('parents-sync-clock'),
            label: 'مزامنة ساعة فيمو',
            icon: Icons.schedule_outlined,
            secondary: true,
            onPressed: busy ? null : onClock,
          ),
        ],
      ),
    );
  }
}

class _ProgressStat extends StatelessWidget {
  const _ProgressStat({
    required this.icon,
    required this.value,
    required this.label,
  });
  final IconData icon;
  final String value, label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.vimo.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: context.vimo.line),
    ),
    child: Column(
      children: [
        Icon(icon, size: 22, color: context.vimo.primaryBright),
        const SizedBox(height: 8),
        Text(
          value,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.vimo.ink,
            fontSize: 23,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.vimo.muted,
            fontSize: 11,
            height: 1.7,
          ),
        ),
      ],
    ),
  );
}
