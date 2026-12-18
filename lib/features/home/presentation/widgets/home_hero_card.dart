import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/presentation/widgets.dart';
import 'package:vimo/features/home/presentation/models/home_view_data.dart';

class HomeHeroCard extends StatelessWidget {
  const HomeHeroCard({
    super.key,
    required this.data,
    required this.onFocus,
    required this.onConnect,
  });
  final HomeHeroData data;
  final VoidCallback onFocus, onConnect;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return ProSurface(
      accent: true,
      radius: 30,
      padding: const EdgeInsets.all(20),
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: p.isDark
            ? [AppColors.homeHeroDarkTop, AppColors.homeHeroDarkBottom]
            : [AppColors.homeHeroLightTop, AppColors.previewLightBottom],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth < 275 ||
              MediaQuery.textScalerOf(context).scale(14) > 22;
          final copy = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.primaryBright.withValues(alpha: .1),
                  border: Border.all(
                    color: p.primaryBright.withValues(alpha: .2),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'رفيقك اليومي',
                  style: AppTypography.caption.copyWith(
                    color: p.primaryBright,
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'خطوة الآن،\nفرق في يومك.',
                style: AppTypography.title.copyWith(
                  fontSize: 25,
                  color: p.ink,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                data.connected
                    ? 'حدد هدفك، ودع فيمو يرافق جلستك.'
                    : 'اربط فيمو لتبدأ جلساتك وتتابع روتينك.',
                style: AppTypography.caption.copyWith(
                  color: p.muted,
                  height: 1.8,
                ),
              ),
            ],
          );
          final robot = Stack(
            alignment: Alignment.center,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: compact ? 165 : 155,
                  height: compact ? 165 : 155,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        p.primaryBright.withValues(alpha: p.isDark ? .18 : .14),
                        p.primaryBright.withValues(alpha: .02),
                      ],
                    ),
                    border: Border.all(
                      color: p.primaryBright.withValues(alpha: .12),
                    ),
                  ),
                ),
              ),
              RobotAvatar(
                height: compact ? 158 : 175,
                personality: data.personality,
                sleeping: data.sleeping,
              ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                copy,
                Center(child: robot),
              ] else
                Row(
                  children: [
                    Expanded(flex: 5, child: copy),
                    Expanded(flex: 4, child: robot),
                  ],
                ),
              const SizedBox(height: 16),
              ProButton(
                label: data.connected ? 'ابدأ جلسة تركيز' : 'ربط فيمو',
                icon: data.connected
                    ? Icons.play_arrow_rounded
                    : Icons.link_rounded,
                onPressed: () async {
                  (data.connected ? onFocus : onConnect)();
                  return null;
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
