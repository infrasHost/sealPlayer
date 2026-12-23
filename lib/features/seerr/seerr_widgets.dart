import 'package:fluent_ui/fluent_ui.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../offline/offline_controls.dart';
import 'seerr_models.dart';

export 'seerr_posters.dart' show SeerrImage, SeerrRail;

abstract final class SeerrColors {
  static const card = Color(0xFF1D222B);
  static const card2 = Color(0xFF151A21);
  static const surface = Color(0xFF252B36);
  static const hairline = Color(0x1CFFFFFF);
  static const faint = Color(0xFF8D94A2);
  static const info = Color(0xFF6CA9FF);
  static const warn = Color(0xFFF0B84D);
  static const danger = Color(0xFFEF6B6B);
  static const purple = Color(0xFF9B7BFF);
  static const purpleSoft = Color(0x2E9B7BFF);
  static const purpleBorder = Color(0x6B9B7BFF);
}

class SeerrTag extends StatelessWidget {
  const SeerrTag(this.label, {super.key, this.color});
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color?.withValues(alpha: .18) ?? SealColors.glassHover,
      borderRadius: BorderRadius.circular(30),
      border: Border.all(
        color: color?.withValues(alpha: .42) ?? SealColors.glassBorder,
      ),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 11,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: color == null
            ? SealColors.textPrimary
            : Color.lerp(color, SealColors.accent, .56),
      ),
    ),
  );
}

extension SeerrStatusDisplay on SeerrStatus {
  String label(AppLocalizations l) => switch (this) {
    SeerrStatus.unknown => l.seerrDetailNotRequested,
    SeerrStatus.pending => l.seerrPending,
    SeerrStatus.processing => l.seerrProcessing,
    SeerrStatus.partial => l.seerrPartial,
    SeerrStatus.available => l.seerrAvailable,
    SeerrStatus.failed => l.seerrFailed,
    SeerrStatus.declined => l.seerrDeclined,
  };

  Color get color => switch (this) {
    SeerrStatus.unknown => SeerrColors.faint,
    SeerrStatus.pending || SeerrStatus.partial => SeerrColors.warn,
    SeerrStatus.processing => SeerrColors.info,
    SeerrStatus.available => SealColors.success,
    SeerrStatus.failed || SeerrStatus.declined => SeerrColors.danger,
  };
}

class SeerrStatusBadge extends StatelessWidget {
  const SeerrStatusBadge(this.status, {super.key});
  final SeerrStatus status;

  @override
  Widget build(BuildContext context) =>
      SeerrTag(status.label(AppLocalizations.of(context)), color: status.color);
}

class SeerrButton extends StatelessWidget {
  const SeerrButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.color,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color;
    final style = offlineButtonStyle(
      primary: primary,
      horizontal: primary ? 14 : 11,
      vertical: primary ? 8 : 6,
    );
    return Button(
      style: tint == null || primary
          ? style
          : style.copyWith(
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(color: tint.withValues(alpha: .42)),
                ),
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (s) => tint.withValues(
                  alpha: s.isDisabled
                      ? .05
                      : s.isPressed
                      ? .34
                      : s.isHovered
                      ? .28
                      : .18,
                ),
              ),
              foregroundColor: WidgetStatePropertyAll(
                onPressed == null
                    ? SeerrColors.faint
                    : Color.lerp(tint, SealColors.accent, .62),
              ),
            ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (icon case final symbol?) Icon(symbol, size: 13),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

class SeerrPager extends StatelessWidget {
  const SeerrPager({
    super.key,
    required this.page,
    required this.totalPages,
    required this.onPage,
  });
  final int page, totalPages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (totalPages < 2 && page == 1) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    Widget step(int delta, String hint, IconData icon, bool enabled) => Tooltip(
      message: hint,
      child: Button(
        key: ValueKey('seerrPage:$delta'),
        style: offlineButtonStyle(horizontal: 12, vertical: 9, radius: 22),
        onPressed: enabled ? () => onPage(page + delta) : null,
        child: Icon(icon, semanticLabel: hint, size: 13),
      ),
    );
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        step(-1, l.seerrBackPage, FluentIcons.chevron_left, page > 1),
        Text(
          '$page / $totalPages',
          style: const TextStyle(fontSize: 13, color: SealColors.textSecondary),
        ),
        step(1, l.seerrNextPage, FluentIcons.chevron_right, page < totalPages),
      ],
    );
  }
}

class SeerrMessage extends StatelessWidget {
  const SeerrMessage({
    super.key,
    required this.title,
    this.description,
    this.icon,
    this.onRetry,
    this.action,
  });
  final String title;
  final String? description;
  final IconData? icon;
  final VoidCallback? onRetry;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      constraints: const BoxConstraints(maxWidth: 440),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: const Color(0xC7191D23),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x38FFFFFF)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: SeerrColors.purpleSoft,
              border: Border.all(color: SeerrColors.purpleBorder),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              icon ??
                  (onRetry == null
                      ? FluentIcons.compass_n_w
                      : FluentIcons.warning),
              size: 25,
              color: const Color(0xFFD9CCFF),
            ),
          ),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: SealColors.textPrimary,
            ),
          ),
          if (description != null)
            Text(
              description!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: SealColors.textSecondary,
              ),
            ),
          ?action,
          if (onRetry != null)
            SeerrButton(
              label: AppLocalizations.of(context).retry,
              icon: FluentIcons.refresh,
              primary: true,
              onPressed: onRetry,
            ),
        ],
      ),
    ),
  );
}
