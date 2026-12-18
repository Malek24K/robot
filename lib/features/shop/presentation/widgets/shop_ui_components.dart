import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';

IconData shopProductIcon(String id) => switch (id) {
  'headset' => Icons.headphones_rounded,
  'camping_backpack' => Icons.hiking_rounded,
  'backpack' => Icons.backpack_outlined,
  'phone_holder' => Icons.phone_android_rounded,
  'head_bow' => Icons.bakery_dining_outlined,
  'necktie' => Icons.checkroom_rounded,
  'boots' => Icons.ice_skating_outlined,
  _ => Icons.smart_toy_outlined,
};

class ShopSectionTitle extends StatelessWidget {
  const ShopSectionTitle(this.title, {super.key, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 3,
              height: 20,
              margin: const EdgeInsetsDirectional.only(end: 10),
              decoration: BoxDecoration(
                color: context.vimo.primaryBright,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.6,
                ),
              ),
            ),
            if (action != null) action!,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: TextStyle(
              color: context.vimo.muted,
              fontSize: 12,
              height: 1.8,
            ),
          ),
        ],
      ],
    ),
  );
}

/// The external-app action never displays a checkmark implying delivery.
class ShopPrimaryButton extends StatelessWidget {
  const ShopPrimaryButton({
    super.key,
    required this.label,
    required this.icon,
    this.onPressed,
    this.busy = false,
    this.outlined = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy, outlined;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? p.primaryBright : p.muted,
            ),
          )
        else
          Icon(icon, size: 21),
        const SizedBox(width: 10),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    final action = busy ? null : onPressed;
    return Semantics(
      button: true,
      enabled: action != null,
      child: outlined
          ? OutlinedButton(
              onPressed: action,
              style: OutlinedButton.styleFrom(
                backgroundColor: p.surfaceAlt.withValues(alpha: .65),
                side: BorderSide(color: p.primaryBright.withValues(alpha: .24)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: content,
            )
          : DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: action == null
                      ? [p.surfaceAlt, p.surfaceAlt]
                      : [Color.lerp(p.primary, Colors.white, .18)!, p.primary],
                ),
                boxShadow: action == null
                    ? const []
                    : [
                        BoxShadow(
                          color: p.primary.withValues(
                            alpha: p.isDark ? .24 : .16,
                          ),
                          blurRadius: 22,
                          offset: const Offset(0, 7),
                        ),
                      ],
              ),
              child: FilledButton(
                onPressed: action,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  disabledBackgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: content,
              ),
            ),
    );
  }
}

class ShopQuantityControl extends StatelessWidget {
  const ShopQuantityControl({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.prefix = 'quantity',
  });
  final int value;
  final ValueChanged<int> onChanged;
  final bool enabled;
  final String prefix;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.vimo.surfaceAlt,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: context.vimo.primaryBright.withValues(alpha: .19),
      ),
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('$prefix-minus'),
            tooltip: 'تقليل الكمية',
            onPressed: enabled && value > 1 ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_rounded, size: 19),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 32),
            child: Semantics(
              liveRegion: true,
              label: 'الكمية $value',
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
          ),
          IconButton(
            key: ValueKey('$prefix-plus'),
            tooltip: 'زيادة الكمية',
            onPressed: enabled && value < 99
                ? () => onChanged(value + 1)
                : null,
            icon: const Icon(Icons.add_rounded, size: 19),
          ),
        ],
      ),
    ),
  );
}

/// A quiet display surface around the original robot renderer. It never
/// changes the product artwork, accessories or preview selections.
class ShopPreviewStage extends StatelessWidget {
  const ShopPreviewStage({
    super.key,
    required this.child,
    this.compact = false,
  });

  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(compact ? 18 : 24),
        gradient: RadialGradient(
          center: const Alignment(0, -.3),
          radius: .88,
          colors: [
            p.primaryBright.withValues(alpha: p.isDark ? .14 : .12),
            p.surfaceAlt.withValues(alpha: p.isDark ? .45 : .35),
            p.surface.withValues(alpha: 0),
          ],
          stops: const [0, .6, 1],
        ),
      ),
      child: child,
    );
  }
}

class ShopColorDot extends StatelessWidget {
  const ShopColorDot(this.color, {super.key, this.size = 18});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: context.vimo.muted.withValues(alpha: .3)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x10000000),
          blurRadius: 4,
          offset: Offset(0, 2),
        ),
      ],
    ),
  );
}
