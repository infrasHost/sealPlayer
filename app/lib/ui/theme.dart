library;

import 'package:flutter/material.dart';

/// Dark palette constants. Widgets should read colours through
/// `context.seal` (a [SealPalette]) so the light theme can swap them; these
/// statics remain for the dark [SealPalette] and for `const` fallbacks.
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
  // WCAG AA: >= 4.5:1 on the lightest surface we put faint text on
  // (surfaceHigh #303030). The old #807B85 was only 3.20:1 there.
  static const textFaint = Color(0xFF9E98A6);
  static const star = Color(0xFFE73D57);
  static const success = Color(0xFF68C68B);
  static const warning = Color(0xFFF0B55F);
  static const divider = Color(0x1FFFFFFF);
}

/// Theme-dependent colour set, attached to [ThemeData] as an extension so a
/// widget can write `context.seal.textSecondary` and follow dark / light.
class SealPalette extends ThemeExtension<SealPalette> {
  const SealPalette({
    required this.brightness,
    required this.accent,
    required this.accentBright,
    required this.accentMuted,
    required this.background,
    required this.backgroundDeep,
    required this.surface,
    required this.surfaceHigh,
    required this.surfaceHover,
    required this.card,
    required this.textPrimary,
    required this.textSecondary,
    required this.textFaint,
    required this.star,
    required this.success,
    required this.warning,
    required this.divider,
  });

  static const dark = SealPalette(
    brightness: Brightness.dark,
    accent: SealColors.accent,
    accentBright: SealColors.accentBright,
    accentMuted: SealColors.accentMuted,
    background: SealColors.background,
    backgroundDeep: SealColors.backgroundDeep,
    surface: SealColors.surface,
    surfaceHigh: SealColors.surfaceHigh,
    surfaceHover: SealColors.surfaceHover,
    card: SealColors.card,
    textPrimary: SealColors.textPrimary,
    textSecondary: SealColors.textSecondary,
    textFaint: SealColors.textFaint,
    star: SealColors.star,
    success: SealColors.success,
    warning: SealColors.warning,
    divider: SealColors.divider,
  );

  /// Fluent-style light palette: layered greys with dark text.
  static const light = SealPalette(
    brightness: Brightness.light,
    accent: Color(0xFF7B55B5),
    accentBright: Color(0xFF9A78CC),
    accentMuted: Color(0xFFB9A3D6),
    background: Color(0xFFF3F3F3),
    backgroundDeep: Color(0xFFE9E9E9),
    surface: Color(0xFFFBFBFB),
    surfaceHigh: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFEBEBEB),
    card: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF1B1B1B),
    textSecondary: Color(0xFF5C5C5C),
    // WCAG AA: >= 4.5:1 on every light surface, including background
    // #F3F3F3 (the darkest one). The old #9A9A9A was only 2.54:1 there.
    textFaint: Color(0xFF6A6670),
    star: Color(0xFFD7314B),
    success: Color(0xFF2E9A5A),
    warning: Color(0xFFB57A14),
    divider: Color(0x1A000000),
  );

  final Brightness brightness;
  final Color accent;
  final Color accentBright;
  final Color accentMuted;
  final Color background;
  final Color backgroundDeep;
  final Color surface;
  final Color surfaceHigh;
  final Color surfaceHover;
  final Color card;
  final Color textPrimary;
  final Color textSecondary;
  final Color textFaint;
  final Color star;
  final Color success;
  final Color warning;
  final Color divider;

  bool get isDark => brightness == Brightness.dark;

  /// Text that sits on top of the accent colour (buttons, selected chips).
  ///
  /// All six accent presets are mid/light tints (relative luminance
  /// 0.29–0.43), so a near-black foreground clears WCAG AA on every one of
  /// them (5.9:1 – 8.4:1). White on the default accent is only 3.02:1 — the
  /// old implementation picked white in light mode and failed AA, while
  /// keeping the *same* accent on both sides of the process boundary.
  /// Choosing the foreground by luminance fixes contrast without forking the
  /// accent between the shell and the player.
  Color get onAccent => accent.computeLuminance() > 0.18
      ? const Color(0xFF171717)
      : Colors.white;

  /// Colour for keyboard focus rings; pair with [SealFocus] geometry.
  Color get focusRing => accentBright;

  SealPalette withAccent(Color value) => copyWith(accent: value);

  @override
  SealPalette copyWith({
    Brightness? brightness,
    Color? accent,
    Color? accentBright,
    Color? accentMuted,
    Color? background,
    Color? backgroundDeep,
    Color? surface,
    Color? surfaceHigh,
    Color? surfaceHover,
    Color? card,
    Color? textPrimary,
    Color? textSecondary,
    Color? textFaint,
    Color? star,
    Color? success,
    Color? warning,
    Color? divider,
  }) =>
      SealPalette(
        brightness: brightness ?? this.brightness,
        accent: accent ?? this.accent,
        accentBright: accentBright ?? this.accentBright,
        accentMuted: accentMuted ?? this.accentMuted,
        background: background ?? this.background,
        backgroundDeep: backgroundDeep ?? this.backgroundDeep,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        surfaceHover: surfaceHover ?? this.surfaceHover,
        card: card ?? this.card,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        textFaint: textFaint ?? this.textFaint,
        star: star ?? this.star,
        success: success ?? this.success,
        warning: warning ?? this.warning,
        divider: divider ?? this.divider,
      );

  @override
  SealPalette lerp(ThemeExtension<SealPalette>? other, double t) {
    if (other is! SealPalette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return SealPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      accent: mix(accent, other.accent),
      accentBright: mix(accentBright, other.accentBright),
      accentMuted: mix(accentMuted, other.accentMuted),
      background: mix(background, other.background),
      backgroundDeep: mix(backgroundDeep, other.backgroundDeep),
      surface: mix(surface, other.surface),
      surfaceHigh: mix(surfaceHigh, other.surfaceHigh),
      surfaceHover: mix(surfaceHover, other.surfaceHover),
      card: mix(card, other.card),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textFaint: mix(textFaint, other.textFaint),
      star: mix(star, other.star),
      success: mix(success, other.success),
      warning: mix(warning, other.warning),
      divider: mix(divider, other.divider),
    );
  }
}

extension SealThemeContext on BuildContext {
  /// The current theme's [SealPalette] (dark when the theme has none).
  SealPalette get seal =>
      Theme.of(this).extension<SealPalette>() ?? SealPalette.dark;
}

/// Typographic scale — the single source of truth for font sizes.
///
/// Values intentionally match the sizes that used to be scattered as literals
/// across `ui/` (99 occurrences, 17 distinct values). Tokenising them here
/// changes no rendering; it makes the hierarchy maintainable and lets the
/// player side map `FluTextStyle` onto the same semantic levels.
abstract final class SealType {
  static const double displayLarge = 38.0;
  static const double display = 34.0;
  static const double headline = 30.0;
  static const double compactTitle = 32.0;
  static const double headlineSmall = 28.0;
  static const double titleLarge = 26.0;
  static const double title = 24.0;
  static const double titleSmall = 23.0;
  static const double appBar = 20.0;
  static const double section = 18.0;
  static const double sectionCompact = 16.0;
  static const double button = 15.0;
  static const double bodyLarge = 14.0;
  static const double body = 13.0;
  static const double bodySmall = 12.5;
  static const double label = 12.0;
  static const double caption = 11.0;
  static const double micro = 10.0;

  static const FontWeight bold = FontWeight.w700;
  static const FontWeight semiBold = FontWeight.w600;
  static const FontWeight medium = FontWeight.w500;
}

/// Geometry for the shared keyboard focus ring.
abstract final class SealFocus {
  static const double width = 2.0;
  static const double inset = 2.0;
  static const double radius = 3.0;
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
  Brightness brightness = Brightness.dark,
}) {
  final dark = brightness == Brightness.dark;
  // The user's accent is used as-is on both themes so the shell and the
  // always-dark player stay in sync; contrast on filled surfaces is handled
  // by [SealPalette.onAccent] instead of forking the accent colour.
  final seal = (dark ? SealPalette.dark : SealPalette.light).withAccent(accent);
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
    surface: seal.surface,
  ).copyWith(
    primary: accent,
    secondary: seal.accentBright,
    surface: seal.surface,
    surfaceContainerHighest: seal.surfaceHigh,
    outline: seal.divider,
  );

  final base = ThemeData(
    colorScheme: scheme,
    brightness: brightness,
    useMaterial3: true,
    scaffoldBackgroundColor: seal.background,
    canvasColor: seal.background,
    dividerColor: seal.divider,
    fontFamily: 'Segoe UI Variable',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Segoe UI', 'sans-serif'],
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
    focusColor: seal.accent.withValues(alpha: 0.22),
    extensions: [seal],
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: seal.textPrimary,
      displayColor: seal.textPrimary,
    ),
    iconTheme: IconThemeData(color: seal.textPrimary),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: seal.textPrimary,
      titleTextStyle: TextStyle(
        color: seal.textPrimary,
        fontSize: SealType.appBar,
        fontWeight: SealType.semiBold,
      ),
    ),
    cardTheme: CardThemeData(
      color: seal.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: seal.surfaceHigh,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SealRadius.control),
        borderSide: BorderSide(color: seal.divider),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SealRadius.control),
        borderSide: BorderSide(color: seal.divider),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SealRadius.control),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
      labelStyle: TextStyle(color: seal.textSecondary),
      // Hint text is small; textFaint is tuned for AA on the *fill* colour,
      // but textSecondary gives a safer margin at 125%/150% scaling.
      hintStyle: TextStyle(color: seal.textSecondary),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: seal.onAccent,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
        textStyle: const TextStyle(
          fontSize: SealType.button,
          fontWeight: SealType.semiBold,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: seal.textPrimary,
        side: BorderSide(color: seal.divider),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: seal.surfaceHigh,
      selectedColor: accent,
      side: BorderSide(color: seal.divider),
      labelStyle: TextStyle(
        color: seal.textSecondary,
        fontSize: SealType.body,
      ),
      // Without this, M3 derives the selected label colour and the chip can
      // end up with low-contrast text on the accent fill.
      secondaryLabelStyle: TextStyle(
        color: seal.onAccent,
        fontSize: SealType.body,
        fontWeight: SealType.semiBold,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.chip),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: seal.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: seal.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.dialog),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: seal.surfaceHigh,
      contentTextStyle: TextStyle(color: seal.textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SealRadius.card),
      ),
    ),
  );
}
