import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vimo/features/robot/domain/catalogs/expression_catalog.dart';
import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/session/presentation/manager/app_bloc.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/robot/presentation/manager/robot_cubit.dart';
import 'package:vimo/features/robot/presentation/widgets/robot_preview_card.dart';
import 'package:vimo/features/robot/presentation/widgets/robot_expression_picker.dart';
import 'package:vimo/features/robot/presentation/widgets/robot_message_dialog.dart';
import 'package:vimo/features/shop/presentation/widgets/shop_entry_card.dart';

class RobotScreen extends StatefulWidget {
  const RobotScreen({
    super.key,
    required this.app,
    required this.onConnect,
    this.cubit,
  });
  final AppBloc app;
  final VoidCallback onConnect;
  final RobotCubit? cubit;
  @override
  State<RobotScreen> createState() => _RobotScreenState();
}

class _RobotScreenState extends State<RobotScreen>
    with SingleTickerProviderStateMixin {
  late final RobotCubit _cubit;
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );
  @override
  void initState() {
    super.initState();
    _cubit = widget.cubit ?? RobotCubit(widget.app.useCases.robot);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = .45;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    if (widget.cubit == null) unawaited(_cubit.close());
    super.dispose();
  }

  Future<bool?> _message() async {
    await showDialog<void>(
      context: context,
      builder: (_) => RobotMessageDialog(cubit: _cubit),
    );
    return null;
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<RobotCubit, RobotState>(
    bloc: _cubit,
    listenWhen: (before, after) =>
        before.feedbackRevision != after.feedbackRevision,
    listener: (context, state) {
      if (state.feedback.isNotEmpty)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(state.feedback),
            backgroundColor: state.feedbackError ? context.vimo.error : null,
          ),
        );
    },
    builder: (context, state) {
      final c = state.session;
      final p = context.vimo;
      final expressions = ExpressionCatalog.forCapabilities(
        c.snapshot?.faceAnimationCount ?? 0,
      );
      final selected = expressions.firstWhere(
        (e) => e.id == state.selected,
        orElse: () => expressions.first,
      );
      final locked = c.busy || state.working;
      final canSend = c.connected && !locked;
      return PageBody(
        key: const PageStorageKey('robot'),
        children: [
          const SectionHeading(
            'روبوتي',
            subtitle: 'شخصية قريبة منك، ولمسة تجعلها تعبّر.',
          ),
          RobotPreviewCard(
            personality: c.profile.personality,
            connected: c.connected,
            selected: selected,
            onConnect: widget.onConnect,
          ),
          const SizedBox(height: 16),
          const ShopEntryCard(key: ValueKey('shop-entry')),
          const SizedBox(height: 16),
          if (c.profileDirty) ...[
            const SizedBox(height: 16),
            const Notice(
              'إعدادات الشخصية محفوظة على الهاتف وبانتظار تأكيد الروبوت.',
              warning: true,
            ),
          ],
          const SizedBox(height: 25),
          _RobotSectionHeader(
            title: 'التعبيرات',
            subtitle: '${expressions.length} تعبيرًا متاحًا لهذه النسخة',
            icon: Icons.face_retouching_natural_outlined,
          ),
          if (c.snapshot != null && (c.snapshot?.faceAnimationCount ?? 0) < 15)
            const Notice(
              'نسخة الروبوت الحالية تدعم التعبيرات الأساسية. تظهر التعبيرات الإضافية بعد تحديث برنامج فيمو.',
              icon: Icons.info_outline,
            ),
          RobotExpressionPicker(
            expressions: expressions,
            selectedId: selected.id,
            motion: _motion,
            onSelected: _cubit.selectExpression,
          ),
          const SizedBox(height: 18),
          ProButton(
            label: c.connected
                ? 'إرسال تعبير «${selected.label}»'
                : 'اربط فيمو لإرسال التعبير',
            icon: c.connected ? Icons.send_outlined : Icons.link_outlined,
            busy: locked,
            onPressed: locked
                ? null
                : c.connected
                ? () => _cubit.sendExpression(selected.id)
                : () async {
                    widget.onConnect();
                    return null;
                  },
          ),
          if (state.lastSent != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline, color: p.success, size: 15),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      'آخر تعبير أُرسل: ${ExpressionCatalog.animated.followedBy(ExpressionCatalog.legacy).firstWhere((e) => e.id == state.lastSent, orElse: () => selected).label}',
                      style: TextStyle(color: p.muted, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 28),
          const _RobotSectionHeader(
            title: 'الصوت والشاشة',
            subtitle: 'تحكّم سريع بإعدادات فيمو.',
            icon: Icons.tune_rounded,
          ),
          Reveal(
            delay: 80,
            child: ProSurface(
              child: Column(
                children: [
                  Row(
                    children: [
                      const IconBadge(Icons.volume_up_outlined, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'صوت التنبيهات',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              c.snapshot == null
                                  ? 'تظهر الحالة بعد الاتصال'
                                  : 'صوت التنبيهات والمؤقّت',
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: c.snapshot?.soundEnabled ?? false,
                        onChanged: !canSend || c.snapshot == null
                            ? null
                            : _cubit.setSound,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ProButton(
                    label: 'تجربة الصوت',
                    icon: Icons.graphic_eq_outlined,
                    secondary: true,
                    onPressed: !canSend || c.snapshot?.soundEnabled != true
                        ? null
                        : _cubit.testSound,
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Divider(height: 1),
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final children = [
                        ProButton(
                          label: 'إيقاظ الشاشة',
                          icon: Icons.light_mode_outlined,
                          secondary: true,
                          onPressed: canSend ? () => _cubit.screen(true) : null,
                        ),
                        ProButton(
                          label: 'إطفاء الشاشة',
                          icon: Icons.dark_mode_outlined,
                          secondary: true,
                          onPressed: canSend
                              ? () => _cubit.screen(false)
                              : null,
                        ),
                      ];
                      if (constraints.maxWidth < 340 ||
                          MediaQuery.textScalerOf(context).scale(14) > 18) {
                        return Column(
                          children: [
                            children[0],
                            const SizedBox(height: 10),
                            children[1],
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: children[0]),
                          const SizedBox(width: 10),
                          Expanded(child: children[1]),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'إطفاء الشاشة يبقي الاتصال وجلسة التركيز فعّالين.',
                    style: TextStyle(color: p.muted, fontSize: 12, height: 1.7),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ProSurface(
            accent: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _RobotSectionHeader(
                  title: 'رسالة لشاشة فيمو',
                  subtitle: 'أرسل عبارة قصيرة ليعرضها الروبوت.',
                  icon: Icons.chat_bubble_outline_rounded,
                ),
                ProButton(
                  label: 'كتابة رسالة',
                  icon: Icons.chat_bubble_outline,
                  secondary: true,
                  onPressed: canSend ? _message : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PressableTile(
            onTap: widget.onConnect,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const IconBadge(Icons.wifi_outlined, size: 46),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'الاتصال والتحديثات',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.connected
                              ? 'فيمو متصل بشبكة البيت'
                              : 'ربط فيمو أو استعادة الاتصال',
                          style: TextStyle(
                            color: p.muted,
                            height: 1.6,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_left_rounded, size: 20),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _RobotSectionHeader extends StatelessWidget {
  const _RobotSectionHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          IconBadge(icon, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(color: p.muted, fontSize: 11, height: 1.7),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
