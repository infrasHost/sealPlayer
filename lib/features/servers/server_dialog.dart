// Frosted server dialog shell. Visual only: callers supply the fields and
// actions, so the existing Fluent inputs and their IME handling stay untouched.
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';

/// Dark, frosted modal with a hairline edge, a circular close button and a
/// scrolling body under a stable title/action frame.
///
/// [content] is placed in a vertical scroll view. Narrow windows shrink the
/// dialog instead of overflowing; pass a column of fields and do not wrap it
/// in another scroll view. [actions] are ordinary [Button] and [FilledButton]
/// widgets — filled ones are the white primary action, secondary ones get a
/// pill shape.
class ServerDialog extends StatelessWidget {
  const ServerDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.onClose,
    this.maxWidth = 520,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;

  /// Close button action. `null` disables the button, e.g. while busy; there
  /// is no fallback. The route's Escape handling is the caller's.
  final VoidCallback? onClose;

  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final typography = FluentTheme.of(context).typography;
    final size = MediaQuery.sizeOf(context);

    // ContentDialog starts with a full-size Align. Give it loose height so
    // the filter clips to the actual panel, not to the dialog route.
    return Center(
      child: SizedBox(
        width: math.min(maxWidth, size.width - 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: ContentDialog(
                  constraints: BoxConstraints(
                    maxWidth: math.min(maxWidth, size.width - 48),
                    maxHeight: math.max(240, size.height - 96),
                  ),
                  style: ContentDialogThemeData(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      22,
                      20,
                      22,
                      20,
                    ),
                    titlePadding: const EdgeInsetsDirectional.only(
                      bottom: SealSpace.md,
                    ),
                    bodyPadding: const EdgeInsetsDirectional.only(
                      bottom: SealSpace.lg,
                    ),
                    titleStyle: typography.subtitle?.copyWith(
                      color: SealColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    bodyStyle: typography.body?.copyWith(
                      color: SealColors.textPrimary,
                    ),
                    decoration: BoxDecoration(
                      // Thin frost only: text and warnings stay fully opaque.
                      color: SealColors.glassTint.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0x33FFFFFF)),
                      boxShadow: kElevationToShadow[8],
                    ),
                    actionsSpacing: SealSpace.sm,
                    actionsPadding: const EdgeInsetsDirectional.fromSTEB(
                      22,
                      SealSpace.md,
                      22,
                      20,
                    ),
                    actionsDecoration: const BoxDecoration(
                      color: Color(0x0AFFFFFF),
                      border: Border(
                        top: BorderSide(color: SealColors.divider),
                      ),
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(20),
                      ),
                    ),
                    actionThemeData: _actionTheme,
                  ),
                  title: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: SealSpace.sm,
                    children: [
                      Expanded(child: Text(title)),
                      _CloseButton(onPressed: onClose),
                    ],
                  ),
                  content: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.only(
                      end: SealSpace.xs,
                    ),
                    child: content,
                  ),
                  actions: actions,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// White primary button, dark ink, pill shape. Secondary buttons keep the
/// Fluent defaults. `onPressed: null` is the busy state.
final _actionTheme = ButtonThemeData(
  defaultButtonStyle: ButtonStyle(
    shape: const WidgetStatePropertyAll(StadiumBorder()),
  ),
  filledButtonStyle: ButtonStyle(
    padding: const WidgetStatePropertyAll(
      EdgeInsetsDirectional.symmetric(
        horizontal: SealSpace.lg,
        vertical: SealSpace.sm,
      ),
    ),
    shape: const WidgetStatePropertyAll(StadiumBorder()),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontWeight: FontWeight.w600),
    ),
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) => states.isDisabled
          ? const Color(0x2EFFFFFF)
          : states.isPressed
          ? const Color(0xFFCFD4DD)
          : states.isHovered
          ? const Color(0xFFE3E6EC)
          : SealColors.textPrimary,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.isDisabled ? const Color(0x99171717) : const Color(0xFF171717),
    ),
  ),
);

/// Pill background and state border for a real [TextBox] or [PasswordBox]:
///
/// ```dart
/// TextBox(
///   decoration: serverFieldDecoration,
///   foregroundDecoration: serverFieldForegroundDecoration,
/// );
/// ```
final serverFieldDecoration = WidgetStateProperty.resolveWith<BoxDecoration>(
  (states) => BoxDecoration(
    color: states.isDisabled
        ? const Color(0x0DFFFFFF)
        : const Color(0xFF26272B),
    borderRadius: BorderRadius.circular(999),
    border: Border.all(
      color: states.isFocused
          ? SealColors.accent
          : states.isHovered
          ? const Color(0x4DFFFFFF)
          : const Color(0x2EFFFFFF),
    ),
  ),
);

/// Suppresses the default underline; the pill border carries the focus.
const serverFieldForegroundDecoration = WidgetStatePropertyAll(
  BoxDecoration(border: Border()),
);

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context).close;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: HoverButton(
        onPressed: onPressed,
        builder: (context, states) => Semantics(
          button: true,
          enabled: onPressed != null,
          label: label,
          excludeSemantics: true,
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: states.isHovered && !states.isDisabled
                  ? const Color(0xFF8F3C3D)
                  : const Color(0x0FFFFFFF),
              border: Border.all(
                color: states.isFocused
                    ? SealColors.accent
                    : states.isHovered && !states.isDisabled
                    ? const Color(0x59FFB4B4)
                    : const Color(0x2EFFFFFF),
              ),
            ),
            child: Icon(
              FluentIcons.chrome_close,
              size: 12,
              color: states.isHovered && !states.isDisabled
                  ? SealColors.textPrimary
                  : states.isDisabled
                  ? SealColors.textFaint
                  : SealColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
