import 'dart:ui';

/// Design tokens. Widgets use these instead of literal colors and sizes.
abstract final class SealColors {
  // Accent comes from the logo gradient (#7798FF to #6555D8).
  static const accent = Color(0xFF7798FF);
  static const accentBright = Color(0xFF9DB4FF);
  static const accentMuted = Color(0xFF5570C8);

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
  static const success = Color(0xFF68C68B);
  static const warning = Color(0xFFF0B55F);
  static const divider = Color(0x1FFFFFFF);

  /// Semi-transparent bar behind player controls drawn over video.
  static const scrim = Color(0x99000000);

  /// Dark tint on frosted controls; text and outlines keep full contrast.
  static const glassTint = Color(0xB4191D23);
}

abstract final class SealSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class SealRadius {
  static const double sm = 4;
  static const double md = 8;
  static const double lg = 12;
}
