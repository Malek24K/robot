import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_theme.dart';
import 'package:vimo/features/shop/domain/entities/shop_models.dart';

/// A photographed-style base with deterministic, colorable accessory layers.
/// Both views use the same cart choices. It is an illustrative configuration,
/// not a size/fitting model or a promise of the final printed color.
class ShopRobotPreview extends StatefulWidget {
  const ShopRobotPreview({
    super.key,
    required this.selections,
    this.height = 340,
    this.interactive = true,
    this.initialRear = false,
  });

  final Map<String, ShopColor> selections;
  final double height;
  final bool interactive, initialRear;

  @override
  State<ShopRobotPreview> createState() => _ShopRobotPreviewState();
}

class _ShopRobotPreviewState extends State<ShopRobotPreview> {
  late bool _rear = widget.initialRear;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final colors = <String, Color>{
      for (final entry in widget.selections.entries)
        if (entry.key != 'vimo_robot') entry.key: Color(entry.value.argb),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          image: true,
          label:
              'معاينة فيمو من ${_rear ? 'الخلف' : 'الأمام'} مع ${colors.length} إضافات',
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, box) {
                final edge = math.min(box.maxWidth, box.maxHeight);
                return Center(
                  child: SizedBox.square(
                    dimension: edge,
                    child: RepaintBoundary(
                      child: AnimatedSwitcher(
                        duration: Duration(milliseconds: reduced ? 0 : 240),
                        switchInCurve: Curves.easeOutCubic,
                        child: Stack(
                          key: ValueKey(_rear),
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(
                              painter: _AccessoryPainter(
                                colors: colors,
                                rear: _rear,
                                behind: true,
                              ),
                            ),
                            Image.asset(
                              _rear
                                  ? 'assets/shop/vimo_back.png'
                                  : 'assets/shop/vimo_front.png',
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              excludeFromSemantics: true,
                              gaplessPlayback: true,
                            ),
                            CustomPaint(
                              painter: _AccessoryPainter(
                                colors: colors,
                                rear: _rear,
                                behind: false,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (widget.interactive) ...[
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              _ViewButton(
                label: 'الأمام',
                icon: Icons.face_retouching_natural_outlined,
                selected: !_rear,
                onTap: () => setState(() => _rear = false),
              ),
              _ViewButton(
                label: 'الخلف',
                icon: Icons.rotate_90_degrees_ccw_rounded,
                selected: _rear,
                onTap: () => setState(() => _rear = true),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            'معاينة توضيحية • جرّب الإضافات معًا',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: p.muted),
          ),
        ],
      ],
    );
  }
}

class _ViewButton extends StatelessWidget {
  const _ViewButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.vimo;
    return Semantics(
      selected: selected,
      child: OutlinedButton.icon(
        key: ValueKey('shop-view-$label'),
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(100, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          backgroundColor: selected ? p.primarySoft : p.surface,
          side: BorderSide(color: selected ? p.primaryBright : p.line),
        ),
        icon: Icon(icon, size: 17),
        label: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }
}

/// Accessories are drawn at the same normalized 1000x1000 coordinates as the
/// two original transparent product renders. They require no separate bitmap
/// for each color or each combination, keeping downloads and memory bounded.
class _AccessoryPainter extends CustomPainter {
  _AccessoryPainter({
    required this.colors,
    required this.rear,
    required this.behind,
  });

  final Map<String, Color> colors;
  final bool rear, behind;

  Color _light(Color c, [double amount = .34]) =>
      Color.lerp(c, Colors.white, amount)!;
  Color _dark(Color c, [double amount = .25]) =>
      Color.lerp(c, Colors.black, amount)!;

  void _shape(Canvas canvas, Path path, Color color, {double depth = 6}) {
    if (depth > 0) {
      canvas.drawShadow(path, const Color(0x700B0C17), depth, false);
    }
    final rect = path.getBounds();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_light(color), color, _dark(color, .2)],
          stops: const [0, .4, 1],
        ).createShader(rect),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _dark(color, .25).withValues(alpha: .6),
    );
  }

  void _round(
    Canvas canvas,
    Rect rect,
    double radius,
    Color color, {
    double depth = 5,
  }) => _shape(
    canvas,
    Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius))),
    color,
    depth: depth,
  );

  void _line(Canvas canvas, Path path, Color color, double width) {
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1000, size.height / 1000);
    final bag = colors['backpack'] ?? colors['camping_backpack'];
    final camping = colors.containsKey('camping_backpack');
    if (behind) {
      if (colors['phone_holder'] case final Color c) _standBack(canvas, c);
      if (bag != null && !rear) _bagSide(canvas, bag, camping);
      if (colors['headset'] case final Color c) _headband(canvas, c);
    } else {
      if (bag != null) {
        if (rear) {
          _backpack(canvas, bag, camping);
        } else {
          _straps(canvas, bag);
        }
      }
      if (colors['headset'] case final Color c) _earcups(canvas, c);
      if (colors['boots'] case final Color c) _boots(canvas, c);
      if (colors['head_bow'] case final Color c) _bow(canvas, c);
      if (!rear && colors['necktie'] != null) {
        _tie(canvas, colors['necktie']!);
      }
      if (colors['phone_holder'] case final Color c) _standLip(canvas, c);
    }
    canvas.restore();
  }

  void _headband(Canvas canvas, Color c) {
    final dy = rear ? -40.0 : 0.0;
    final band = Path()
      ..moveTo(215, 370 + dy)
      ..cubicTo(205, 125 + dy, 270, 118 + dy, 495, 118 + dy)
      ..cubicTo(722, 118 + dy, 780, 139 + dy, 777, 370 + dy);
    _line(canvas, band, _dark(c, .5), 40);
    _line(canvas, band.shift(const Offset(0, -4)), c, 27);
    _line(canvas, band.shift(const Offset(0, -10)), _light(c, .6), 5);
  }

  void _earcups(Canvas canvas, Color c) {
    final dy = rear ? -25.0 : 0.0;
    final left = rear ? 193.0 : 209.0;
    final right = rear ? 729.0 : 720.0;
    for (final x in [left, right]) {
      _round(canvas, Rect.fromLTWH(x, 302 + dy, 79, 196), 33, _dark(c, .65));
      _round(canvas, Rect.fromLTWH(x - 3, 309 + dy, 63, 182), 27, c);
      _round(
        canvas,
        Rect.fromLTWH(x + 11, 330 + dy, 31, 116),
        14,
        _dark(c, .16),
        depth: 0,
      );
      _line(
        canvas,
        Path()
          ..moveTo(x + 11, 344 + dy)
          ..lineTo(x + 11, 422 + dy),
        _light(c, .6).withValues(alpha: .8),
        2,
      );
    }
    if (!rear) {
      final boom = Path()
        ..moveTo(253, 462)
        ..cubicTo(265, 524, 300, 552, 367, 549);
      _line(canvas, boom, _dark(c, .55), 19);
      _line(canvas, boom.shift(const Offset(0, -3)), _light(c, .12), 8);
      _round(canvas, const Rect.fromLTWH(351, 535, 72, 30), 15, _dark(c, .5));
    }
  }

  void _straps(Canvas canvas, Color c) {
    // Shoulder straps stop short of the screen and remain behind the arms.
    for (final flip in [false, true]) {
      canvas.save();
      if (flip) {
        canvas.translate(983, 0);
        canvas.scale(-1, 1);
      }
      final strap = Path()
        ..moveTo(268, 341)
        ..cubicTo(251, 397, 253, 502, 269, 557)
        ..lineTo(288, 548)
        ..cubicTo(278, 463, 278, 408, 291, 349)
        ..close();
      _shape(canvas, strap, c, depth: 3);
      _line(
        canvas,
        Path()
          ..moveTo(278, 359)
          ..quadraticBezierTo(263, 460, 277, 526),
        _light(c, .5),
        2,
      );
      _round(
        canvas,
        const Rect.fromLTWH(263, 504, 29, 32),
        6,
        _dark(c, .45),
        depth: 1,
      );
      _round(canvas, const Rect.fromLTWH(270, 509, 15, 22), 3, c, depth: 0);
      canvas.restore();
    }
  }

  void _bagSide(Canvas canvas, Color c, bool camping) {
    _round(
      canvas,
      const Rect.fromLTWH(661, 418, 144, 300),
      42,
      _dark(c, .12),
      depth: 10,
    );
    _round(canvas, const Rect.fromLTWH(736, 465, 66, 176), 22, c, depth: 3);
    _line(
      canvas,
      Path()
        ..moveTo(764, 482)
        ..lineTo(764, 621),
      _light(c, .45),
      3,
    );
    if (camping) {
      _round(
        canvas,
        const Rect.fromLTWH(656, 375, 150, 91),
        39,
        _light(c, .05),
      );
      canvas.drawOval(
        const Rect.fromLTWH(747, 379, 55, 80),
        Paint()..color = _dark(c, .2),
      );
      canvas.drawOval(
        const Rect.fromLTWH(759, 392, 31, 53),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = _light(c, .25),
      );
    }
  }

  void _backpack(Canvas canvas, Color c, bool camping) {
    final straps = Path()
      ..moveTo(225, 441)
      ..quadraticBezierTo(486, 493, 750, 442)
      ..lineTo(752, 482)
      ..quadraticBezierTo(486, 529, 224, 483)
      ..close();
    _shape(canvas, straps, _dark(c, .1), depth: 4);
    // Stand-off straps and a handle give depth without filling the full body.
    _round(canvas, const Rect.fromLTWH(338, 339, 37, 123), 16, _dark(c, .15));
    _round(canvas, const Rect.fromLTWH(607, 339, 37, 123), 16, _dark(c, .15));
    final handle = Path()
      ..moveTo(419, 428)
      ..lineTo(419, 394)
      ..quadraticBezierTo(420, 375, 440, 375)
      ..lineTo(539, 375)
      ..quadraticBezierTo(559, 375, 560, 395)
      ..lineTo(560, 428);
    _line(canvas, handle, _dark(c, .3), 22);
    _line(canvas, handle.shift(const Offset(0, -3)), _light(c, .28), 12);
    _round(
      canvas,
      const Rect.fromLTWH(298, 419, 390, 283),
      43,
      _dark(c, .18),
      depth: 13,
    );
    _round(canvas, const Rect.fromLTWH(285, 408, 384, 282), 39, c, depth: 6);
    _round(
      canvas,
      const Rect.fromLTWH(304, 421, 346, 89),
      22,
      _light(c, .08),
      depth: 5,
    );
    _line(
      canvas,
      Path()
        ..moveTo(324, 490)
        ..quadraticBezierTo(478, 505, 627, 490),
      _dark(c, .2),
      3,
    );
    _round(
      canvas,
      const Rect.fromLTWH(315, 544, 324, 126),
      24,
      _dark(c, .06),
      depth: 4,
    );
    _line(
      canvas,
      Path()
        ..moveTo(336, 566)
        ..lineTo(616, 566),
      _light(c, .45),
      2,
    );
    _round(
      canvas,
      const Rect.fromLTWH(462, 482, 38, 65),
      8,
      _dark(c, .15),
      depth: 1,
    );
    _round(
      canvas,
      const Rect.fromLTWH(449, 515, 66, 44),
      10,
      const Color(0xFFECE5D8),
      depth: 3,
    );
    _round(
      canvas,
      const Rect.fromLTWH(461, 525, 42, 24),
      4,
      _dark(c, .2),
      depth: 0,
    );
    _line(
      canvas,
      Path()
        ..moveTo(321, 443)
        ..lineTo(321, 473),
      _light(c, .55),
      3,
    );
    if (camping) {
      _round(
        canvas,
        const Rect.fromLTWH(272, 348, 406, 106),
        45,
        _light(c, .08),
        depth: 9,
      );
      canvas.drawOval(
        const Rect.fromLTWH(610, 354, 63, 94),
        Paint()..color = _dark(c, .23),
      );
      canvas.drawOval(
        const Rect.fromLTWH(621, 368, 41, 67),
        Paint()
          ..color = _light(c, .17)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5,
      );
      canvas.drawOval(
        const Rect.fromLTWH(632, 385, 20, 32),
        Paint()
          ..color = _dark(c, .35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      for (final x in [352.0, 548.0]) {
        _round(
          canvas,
          Rect.fromLTWH(x, 344, 27, 115),
          8,
          const Color(0xFFECE5D8),
          depth: 2,
        );
      }
    }
  }

  void _boots(Canvas canvas, Color c) {
    final xs = rear ? [268.0, 522.0] : [292.0, 516.0];
    final y = rear ? 811.0 : 780.0;
    final width = rear ? 181.0 : 167.0;
    for (final x in xs) {
      final path = Path()
        ..moveTo(x + 5, y)
        ..quadraticBezierTo(x + width / 2, y + 13, x + width - 6, y)
        ..lineTo(x + width, y + 53)
        ..quadraticBezierTo(x + width + 11, y + 77, x + width - 16, y + 82)
        ..quadraticBezierTo(x + width / 2, y + 95, x + 15, y + 82)
        ..quadraticBezierTo(x - 10, y + 75, x - 5, y + 56)
        ..close();
      _shape(canvas, path, c, depth: 7);
      _line(
        canvas,
        Path()
          ..moveTo(x + 10, y + 11)
          ..quadraticBezierTo(x + width / 2, y + 23, x + width - 14, y + 11),
        _light(c, .62),
        4,
      );
      _line(
        canvas,
        Path()
          ..moveTo(x + 7, y + 73)
          ..quadraticBezierTo(x + width / 2, y + 88, x + width - 9, y + 73),
        _dark(c, .3),
        9,
      );
      _line(
        canvas,
        Path()
          ..moveTo(x + 11, y + 69)
          ..quadraticBezierTo(x + width / 2, y + 81, x + width - 14, y + 69),
        _light(c, .35),
        2,
      );
      if (!rear) {
        for (final offset in [29.0, 40.0]) {
          _line(
            canvas,
            Path()
              ..moveTo(x + 54, y + offset)
              ..lineTo(x + width - 48, y + offset - 1),
            _light(c, .66),
            3.3,
          );
        }
      }
    }
  }

  void _bow(Canvas canvas, Color c) {
    canvas.save();
    canvas.translate(rear ? 650 : 646, rear ? 188 : 226);
    canvas.rotate(.13);
    for (final mirror in [false, true]) {
      canvas.save();
      if (mirror) canvas.scale(-1, 1);
      final wing = Path()
        ..moveTo(-12, -10)
        ..cubicTo(-50, -40, -87, -56, -94, -33)
        ..cubicTo(-111, -5, -103, 32, -82, 39)
        ..quadraticBezierTo(-46, 29, -12, 9)
        ..close();
      _shape(canvas, wing, c, depth: 6);
      _line(
        canvas,
        Path()
          ..moveTo(-26, -2)
          ..quadraticBezierTo(-56, -5, -83, -27),
        _light(c, .48),
        3,
      );
      _line(
        canvas,
        Path()
          ..moveTo(-27, 5)
          ..quadraticBezierTo(-59, 16, -79, 27),
        _dark(c, .23),
        3,
      );
      canvas.restore();
    }
    _round(canvas, const Rect.fromLTWH(-16, -19, 32, 40), 11, c, depth: 4);
    _line(
      canvas,
      Path()
        ..moveTo(-7, -11)
        ..lineTo(-7, 9),
      _light(c, .55),
      3,
    );
    canvas.restore();
  }

  void _tie(Canvas canvas, Color c) {
    final blade = Path()
      ..moveTo(482, 589)
      ..lineTo(505, 589)
      ..lineTo(528, 702)
      ..quadraticBezierTo(495, 739, 459, 703)
      ..close();
    _shape(canvas, blade, c, depth: 6);
    final knot = Path()
      ..moveTo(468, 568)
      ..quadraticBezierTo(495, 560, 519, 568)
      ..lineTo(505, 598)
      ..lineTo(481, 598)
      ..close();
    _shape(canvas, knot, _light(c, .08), depth: 4);
    _line(
      canvas,
      Path()
        ..moveTo(490, 607)
        ..lineTo(482, 697),
      _light(c, .4),
      2.5,
    );
  }

  void _standBack(Canvas canvas, Color c) {
    final y = rear ? 874.0 : 844.0;
    _round(
      canvas,
      Rect.fromLTWH(226, y - 40, 550, 108),
      40,
      _dark(c, .12),
      depth: 10,
    );
    _round(canvas, Rect.fromLTWH(209, y + 4, 584, 64), 32, c, depth: 5);
    _round(
      canvas,
      Rect.fromLTWH(257, y - 18, 489, 46),
      20,
      _dark(c, .3),
      depth: 0,
    );
  }

  void _standLip(Canvas canvas, Color c) {
    final y = rear ? 889.0 : 859.0;
    final lip = Path()
      ..moveTo(217, y)
      ..quadraticBezierTo(494, y + 37, 785, y)
      ..lineTo(781, y + 25)
      ..quadraticBezierTo(494, y + 58, 220, y + 25)
      ..close();
    _shape(canvas, lip, c, depth: 1);
    _line(
      canvas,
      Path()
        ..moveTo(237, y + 5)
        ..quadraticBezierTo(494, y + 33, 765, y + 5),
      _light(c, .6),
      2,
    );
  }

  @override
  bool shouldRepaint(covariant _AccessoryPainter oldDelegate) =>
      rear != oldDelegate.rear ||
      behind != oldDelegate.behind ||
      !mapEquals(colors, oldDelegate.colors);
}
