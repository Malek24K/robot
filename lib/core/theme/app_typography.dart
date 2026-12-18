import 'package:flutter/material.dart';
import 'package:vimo/core/constants/app_fonts.dart';

/// Local font assets only: Arabic glyphs never depend on a network fetch.
abstract final class AppTypography {
  static const arabicFamily = AppFonts.arabic;
  static const latinFamily = AppFonts.latin;
  static const fallbackFamilies = AppFonts.fallback;

  static const title = TextStyle(
    fontSize: 24,
    height: 1.5,
    fontWeight: FontWeight.w800,
  );
  static const section = TextStyle(
    fontSize: 20,
    height: 1.5,
    fontWeight: FontWeight.w700,
  );
  static const body = TextStyle(fontSize: 14, height: 1.7);
  static const caption = TextStyle(fontSize: 12, height: 1.6);

  static TextTheme apply(TextTheme base, Color foreground) => base.apply(
    fontFamily: arabicFamily,
    fontFamilyFallback: fallbackFamilies,
    bodyColor: foreground,
    displayColor: foreground,
  );
}
