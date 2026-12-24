import 'package:fluent_ui/fluent_ui.dart';

import 'tokens.dart';

class SealScrollBehavior extends FluentScrollBehavior {
  const SealScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (axisDirectionToAxis(details.direction) == Axis.horizontal ||
        getPlatform(context) != TargetPlatform.windows) {
      return super.buildScrollbar(context, child, details);
    }
    return Scrollbar(
      controller: details.controller,
      thumbVisibility: false,
      child: child,
    );
  }
}

final _accent = AccentColor.swatch(const {
  'darkest': SealColors.accentMuted,
  'darker': SealColors.accentMuted,
  'dark': SealColors.accent,
  'normal': SealColors.accent,
  'light': SealColors.accentBright,
  'lighter': SealColors.accentBright,
  'lightest': SealColors.accentBright,
});

final sealButtons = ButtonThemeData(
  defaultButtonStyle: ButtonStyle(
    shape: const WidgetStatePropertyAll(
      StadiumBorder(side: BorderSide(color: SealColors.glassBorder)),
    ),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => Color.alphaBlend(
        s.isPressed
            ? SealColors.glassSelected
            : s.isHovered
            ? SealColors.glassHover
            : Colors.transparent,
        SealColors.glassTint,
      ),
    ),
  ),
  filledButtonStyle: ButtonStyle(
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    padding: const WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (s) =>
          s.isDisabled ? SealColors.textSecondary : SealColors.backgroundDeep,
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (s) => s.isDisabled
          ? SealColors.glassTint
          : s.isPressed
          ? SealColors.accentMuted
          : s.isHovered
          ? SealColors.accent
          : SealColors.textPrimary,
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontWeight: FontWeight.w600),
    ),
  ),
);

/// The app is dark only.
final sealTheme = FluentThemeData(
  brightness: Brightness.dark,
  fontFamily: 'MiSans',
  buttonTheme: sealButtons,
  focusTheme: const FocusThemeData(
    borderRadius: BorderRadius.all(Radius.circular(999)),
    primaryBorder: BorderSide(width: 2, color: Colors.white),
    secondaryBorder: BorderSide.none,
  ),
  accentColor: _accent,
  selectionColor: SealColors.glassSelected,
  scaffoldBackgroundColor: SealColors.background,
  micaBackgroundColor: SealColors.backgroundDeep,
  cardColor: SealColors.card,
  menuColor: SealColors.surfaceHigh,
);
