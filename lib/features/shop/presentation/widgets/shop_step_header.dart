import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';

class ShopStepHeader extends StatelessWidget {
  const ShopStepHeader({
    super.key,
    required this.step,
    required this.onStep,
    this.enabled = true,
  });

  final int step;
  final ValueChanged<int> onStep;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    const labels = ['اختياراتك', 'بياناتك', 'المراجعة'];
    if (MediaQuery.textScalerOf(context).scale(12) > 18) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${step + 1} / 3',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
                Text(
                  labels[step],
                  style: TextStyle(
                    fontSize: 14,
                    color: p.primaryBright,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: List.generate(
              3,
              (index) => Expanded(
                child: Semantics(
                  label: 'الخطوة ${index + 1}: ${labels[index]}',
                  selected: index == step,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      key: ValueKey('shop-step-$index'),
                      onTap: enabled && index < step
                          ? () => onStep(index)
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: index <= step ? p.primary : p.line,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Semantics(
      label: 'الخطوة ${step + 1} من 3',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(3, (index) {
          final active = index == step;
          final complete = index < step;
          final canTap = enabled && index < step;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Semantics(
                selected: active,
                button: canTap,
                child: InkWell(
                  key: ValueKey('shop-step-$index'),
                  borderRadius: BorderRadius.circular(18),
                  onTap: canTap ? () => onStep(index) : null,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      vertical: 11,
                      horizontal: 5,
                    ),
                    decoration: BoxDecoration(
                      color: active ? p.primarySoft : p.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: active
                            ? p.primaryBright.withValues(alpha: .42)
                            : p.line.withValues(alpha: .8),
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          height: 27,
                          width: 27,
                          decoration: BoxDecoration(
                            color: active ? p.primary : p.surfaceAlt,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: active
                                  ? Colors.white.withValues(alpha: .16)
                                  : p.line,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: complete
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 17,
                                  color: p.primaryBright,
                                )
                              : Text(
                                  '${index + 1}',
                                  style: TextStyle(
                                    color: active ? Colors.white : p.muted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          labels[index],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            fontWeight: active
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: active ? p.primaryBright : p.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
