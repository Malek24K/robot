import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:vimo/core/presentation/action_runner.dart';
import 'package:vimo/core/presentation/components/pro_components.dart';
import 'package:vimo/core/theme/app_theme.dart';

Future<bool> act(
  BuildContext context,
  ActionRunner app,
  Future<void> Function() action, [
  String? success,
]) async {
  final error = await app.perform(action);
  if (!context.mounted) return error == null;
  final text = error ?? success;
  if (text != null && text.isNotEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          text,
          style: error == null ? null : const TextStyle(color: AppColors.white),
        ),
        backgroundColor: error == null ? null : AppColors.errorSurface,
      ),
    );
  }
  return error == null;
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: ListView(
          key: PageStorageKey(runtimeType.toString()),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(
            box.maxWidth < 360 ? 16 : 24,
            8,
            box.maxWidth < 360 ? 16 : 24,
            28,
          ),
          children: children,
        ),
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final fill = color == null || color == AppColors.white
        ? p.surface
        : p.isDark
        ? Color.lerp(color, p.surface, .89)!
        : color!;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: p.line),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) =>
      SectionLabel(title, subtitle: subtitle, action: trailing);
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.warning = false, this.icon});
  final String text;
  final bool warning;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final tint = warning ? p.warning : p.primaryBright;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tint.withValues(alpha: .16)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon ?? Icons.info_outline_rounded, size: 21, color: tint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: p.ink, height: 1.7, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.online, this.onTap});
  final bool online;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final color = online ? p.success : p.muted;
    return Semantics(
      button: onTap != null,
      label: online ? 'فيمو متصل' : 'فيمو غير متصل',
      child: Material(
        color: color.withValues(alpha: .07),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: .16)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    online ? Icons.wifi_rounded : Icons.wifi_off_outlined,
                    size: 17,
                    color: color,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    online ? 'متصل' : 'غير متصل',
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });
  final IconData icon;
  final String title, body;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      children: [
        const SizedBox(height: 8),
        IconBadge(icon, size: 64),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 19,
            height: 1.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 9),
        Text(
          body,
          textAlign: TextAlign.center,
          style: TextStyle(
            height: 1.8,
            color: context.vimo.muted,
            fontSize: 13,
          ),
        ),
        if (action != null) ...[const SizedBox(height: 20), action!],
        const SizedBox(height: 8),
      ],
    ),
  );
}

/// Code-drawn dimensional robot: no network assets or added renderer dependency.
class RobotAvatar extends StatefulWidget {
  const RobotAvatar({
    super.key,
    this.personality = 'playful',
    this.height = 210,
    this.sleeping = false,
    this.expression,
  });
  final String personality;
  final double height;
  final bool sleeping;
  final String? expression;
  @override
  State<RobotAvatar> createState() => _RobotAvatarState();
}

class _RobotAvatarState extends State<RobotAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context)) {
      _animation.stop();
      _animation.value = .5;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant RobotAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expression != widget.expression && _animation.isAnimating) {
      _animation.forward(from: 0).then((_) {
        if (mounted &&
            !MediaQuery.disableAnimationsOf(context) &&
            TickerMode.of(context))
          _animation.repeat();
      });
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'مجسم فيمو',
    child: RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: widget.height * 1.2,
        child: AnimatedBuilder(
          animation: _animation,
          builder: (_, _) => CustomPaint(
            painter: RobotPainter(
              personality: widget.personality,
              sleeping: widget.sleeping,
              expression: widget.expression,
              movement: _animation.value,
              dark: context.vimo.isDark,
            ),
          ),
        ),
      ),
    ),
  );
}

class RobotPainter extends CustomPainter {
  RobotPainter({
    required this.personality,
    required this.sleeping,
    required this.movement,
    this.expression,
    this.dark = false,
  });
  final String personality;
  final bool sleeping, dark;
  final String? expression;
  final double movement;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = math.min(size.width / 280, size.height / 240);
    canvas.translate(
      (size.width - 280 * scale) / 2,
      (size.height - 240 * scale) / 2,
    );
    canvas.scale(scale);
    final p = Paint()..isAntiAlias = true;
    p.color = AppColors.black.withValues(alpha: dark ? .25 : .08);
    p.maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawOval(const Rect.fromLTWH(56, 216, 169, 13), p);
    p.maskFilter = null;
    p.color = AppColors
        .white; // Restore opacity before painting the solid robot shell.
    canvas.translate(0, math.sin(movement * math.pi * 2) * 3.5);
    final arm = Path()
      ..moveTo(70, 121)
      ..cubicTo(40, 117, 20, 157, 38, 178)
      ..cubicTo(51, 193, 69, 162, 82, 153)
      ..close();
    p.shader = const LinearGradient(
      colors: [AppColors.robotSideLight, AppColors.robotSideShade],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).createShader(const Rect.fromLTWH(24, 115, 62, 70));
    canvas.drawPath(arm, p);
    canvas.save();
    canvas.translate(280, 0);
    canvas.scale(-1, 1);
    canvas.drawPath(arm, p);
    canvas.restore();
    p.shader = const LinearGradient(
      colors: [AppColors.robotFootLight, AppColors.robotFootShade],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    ).createShader(const Rect.fromLTWH(72, 186, 136, 35));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(74, 185, 57, 32),
        const Radius.circular(16),
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(148, 185, 57, 32),
        const Radius.circular(16),
      ),
      p,
    );
    const body = Rect.fromLTWH(60, 20, 160, 180);
    p.shader = const LinearGradient(
      colors: [
        AppColors.white,
        AppColors.robotShellLight,
        AppColors.robotShellShade,
      ],
      stops: [0, .55, 1],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).createShader(body);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(46)),
      p,
    );
    p.shader = null;
    p.color = AppColors.white.withValues(alpha: .9);
    p.style = PaintingStyle.stroke;
    p.strokeWidth = 1.8;
    canvas.drawRRect(
      RRect.fromRectAndRadius(body.deflate(1.2), const Radius.circular(45)),
      p,
    );
    p.style = PaintingStyle.fill;
    p.color = AppColors.white;
    const bezel = Rect.fromLTWH(72, 38, 136, 104);
    p.shader = const LinearGradient(
      colors: [AppColors.robotFrameLight, AppColors.robotFrameShade],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).createShader(bezel);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bezel, const Radius.circular(32)),
      p,
    );
    const screen = Rect.fromLTWH(79, 45, 122, 90);
    p.shader = const LinearGradient(
      colors: [AppColors.robotScreenTop, AppColors.robotScreenBottom],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ).createShader(screen);
    canvas.drawRRect(
      RRect.fromRectAndRadius(screen, const Radius.circular(26)),
      p,
    );
    p.shader = null;
    p.color = AppColors.white.withValues(alpha: .06);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(87, 50, 105, 19),
        const Radius.circular(13),
      ),
      p,
    );
    _face(canvas, p);
    p.style = PaintingStyle.fill;
    p.shader = const RadialGradient(
      colors: [AppColors.robotPowerLight, VimoColors.teal],
      center: Alignment(-.35, -.45),
    ).createShader(const Rect.fromLTWH(131, 161, 18, 18));
    canvas.drawCircle(const Offset(140, 170), 8.5, p);
    p.shader = null;
    p.color = AppColors.white.withValues(alpha: .7);
    canvas.drawCircle(const Offset(137, 167), 2.3, p);
    canvas.restore();
  }

  void _face(Canvas canvas, Paint p) {
    final e = sleeping
        ? 'sleep_face'
        : expression ?? (personality == 'calm' ? 'sleepy' : 'neutral');
    p.color = AppColors.robotEyes;
    p.strokeWidth = 6;
    p.strokeCap = StrokeCap.round;
    final blink = e == 'wink' || e == 'blink'
        ? movement < .055
        : movement > .91 && movement < .945;
    void eye(double x, bool closed) {
      if (closed) {
        p.style = PaintingStyle.stroke;
        canvas.drawLine(Offset(x, 84), Offset(x + 16, 84), p);
      } else {
        p.style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 2, 71, 12, 26),
            const Radius.circular(6),
          ),
          p,
        );
      }
    }

    if (e == 'love' || e == 'heart') {
      for (final x in [103.0, 159.0]) {
        final heart = Path()
          ..moveTo(x + 9, 98)
          ..cubicTo(x - 12, 82, x - 3, 68, x + 9, 80)
          ..cubicTo(x + 21, 68, x + 30, 82, x + 9, 98)
          ..close();
        p.style = PaintingStyle.fill;
        canvas.drawPath(heart, p);
      }
    } else if (['happy', 'smile', 'laugh', 'excited'].contains(e)) {
      p.style = PaintingStyle.stroke;
      for (final x in [101.0, 157.0])
        canvas.drawArc(
          Rect.fromLTWH(x, 77, 20, 20),
          math.pi + .2,
          math.pi - .4,
          false,
          p,
        );
    } else if (['sleep_face', 'sleepy'].contains(e)) {
      p.style = PaintingStyle.stroke;
      for (final x in [101.0, 157.0])
        canvas.drawArc(
          Rect.fromLTWH(x, 73, 20, 18),
          .2,
          math.pi - .4,
          false,
          p,
        );
    } else if (e == 'dizzy') {
      p.style = PaintingStyle.stroke;
      p.strokeWidth = 4;
      for (final x in [103.0, 159.0]) {
        canvas.drawLine(Offset(x, 77), Offset(x + 16, 93), p);
        canvas.drawLine(Offset(x + 16, 77), Offset(x, 93), p);
      }
    } else {
      eye(103, blink);
      eye(159, blink && e != 'wink' && e != 'blink');
      if (['angry', 'focus', 'suspicious', 'sad', 'cry'].contains(e)) {
        p.style = PaintingStyle.stroke;
        p.strokeWidth = 4;
        final down = e == 'sad' || e == 'cry';
        canvas.drawLine(
          Offset(101, down ? 66 : 62),
          Offset(122, down ? 62 : 69),
          p,
        );
        canvas.drawLine(
          Offset(158, down ? 62 : 69),
          Offset(179, down ? 66 : 62),
          p,
        );
      }
    }
    p.style = PaintingStyle.stroke;
    p.strokeWidth = 3;
    if (e == 'surprised') {
      canvas.drawOval(const Rect.fromLTWH(136, 102, 9, 12), p);
    } else if (e == 'sad' || e == 'cry') {
      canvas.drawArc(
        const Rect.fromLTWH(132, 108, 17, 10),
        math.pi + .1,
        math.pi - .2,
        false,
        p,
      );
    } else if (e == 'focus' || e == 'angry') {
      canvas.drawLine(const Offset(133, 108), const Offset(148, 108), p);
    } else {
      canvas.drawArc(
        const Rect.fromLTWH(131, 100, 19, 12),
        .1,
        math.pi - .2,
        false,
        p,
      );
    }
    p.style = PaintingStyle.fill;
  }

  @override
  bool shouldRepaint(covariant RobotPainter old) =>
      old.personality != personality ||
      old.sleeping != sleeping ||
      old.movement != movement ||
      old.expression != expression ||
      old.dark != dark;
}

class Metric extends StatelessWidget {
  const Metric({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
  });
  final String value, label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: ProSurface(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            IconBadge(icon, size: 36),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.vimo.muted, fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );
}

class ClayAction extends StatelessWidget {
  const ClayAction({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.color = VimoColors.sky,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;
  @override
  Widget build(BuildContext context) => PressableTile(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconBadge(icon),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: context.vimo.muted,
                      fontSize: 11,
                      height: 1.7,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_left_rounded, size: 20, color: context.vimo.muted),
        ],
      ),
    ),
  );
}
