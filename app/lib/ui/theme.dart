library;

import 'package:flutter/material.dart';

abstract final class SealColors {
  static const accent = Color(0xFFA984D6);
  static const accentBright = Color(0xFFC4A5E8);
  static const accentMuted = Color(0xFF6F568C);

  static const background = Color(0xFF202020);
  static const backgroundDeep = Color(0xFF171717);
  static const surface = Color(0xFF252525);
  static const surfaceHigh = Color(0xFF303030);
  static const surfaceHover = Color(0xFF383838);
  static const card = Color(0xFF2D2D2D);

  static const textPrimary = Color(0xFFF4F2F6);
  static const textSecondary = Color(0xFFB8B4BC);
  static const textFaint = Color(0xFF807B85);
  static const star = Color(0xFFE73D57);
  static const success = Color(0xFF68C68B);
  static const warning = Color(0xFFF0B55F);
  static const divider = Color(0x1FFFFFFF);
}

abstract final class SealSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;
}

abstract final class SealRadius {
  static const control = 5.0;
  static const card = 7.0;
  static const poster = 7.0;
  static const dialog = 20.0;
  static const chip = 6.0;
}

abstract final class SealLayout {
  static const titleBarHeight = 56.0;
  static const sidebarWidth = 292.0;
  static const collapsedSidebarWidth = 76.0;
  static const collapseBreakpoint = 1120.0;
  static const contentMaxWidth = 1680.0;
}

ThemeData buildSealTheme({
  Color accent = SealColors.accent,
  bool compact = false,
}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    surface: SealColors.surface,
  ).copyWith(
    primary: accent,
    secondary: SealColors.accentBright,
    surface: SealColors.surface,
    surfaceContainerHighest: SealColors.surfaceHigh,
    outline: SealColors.divider,
  );

  final base = ThemeData(
    colorScheme: scheme,
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: SealColors.background,
    canvasColor: SealColors.background,
    dividerColor: SealColors.divider,
    fontFamily: 'Segoe UI Variable',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Segoe UI', 'sans-serif'],
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: SealColors.textPrimary,
      displayColor: SealColors.textPrimary,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: SealColors.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: SealColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SealColors.surfaceHigh,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SealRadius.control),
        borderSide: const BorderSide(color: SealColors.divider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SealRadius.control),
        borderSide: const BorderSide(color: SealColors.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SealRadius.control),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
      labelStyle: const TextStyle(color: SealColors.textSecondary),
      hintStyle: const TextStyle(color: SealColors.textFaint),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: SealColors.backgroundDeep,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SealColors.textPrimary,
        side: const BorderSide(color: SealColors.divider),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: SealColors.surfaceHigh,
      selectedColor: accent,
      side: const BorderSide(color: SealColors.divider),
      labelStyle:
          const TextStyle(color: SealColors.textSecondary, fontSize: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.chip),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: SealColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: SealColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.dialog),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: SealColors.surfaceHigh,
      contentTextStyle: const TextStyle(color: SealColors.textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
    ),
  );
}
