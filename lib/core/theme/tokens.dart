import 'dart:ui';

/// Design tokens for shared colors and sizes. Page-local surfaces may keep
/// their own constants; see DESIGN.md.
abstract final class SealColors {
  // Interactive emphasis is neutral. Brand colors belong to the logo only.
  static const accent = Color(0xFFFFFFFF);
  static const accentBright = accent;
  static const accentMuted = Color(0xFFC9C9C9);
  static const glassBorder = Color(0x40FFFFFF);
  static const settingsBackground = Color(0xFF0C1117);
  static const glassHover = Color(0x20FFFFFF);
  static const glassSelected = Color(0x30FFFFFF);

  static const background = Color(0xFF202020);
  static const backgroundDeep = Color(0xFF171717);
  static const surface = Color(0xFF252525);
  static const surfaceHigh = Color(0xFF303030);
  static const surfaceHover = Color(0xFF383838);
  static const card = Color(0xFF2D2D2D);

  static const textPrimary = Color(0xFFF2F4F8);
  static const textSecondary = Color(0xFFB4B8C2);

  /// 4.5:1 or better on [surfaceHigh], the lightest surface faint text sits on.
  static const textFaint = Color(0xFF989EAA);
  static const star = Color(0xFFE73D57);
  static const ratingStar = Color(0xFFFFD54A);
  static const success = Color(0xFF68C68B);
  static const divider = Color(0x1FFFFFFF);

  /// Semi-transparent bar behind player controls drawn over video.
  static const scrim = Color(0x99000000);

  /// Dark tint on frosted controls; text and outlines keep full contrast.
  static const glassTint = Color(0xA6191D23);
}

abstract final class SealSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const double stackedWidth = 500;
  static double browseInset(double width) => width < stackedWidth ? lg : xl;
}

abstract final class SealRadius {
  static const double sm = 4;
  static const double md = 8;
  static const double lg = 12;
  static const double menu = 14;
}

abstract final class SealMotion {
  static const fast = Duration(milliseconds: 120);
  static const section = Duration(milliseconds: 140);
  static const short = Duration(milliseconds: 160);
  static const exit = Duration(milliseconds: 180);
  static const normal = Duration(milliseconds: 200);
  static const emphasis = Duration(milliseconds: 220);
  static const crt = Duration(milliseconds: 320);
  static const refresh = Duration(milliseconds: 440);
  static const pulse = Duration(milliseconds: 1200);

  static const offsetSmall = 8.0;
  static const offsetMedium = 16.0;
  static const offsetLarge = 24.0;
}
