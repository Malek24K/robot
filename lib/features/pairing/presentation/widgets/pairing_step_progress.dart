import 'package:easy_stepper/easy_stepper.dart';
import 'package:flutter/material.dart';
import 'package:vimo/core/theme/app_theme.dart';

class PairingStepProgress extends StatelessWidget {
  const PairingStepProgress({
    super.key,
    required this.step,
    required this.ready,
  });
  final int step;
  final bool ready;
  static const titles = [
    'التحضير',
    'شبكة فيمو',
    'رمز الشاشة',
    'شبكة البيت',
    'التحقق',
  ];
  static const icons = [
    Icons.power_settings_new_outlined,
    Icons.wifi_outlined,
    Icons.lock_outline,
    Icons.router_outlined,
    Icons.verified_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 18),
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    ready ? 'اكتمل الربط' : 'الخطوة ${step + 1} من 5',
                    style: TextStyle(
                      color: p.primaryBright,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    titles[step],
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Semantics(
                label:
                    'مراحل الربط: ${titles.join('، ')}. المرحلة الحالية: ${titles[step]}',
                child: ExcludeSemantics(
                  child: EasyStepper(
                    activeStep: step,
                    enableStepTapping: false,
                    showLoadingAnimation: false,
                    showStepBorder: false,
                    showTitle: false,
                    disableScroll: true,
                    fitWidth: true,
                    stepRadius: 18,
                    internalPadding: 0,
                    padding: EdgeInsets.zero,
                    textDirection: Directionality.of(context),
                    activeStepBackgroundColor: p.primary,
                    finishedStepBackgroundColor: p.primarySoft,
                    unreachedStepBackgroundColor: p.surfaceAlt,
                    activeStepIconColor: AppColors.white,
                    finishedStepIconColor: p.primaryBright,
                    unreachedStepIconColor: p.muted,
                    stepAnimationDuration:
                        MediaQuery.disableAnimationsOf(context)
                        ? const Duration(milliseconds: 1)
                        : const Duration(milliseconds: 380),
                    stepAnimationCurve: Curves.easeOutCubic,
                    lineStyle: LineStyle(
                      lineType: LineType.normal,
                      lineLength: double.infinity,
                      lineThickness: 2,
                      defaultLineColor: p.line,
                      finishedLineColor: p.primaryBright,
                      activeLineColor: p.line,
                    ),
                    steps: [
                      for (var i = 0; i < titles.length; i++)
                        EasyStep(
                          title: titles[i],
                          icon: Icon(icons[i], size: 19),
                          activeIcon: Icon(
                            ready ? Icons.check_rounded : icons[i],
                            size: 19,
                          ),
                          finishIcon: const Icon(Icons.check_rounded, size: 19),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
