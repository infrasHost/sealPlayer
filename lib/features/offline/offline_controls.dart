import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';

const offlineCard = Color(0xFF151A21);
const offlineLine = Color(0xFF30353D);
const offlineDanger = Color(0xFFF06D6D);
const offlinePending = Color(0xFFF2B857);

// Keep the app's button states, with tighter sizing and straight alignment
// edges for the download cards and dialogs.
ButtonStyle offlineButtonStyle({
  bool primary = false,
  double fontSize = 12,
  double horizontal = 11,
  double vertical = 6,
  double radius = 8,
}) {
  final base = primary
      ? sealButtons.filledButtonStyle!
      : sealButtons.defaultButtonStyle!;
  return ButtonStyle(
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: primary
            ? BorderSide.none
            : const BorderSide(color: Color(0x38FFFFFF)),
      ),
    ),
    foregroundColor:
        base.foregroundColor ??
        WidgetStateProperty.resolveWith(
          (s) => s.isDisabled ? SealColors.textFaint : SealColors.textPrimary,
        ),
    backgroundColor: base.backgroundColor,
    textStyle: WidgetStatePropertyAll(
      TextStyle(
        fontSize: fontSize,
        height: 1.45,
        fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
      ),
    ),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
    ),
  );
}

class OfflineIconButton extends StatelessWidget {
  const OfflineIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: HoverButton(
      onPressed: onPressed,
      builder: (context, states) {
        final hot =
            !states.isDisabled && (states.isPressed || states.isHovered);
        return Semantics(
          label: label,
          button: true,
          enabled: onPressed != null,
          excludeSemantics: true,
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: !hot
                  ? null
                  : danger
                  ? const Color(0x2EF06D6D)
                  : SealColors.glassHover,
              borderRadius: BorderRadius.circular(7),
              border: states.isFocused
                  ? Border.all(color: SealColors.accent)
                  : null,
            ),
            child: Icon(
              icon,
              size: icon == FluentIcons.chrome_close ? 11 : 14,
              color: states.isDisabled
                  ? SealColors.textFaint
                  : !hot
                  ? SealColors.textSecondary
                  : danger
                  ? offlineDanger
                  : SealColors.textPrimary,
            ),
          ),
        );
      },
    ),
  );
}

class OfflineBadge extends StatelessWidget {
  const OfflineBadge(
    this.label, {
    super.key,
    this.color = SealColors.textSecondary,
    this.dot = false,
  });
  final String label;
  final Color color;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final neutral = color == SealColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: neutral ? const Color(0x0DFFFFFF) : color.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: neutral ? offlineLine : color.withValues(alpha: .32),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          if (dot)
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<T?> showOfflineDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showDialog<T>(
  context: context,
  barrierColor: const Color(0xAD080B0F),
  // Fluent's default transition still scales the dialog after it settles.
  transitionBuilder: (_, animation, _, child) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
    child: child,
  ),
  builder: (dialog) => BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
    child: builder(dialog),
  ),
);

final _actions = ButtonThemeData(
  defaultButtonStyle: offlineButtonStyle(
    fontSize: 13,
    horizontal: 14,
    vertical: 8,
  ),
  filledButtonStyle: offlineButtonStyle(
    primary: true,
    fontSize: 13,
    horizontal: 16,
    vertical: 9,
  ),
);

class OfflineDialog extends StatelessWidget {
  const OfflineDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    required this.onClose,
    this.notice,
    this.maxWidth = 480,
  });
  final String title;
  final Widget content;
  final List<Widget> actions;
  final VoidCallback? onClose;
  final Widget? notice;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.all(18),
      width: maxWidth,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: offlineCard,
        border: Border.all(color: const Color(0x33FFFFFF)),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0xA6000000),
            offset: Offset(0, 22),
            blurRadius: 54,
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          color: SealColors.textPrimary,
          fontSize: 13,
          height: 1.45,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 13,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                OfflineIconButton(
                  icon: FluentIcons.chrome_close,
                  label: AppLocalizations.of(context).close,
                  onPressed: onClose,
                ),
              ],
            ),
            Flexible(
              child: LayoutBuilder(
                builder: (_, bounds) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 13,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        primary: false,
                        child: content,
                      ),
                    ),
                    if (notice != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: bounds.maxHeight * .4,
                        ),
                        child: SingleChildScrollView(
                          primary: false,
                          child: notice,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ButtonTheme(
              data: _actions,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
