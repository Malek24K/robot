import 'package:flutter/material.dart';

/// Shared light/dark palette. Brand primary stays #6959C8.

/// Original VIMO brand; historic names remain for older optional screens.
abstract final class VimoColors {
  static const teal = Color(0xFF6959C8);
  static const ink = Color(0xFF25233B);
  static const muted = Color(0xFF716E85);
  static const mint = Color(0xFFEDE9FC);
  static const cream = Color(0xFFF7F7FC);
  static const coral = Color(0xFFDFA68C);
  static const line = Color(0xFFE5E2F0);
  static const lavender = Color(0xFFECE7FF);
  static const sky = Color(0xFFEBEEFA);
  static const peach = Color(0xFFFBEEE7);
  static const seafoam = Color(0xFFE9F5EF);
  static const shadow = Color(0xFF302451);
}

class VimoPalette extends ThemeExtension<VimoPalette> {
  const VimoPalette({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.muted,
    required this.line,
    required this.primarySoft,
    required this.primaryBright,
    required this.success,
    required this.warning,
    required this.error,
    required this.shadow,
  });
  final bool isDark;
  final Color background, surface, surfaceAlt, ink, muted, line;
  final Color primarySoft, primaryBright, success, warning, error, shadow;
  Color get primary => AppColors.primary;

  static const light = VimoPalette(
    isDark: false,
    background: Color(0xFFF6F5FB),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF0ECF9),
    ink: Color(0xFF241F3C),
    muted: Color(0xFF716B87),
    line: Color(0xFFE5DFF2),
    primarySoft: Color(0xFFEDE6FD),
    primaryBright: Color(0xFF6959C8),
    success: Color(0xFF25765F),
    warning: Color(0xFF936019),
    error: Color(0xFFB53D55),
    shadow: Color(0x123F2F6F),
  );
  static const dark = VimoPalette(
    isDark: true,
    background: Color(0xFF0C0B16),
    surface: Color(0xFF181526),
    surfaceAlt: Color(0xFF231D36),
    ink: Color(0xFFF5F1FF),
    muted: Color(0xFFADA4C4),
    line: Color(0xFF39304F),
    primarySoft: Color(0xFF32254F),
    primaryBright: Color(0xFFC5ADFF),
    success: Color(0xFF80D1B3),
    warning: Color(0xFFE6BB7A),
    error: Color(0xFFFF9BB0),
    shadow: Color(0x38000000),
  );

  @override
  VimoPalette copyWith({
    bool? isDark,
    Color? background,
    Color? surface,
    Color? surfaceAlt,
    Color? ink,
    Color? muted,
    Color? line,
    Color? primarySoft,
    Color? primaryBright,
    Color? success,
    Color? warning,
    Color? error,
    Color? shadow,
  }) => VimoPalette(
    isDark: isDark ?? this.isDark,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    primarySoft: primarySoft ?? this.primarySoft,
    primaryBright: primaryBright ?? this.primaryBright,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    shadow: shadow ?? this.shadow,
  );

  @override
  VimoPalette lerp(covariant VimoPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return VimoPalette(
      isDark: t < .5 ? isDark : other.isDark,
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceAlt: mix(surfaceAlt, other.surfaceAlt),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      line: mix(line, other.line),
      primarySoft: mix(primarySoft, other.primarySoft),
      primaryBright: mix(primaryBright, other.primaryBright),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      error: mix(error, other.error),
      shadow: mix(shadow, other.shadow),
    );
  }
}

extension VimoThemeContext on BuildContext {
  VimoPalette get vimo =>
      Theme.of(this).extension<VimoPalette>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? VimoPalette.dark
          : VimoPalette.light);
}

/// Shared surface, illustration and interaction color tokens.
abstract final class AppColors {
  static const primary = Color(0xFF6959C8);
  // Interface accents only. Robot materials and its OLED colours stay intact.
  static const accentViolet = Color(0xFF9172EF);
  static const accentCool = Color(0xFF75D8D0);
  static const white = Colors.white;
  static const black = Colors.black;
  static const transparent = Colors.transparent;
  static const errorSurface = Color(0xFF8B3046);
  static const robotSideLight = Color(0xFFFEFEFF);
  static const robotSideShade = Color(0xFFC7C9DB);
  static const robotFootLight = Color(0xFFFDFDFF);
  static const robotFootShade = Color(0xFFC5C7DA);
  static const robotShellLight = Color(0xFFF9F8FF);
  static const robotShellShade = Color(0xFFD5D3E7);
  static const robotFrameLight = Color(0xFFAAA1DD);
  static const robotFrameShade = Color(0xFF625381);
  static const robotScreenTop = Color(0xFF302744);
  static const robotScreenBottom = Color(0xFF14101F);
  static const robotPowerLight = Color(0xFFA99AE9);
  static const robotEyes = Color(0xFFD1C4FF);
  static const expressionSurface = Color(0xFF211D32);
  static const expressionBorder = Color(0xFF49405E);
  static const expressionSelected = Color(0xFFE2D8FF);
  static const expressionEyes = Color(0xFFBBAAF6);
  static const robotPreviewDarkTop = Color(0xFF312348);
  static const robotPreviewDarkBottom = Color(0xFF1B1928);
  static const robotPreviewLightTop = Color(0xFFF2ECFF);
  static const robotPreviewLightMiddle = Color(0xFFE4DDF8);
  static const previewLightBottom = Color(0xFFF8F6FF);
  static const homeHeroDarkTop = Color(0xFF342454);
  static const homeHeroDarkBottom = Color(0xFF181526);
  static const homeHeroLightTop = Color(0xFFE8DDFB);
}
