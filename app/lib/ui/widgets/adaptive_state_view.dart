library;

import 'package:flutter/material.dart';

import '../theme.dart';

/// A single, reusable empty / error state.
///
/// Replaces the previous mix of bare `Text(l10n.noContent)` and
/// `'${l10n.loadingFailed}: $error'` string dumps. Raw exception text is
/// never shown by default: it lives behind an expandable [details] section
/// so the user sees one plain sentence plus a way forward.
///
/// All copy is supplied by the caller (usually from `AppLocalizations`) so
/// this widget stays free of hard-coded strings.
class AdaptiveStateView extends StatefulWidget {
  const AdaptiveStateView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.details,
    this.detailsLabel,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Raw technical text (e.g. the exception) shown only when expanded.
  final String? details;

  /// Label for the disclosure control; required when [details] is set.
  final String? detailsLabel;
  final bool compact;

  @override
  State<AdaptiveStateView> createState() => _AdaptiveStateViewState();
}

class _AdaptiveStateViewState extends State<AdaptiveStateView> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final seal = context.seal;
    final showDetails = widget.details != null &&
        widget.details!.trim().isNotEmpty &&
        widget.detailsLabel != null;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: SealSpace.xl,
          vertical: widget.compact ? SealSpace.lg : SealSpace.xxxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.icon,
              size: widget.compact ? 32 : 46,
              color: seal.textFaint,
            ),
            SizedBox(height: widget.compact ? SealSpace.md : SealSpace.lg),
            Text(
              widget.title,
              style: TextStyle(
                color: seal.textPrimary,
                fontSize: SealType.sectionCompact,
                fontWeight: SealType.semiBold,
              ),
              textAlign: TextAlign.center,
            ),
            if (widget.message != null) ...[
              const SizedBox(height: SealSpace.sm),
              Text(
                widget.message!,
                style: TextStyle(
                  color: seal.textSecondary,
                  fontSize: SealType.body,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (widget.actionLabel != null && widget.onAction != null) ...[
              const SizedBox(height: SealSpace.xl),
              FilledButton(
                onPressed: widget.onAction,
                child: Text(widget.actionLabel!),
              ),
            ],
            if (showDetails) ...[
              const SizedBox(height: SealSpace.md),
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(widget.detailsLabel!),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _expanded
                    ? Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(top: SealSpace.sm),
                        padding: const EdgeInsets.all(SealSpace.md),
                        decoration: BoxDecoration(
                          color: seal.surfaceHigh,
                          borderRadius:
                              BorderRadius.circular(SealRadius.card),
                        ),
                        child: SelectableText(
                          widget.details!,
                          style: TextStyle(
                            color: seal.textSecondary,
                            fontSize: SealType.caption,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Static skeleton placeholder for poster grids / detail loading.
///
/// Uses one short fade-in (a purposeful state transition) instead of an
/// infinite shimmer loop, which would be decorative motion with no new
/// information. Motion is intentionally minimal here.
class MediaGridSkeleton extends StatelessWidget {
  const MediaGridSkeleton({super.key, this.itemCount = 10});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final blockColor = context.seal.surfaceHigh;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(
          horizontal: SealSpace.xl,
          vertical: SealSpace.lg,
        ),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 160,
          mainAxisSpacing: SealSpace.md,
          crossAxisSpacing: SealSpace.md,
          childAspectRatio: 2 / 3,
        ),
        itemCount: itemCount,
        itemBuilder: (_, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _SkeletonBlock(color: blockColor),
            ),
            const SizedBox(height: SealSpace.sm),
            _SkeletonBlock(color: blockColor, height: 12),
            const SizedBox(height: SealSpace.xs),
            _SkeletonBlock(
              color: blockColor,
              height: 10,
              width: 64,
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    required this.color,
    this.height,
    this.width = double.infinity,
  });

  final Color color;
  final double? height;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(SealRadius.card),
        ),
      );
}
