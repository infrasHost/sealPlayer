import 'package:fluent_ui/fluent_ui.dart';

import 'tokens.dart';

final _accent = AccentColor.swatch(const {
  'darkest': SealColors.accentMuted,
  'darker': SealColors.accentMuted,
  'dark': SealColors.accent,
  'normal': SealColors.accent,
  'light': SealColors.accentBright,
  'lighter': SealColors.accentBright,
  'lightest': SealColors.accentBright,
});

/// The app is dark only.
final sealTheme = FluentThemeData(
  brightness: Brightness.dark,
  fontFamily: 'MiSans',
  accentColor: _accent,
  scaffoldBackgroundColor: SealColors.background,
  micaBackgroundColor: SealColors.backgroundDeep,
  cardColor: SealColors.card,
  menuColor: SealColors.surfaceHigh,
);
