import 'package:flutter/material.dart';

import 'package:vimo/core/theme/app_colors.dart';
import 'package:vimo/core/theme/app_typography.dart';

export 'package:vimo/core/theme/app_colors.dart';
export 'package:vimo/core/theme/app_typography.dart';

BoxDecoration clayDecoration({
  Color color = Colors.white,
  double radius = 26,
  bool elevated = true,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: VimoColors.line),
  boxShadow: elevated
      ? const [
          BoxShadow(
            color: Color(0x0B3F2F6F),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ]
      : const [],
);

ThemeData vimoTheme([Brightness brightness = Brightness.light]) {
  final p = brightness == Brightness.dark
      ? VimoPalette.dark
      : VimoPalette.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: VimoColors.teal,
        brightness: brightness,
      ).copyWith(
        primary: VimoColors.teal,
        onPrimary: Colors.white,
        primaryContainer: p.primarySoft,
        onPrimaryContainer: p.primaryBright,
        secondary: p.primaryBright,
        surface: p.surface,
        onSurface: p.ink,
        onSurfaceVariant: p.muted,
        outline: p.muted,
        outlineVariant: p.line,
        error: p.error,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    fontFamily: AppTypography.arabicFamily,
    fontFamilyFallback: AppTypography.fallbackFamilies,
    extensions: [p],
    visualDensity: VisualDensity.standard,
  );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(20),
    borderSide: BorderSide(color: p.line, width: 1.2),
  );
  return base.copyWith(
    primaryColor: VimoColors.teal,
    textTheme: AppTypography.apply(base.textTheme, p.ink),
    iconTheme: IconThemeData(color: p.primaryBright, size: 23),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.ink,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 72,
      titleTextStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.ink,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Color.lerp(p.surface, p.surfaceAlt, .65),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: BorderSide(color: p.primaryBright, width: 1.6),
      ),
      errorBorder: outline.copyWith(borderSide: BorderSide(color: p.error)),
      focusedErrorBorder: outline.copyWith(
        borderSide: BorderSide(color: p.error, width: 1.8),
      ),
      disabledBorder: outline.copyWith(
        borderSide: BorderSide(color: p.line.withValues(alpha: .5)),
      ),
      labelStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.muted,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.primaryBright,
        fontWeight: FontWeight.w700,
      ),
      hintStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.muted.withValues(alpha: .8),
        fontSize: 13,
      ),
      helperStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.muted,
        height: 1.5,
      ),
      errorStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.error,
        height: 1.5,
      ),
      errorMaxLines: 3,
      prefixIconColor: p.muted,
      suffixIconColor: p.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: VimoColors.teal,
        foregroundColor: Colors.white,
        disabledBackgroundColor: p.surfaceAlt,
        disabledForegroundColor: p.muted,
        minimumSize: const Size(48, 54),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(
          fontFamily: AppTypography.arabicFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primaryBright,
        minimumSize: const Size(48, 52),
        side: BorderSide(color: p.primaryBright.withValues(alpha: .24)),
        backgroundColor: p.primarySoft.withValues(alpha: .32),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        textStyle: const TextStyle(
          fontFamily: AppTypography.arabicFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.primaryBright,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(
          fontFamily: AppTypography.arabicFamily,
          fontFamilyFallback: AppTypography.fallbackFamilies,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: p.primaryBright,
        minimumSize: const Size(48, 48),
      ),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: p.line),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: p.surfaceAlt,
      selectedColor: p.primarySoft,
      checkmarkColor: p.primaryBright,
      side: BorderSide(color: p.line),
      labelStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.ink,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : p.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? VimoColors.teal : p.surfaceAlt,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : p.line,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.primarySoft,
      selectedIconTheme: IconThemeData(color: p.primaryBright),
      unselectedIconTheme: IconThemeData(color: p.muted),
      selectedLabelTextStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.primaryBright,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.muted,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: p.line,
      modalBarrierColor: const Color(0x990B0914),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.isDark
          ? const Color(0xFFECE7FF)
          : const Color(0xFF292338),
      contentTextStyle: TextStyle(
        fontFamily: AppTypography.arabicFamily,
        fontFamilyFallback: AppTypography.fallbackFamilies,
        color: p.isDark ? const Color(0xFF292338) : Colors.white,
        height: 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.primaryBright,
      linearTrackColor: p.primarySoft,
      circularTrackColor: p.primarySoft,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.primaryBright,
      selectionColor: p.primaryBright.withValues(alpha: .22),
      selectionHandleColor: p.primaryBright,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.primaryBright,
      textColor: p.ink,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 600),
    ),
  );
}
