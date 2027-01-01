import 'package:fluent_ui/fluent_ui.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show EmptyView;
import 'seerr_models.dart';

export 'seerr_posters.dart' show SeerrImage, SeerrRail;

abstract final class SeerrColors {
  static const info = Color(0xFF6CA9FF);
  static const warn = Color(0xFFF0B84D);
  static const danger = Color(0xFFEF6B6B);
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
  String detailLabel(AppLocalizations l) => switch (this) {
    SeerrStatus.unknown => l.seerrDetailUnavailable,
    SeerrStatus.pending => l.seerrDetailRequested,
    SeerrStatus.partial => l.seerrDetailPartial,
    _ => label(l),
  };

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
    SeerrStatus.unknown => SealColors.textFaint,
    SeerrStatus.pending || SeerrStatus.partial => SeerrColors.warn,
    SeerrStatus.processing => SeerrColors.info,
    SeerrStatus.available => SealColors.success,
    SeerrStatus.failed || SeerrStatus.declined => SeerrColors.danger,
  };
}

String seerrReleaseLabel(AppLocalizations l, String status) => switch (status) {
  'Released' => l.seerrDetailReleased,
  'Returning Series' => l.seerrDetailReturning,
  'Ended' => l.seerrDetailEnded,
  'Canceled' || 'Cancelled' => l.seerrDetailCanceled,
  'Planned' => l.seerrDetailPlanned,
  'In Production' => l.seerrDetailInProduction,
  'Post Production' => l.seerrDetailPostProduction,
  'Pilot' => l.seerrDetailPilot,
  'Rumored' => l.seerrDetailRumored,
  _ => status,
};

String seerrJobLabel(AppLocalizations l, String job) => switch (job) {
  'Creator' => l.seerrDetailCreator,
  'Director' => l.director,
  'Writer' => l.writer,
  'Screenplay' => l.seerrDetailScreenplay,
  'Story' => l.seerrDetailStory,
  'Producer' => l.producer,
  'Executive Producer' => l.seerrDetailExecutiveProducer,
  'Co-Producer' => l.seerrDetailCoProducer,
  'Editor' => l.seerrDetailEditor,
  _ => job,
};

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
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (icon case final symbol?) Icon(symbol, size: 14),
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
    if (primary) return FilledButton(onPressed: onPressed, child: child);
    return Button(
      style: color == null
          ? null
          : ButtonStyle(
              foregroundColor: WidgetStatePropertyAll(color),
              shape: WidgetStatePropertyAll(
                StadiumBorder(side: BorderSide(color: color!)),
              ),
            ),
      onPressed: onPressed,
      child: child,
    );
  }
}

/// Reveal the tabs and filters together. The scroll view owns the clearance
/// for the floating toolbar, so aligning an individual filter would hide it.
void seerrScrollToStart(BuildContext context) {
  final position = Scrollable.of(context, axis: Axis.vertical).position;
  final top = position.minScrollExtent;
  if (position.pixels == top) return;
  if (MediaQuery.disableAnimationsOf(context)) {
    position.jumpTo(top);
  } else {
    position.animateTo(
      top,
      duration: SealMotion.normal,
      curve: Curves.easeOutCubic,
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
      child: SizedBox.square(
        dimension: 36,
        child: WindowGlass(
          radius: 18,
          child: FocusTheme.merge(
            data: const FocusThemeData(
              borderRadius: BorderRadius.all(Radius.circular(18)),
              renderOutside: false,
            ),
            child: IconButton(
              key: ValueKey('seerrPage:$delta'),
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
                shape: WidgetStatePropertyAll(CircleBorder()),
              ),
              onPressed: enabled ? () => onPage(page + delta) : null,
              icon: Icon(icon, semanticLabel: hint, size: 13),
            ),
          ),
        ),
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
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: SealSpace.md,
        children: [
          EmptyView(
            message: title,
            icon:
                icon ??
                (onRetry == null
                    ? FluentIcons.compass_n_w
                    : FluentIcons.plug_disconnected),
          ),
          if (description != null)
            Text(
              description!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: SealColors.textSecondary),
            ),
          if (onRetry != null)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: SealSpace.sm,
              runSpacing: SealSpace.sm,
              children: [
                ?action,
                FilledButton(
                  onPressed: onRetry,
                  child: Text(AppLocalizations.of(context).retry),
                ),
              ],
            )
          else
            ?action,
        ],
      ),
    ),
  );
}

class SeerrRetry extends StatelessWidget {
  const SeerrRetry(this.onRetry, {super.key, this.message});
  final VoidCallback onRetry;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return InfoBar.warning(
      title: Text(message ?? l.seerrLoadFailed),
      isLong: true,
      action: Button(onPressed: onRetry, child: Text(l.retry)),
    );
  }
}
