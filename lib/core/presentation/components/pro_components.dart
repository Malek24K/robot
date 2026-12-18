import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:on_process_button_widget/on_process_button_widget.dart';

import 'package:vimo/core/theme/app_theme.dart';

/// A one-time entrance, not an animation restarted by robot polling.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.delay = 0});
  final Widget child;
  final int delay;
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  Timer? _delay;
  bool _started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _delay?.cancel();
      _controller.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _delay = Timer(Duration(milliseconds: widget.delay), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, .035),
        end: Offset.zero,
      ).animate(_curve),
      child: widget.child,
    ),
  );
}

class ProSurface extends StatelessWidget {
  const ProSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.accent = false,
    this.gradient,
    this.radius = 26,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool accent;
  final Gradient? gradient;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient:
            gradient ??
            LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: accent
                  ? [p.primarySoft, Color.lerp(p.surface, p.primarySoft, .24)!]
                  : [Color.lerp(p.surface, p.surfaceAlt, .32)!, p.surface],
            ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: accent ? p.primaryBright.withValues(alpha: .3) : p.line,
        ),
        boxShadow: [
          BoxShadow(
            color: p.shadow.withValues(alpha: p.isDark ? .22 : .045),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// One consistent async control. A checkmark requires a real success result.
class ProButton extends StatelessWidget {
  const ProButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.busy = false,
    this.secondary = false,
    this.destructive = false,
  });
  final String label;
  final IconData? icon;
  final Future<bool?> Function()? onPressed;
  final bool busy, secondary, destructive;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final enabled = onPressed != null && !busy;
    final tint = destructive ? p.error : p.primaryBright;
    final background = !enabled && !busy
        ? p.surfaceAlt
        : secondary || destructive
        ? tint.withValues(alpha: p.isDark ? .12 : .07)
        : p.primary;
    final foreground = !enabled && !busy
        ? p.muted
        : secondary || destructive
        ? tint
        : AppColors.white;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: busy ? '$label، جارٍ التنفيذ' : null,
      child: OnProcessButtonWidget(
        enable: enabled,
        isRunning: busy,
        expanded: true,
        expandedIcon: true,
        roundBorderWhenRunning: false,
        animationDuration: reduced
            ? const Duration(milliseconds: 1)
            : const Duration(milliseconds: 220),
        statusShowingDuration: reduced
            ? const Duration(milliseconds: 350)
            : const Duration(milliseconds: 700),
        constraints: const BoxConstraints(minHeight: 54),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 16,
        ),
        backgroundColor: background,
        iconColor: foreground,
        fontColor: foreground,
        fontWeight: FontWeight.w700,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: secondary || destructive
              ? tint.withValues(alpha: .24)
              : enabled
              ? AppColors.white.withValues(alpha: .18)
              : p.line,
        ),
        boxShadow: enabled && !secondary && !destructive
            ? [
                BoxShadow(
                  color: p.primary.withValues(alpha: p.isDark ? .3 : .2),
                  blurRadius: 22,
                  offset: const Offset(0, 7),
                  spreadRadius: -5,
                ),
              ]
            : const [],
        onRunningWidget: SizedBox(
          width: 21,
          height: 21,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: foreground),
        ),
        onSuccessWidget: Icon(Icons.check_rounded, size: 25, color: foreground),
        onErrorWidget: Icon(
          Icons.error_outline_rounded,
          size: 25,
          color: foreground,
        ),
        onTap: !enabled
            ? null
            : () async {
                HapticFeedback.selectionClick();
                try {
                  return await onPressed!();
                } catch (_) {
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تعذّر تنفيذ العملية. حاول مرة أخرى.'),
                      ),
                    );
                  return false;
                }
              },
        // Package 2.1.0 colors status icons; give content icons the same color.
        child: IconTheme(
          data: IconThemeData(color: foreground),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 21),
                const SizedBox(width: 9),
              ],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      ),
    );
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.color, this.size = 46});
  final IconData icon;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.vimo.primaryBright;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [c.withValues(alpha: .18), c.withValues(alpha: .06)],
        ),
        borderRadius: BorderRadius.circular(size * .32),
        border: Border.all(color: c.withValues(alpha: .18)),
      ),
      child: Icon(icon, color: c, size: size * .46),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.title, {super.key, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.section.copyWith(
                  color: context.vimo.ink,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: context.vimo.muted,
                    fontSize: 12,
                    height: 1.7,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 8), action!],
      ],
    ),
  );
}

/// Normalize Arabic and Persian numerals before the field's range validation.
class DigitsOnlyFormatter extends TextInputFormatter {
  const DigitsOnlyFormatter();
  static String normalize(String value) => String.fromCharCodes(
    value.runes.map((r) {
      if (r >= 0x660 && r <= 0x669) return r - 0x660 + 48;
      if (r >= 0x6f0 && r <= 0x6f9) return r - 0x6f0 + 48;
      return r;
    }),
  );
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final normalized = newValue.copyWith(text: normalize(newValue.text));
    return FilteringTextInputFormatter.digitsOnly.formatEditUpdate(
      oldValue,
      normalized,
    );
  }
}

class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.min = 0,
    this.max = 59,
    this.onChanged,
    this.enabled = true,
    this.focusNode,
    this.suffix,
  });
  final TextEditingController controller;
  final String label;
  final int min, max;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final FocusNode? focusNode;
  final String? suffix;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    focusNode: focusNode,
    enabled: enabled,
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.next,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    autocorrect: false,
    enableSuggestions: false,
    inputFormatters: [
      const DigitsOnlyFormatter(),
      LengthLimitingTextInputFormatter(max.toString().length),
    ],
    onChanged: onChanged,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    style: TextStyle(
      fontSize: 24,
      color: context.vimo.ink,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    decoration: InputDecoration(
      labelText: label,
      suffixText: suffix,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      helperText: 'من $min إلى $max',
      helperMaxLines: 2,
    ),
    validator: (value) {
      final n = int.tryParse(DigitsOnlyFormatter.normalize(value ?? ''));
      return n == null || n < min || n > max
          ? 'أدخل قيمة من $min إلى $max'
          : null;
    },
  );
}

/// A spring-like press interaction with native keyboard, focus and ripple.
class PressableTile extends StatefulWidget {
  const PressableTile({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 22,
    this.color,
    this.border,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;
  final BorderSide? border;
  @override
  State<PressableTile> createState() => _PressableTileState();
}

class _PressableTileState extends State<PressableTile> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed && !MediaQuery.disableAnimationsOf(context) ? .978 : 1,
    duration: const Duration(milliseconds: 150),
    curve: Curves.easeOut,
    child: Material(
      color: widget.color ?? context.vimo.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(widget.radius),
        side: widget.border ?? BorderSide(color: context.vimo.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onHighlightChanged: (v) {
          if (mounted) setState(() => _pressed = v);
        },
        child: widget.child,
      ),
    ),
  );
}
