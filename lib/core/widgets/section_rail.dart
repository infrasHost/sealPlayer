// A horizontal rail of fixed-height cards with edge arrows. Shared by every shelf.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../l10n/app_localizations.dart';
import '../router/window_chrome.dart';
import '../theme/tokens.dart';

/// When the edge arrows may show.
enum RailArrows {
  /// Whenever that side can still scroll.
  always,

  /// Only while the pointer or keyboard focus is in the rail.
  onHover,

  /// Never.
  none,
}

/// A horizontally scrolling row of fixed-height cards.
///
/// Arrows sit on the sides that can still move; they are keyboard reachable in
/// traversal order (back, items, forward). Vertical wheel events belong to the page.
class SectionRail extends StatefulWidget {
  const SectionRail({
    super.key,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    this.itemWidth,
    this.padding,
    this.separator = SealSpace.lg,
    this.arrows = RailArrows.always,
    this.scrollController,
  });

  /// The rail's full height, including [padding].
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double? itemWidth;
  final EdgeInsets? padding;
  final double separator;
  final RailArrows arrows;

  /// Optional controller, so the owner can reveal an offscreen card.
  final ScrollController? scrollController;

  @override
  State<SectionRail> createState() => _SectionRailState();
}

class _SectionRailState extends State<SectionRail> {
  final _ownScroll = ScrollController();
  ScrollController get _scroll => widget.scrollController ?? _ownScroll;

  /// Whether each side can still move; kept current by [_syncEdges].
  final _edges = ValueNotifier((back: false, forward: false));
  var _hovered = false;
  var _focused = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncEdges);
  }

  @override
  void didUpdateWidget(SectionRail old) {
    super.didUpdateWidget(old);
    if (old.scrollController != widget.scrollController) {
      (old.scrollController ?? _ownScroll).removeListener(_syncEdges);
      _scroll.addListener(_syncEdges);
    }
  }

  @override
  void dispose() {
    _edges.dispose();
    (widget.scrollController ?? _ownScroll).removeListener(_syncEdges);
    _ownScroll.dispose();
    super.dispose();
  }

  void _syncEdges() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    _edges.value = (
      back: position.pixels > position.minScrollExtent,
      forward: position.pixels < position.maxScrollExtent,
    );
  }

  /// One screen less a little, so the edge card stays in view.
  void _step(double direction) {
    final position = _scroll.position;
    final target = position.pixels + direction * position.viewportDimension * .9;
    final to = target.clamp(position.minScrollExtent, position.maxScrollExtent);
    // animateTo asserts on a zero-length animation, so jump instead of animating.
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount == 0) return SizedBox(height: widget.height);
    // Widths and item counts change after data arrives; re-check the edges once laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncEdges();
    });
    final width = widget.itemWidth;
    final gap = widget.separator;
    final inset = SealSpace.browseInset(MediaQuery.sizeOf(context).width);
    final padding = widget.padding ?? EdgeInsets.fromLTRB(inset, 0, inset, SealSpace.lg);
    // A mouse wheel only scrolls vertically, so let the row be dragged too.
    final list = ScrollConfiguration(
      behavior: ScrollConfiguration.of(
        context,
      ).copyWith(dragDevices: {...PointerDeviceKind.values}, pointerAxisModifiers: const {}, scrollbars: false),
      child: ListView.builder(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        scrollCacheExtent: const ScrollCacheExtent.viewport(1),
        itemExtent: width == null ? null : width + gap,
        padding: width == null ? padding : padding.copyWith(
          right: (padding.right - gap).clamp(0, double.infinity),
        ),
        itemCount: widget.itemCount,
        itemBuilder: (context, index) => Padding(
          padding: EdgeInsets.only(right: width == null && index == widget.itemCount - 1 ? 0 : gap),
          child: widget.itemBuilder(context, index),
        ),
      ),
    );
    if (widget.arrows == RailArrows.none) return SizedBox(height: widget.height, child: list);
    // Focus anywhere in the rail (a card, an arrow) keeps the arrows up, so the
    // keyboard can reach them; unavailable buttons drop out of the focus order.
    return SizedBox(
      height: widget.height,
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (value) => setState(() => _focused = value),
        // The arrows come before the cards for the keyboard, whichever way they paint.
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Stack(
              children: [
                FocusTraversalOrder(order: const NumericFocusOrder(1), child: list),
                ValueListenableBuilder(
                  valueListenable: _edges,
                  builder: (context, edges, _) {
                    final shown = widget.arrows == RailArrows.always || _hovered || _focused;
                    return Stack(
                      children: [
                        Positioned(
                          left: SealSpace.sm,
                          top: padding.top,
                          bottom: padding.bottom,
                          child: FocusTraversalOrder(
                            order: const NumericFocusOrder(0),
                            child: _arrow(back: true, show: shown, enabled: edges.back),
                          ),
                        ),
                        Positioned(
                          right: SealSpace.sm,
                          top: padding.top,
                          bottom: padding.bottom,
                          child: FocusTraversalOrder(
                            order: const NumericFocusOrder(2),
                            child: _arrow(back: false, show: shown, enabled: edges.forward),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _arrow({required bool back, required bool show, required bool enabled}) {
    final l10n = AppLocalizations.of(context);
    return IgnorePointer(
      ignoring: !show || !enabled,
      child: AnimatedOpacity(
        opacity: show && enabled ? 1 : 0,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 150),
        child: RailArrow(
          back: back,
          tooltip: back ? l10n.rowScrollBack : l10n.rowScrollForward,
          onPressed: () => _step(back ? -1 : 1),
          // Transparent is fine: the press of Tab just made it visible.
          focusable: enabled,
        ),
      ),
    );
  }
}

class RailArrow extends StatelessWidget {
  const RailArrow({
    super.key,
    required this.back,
    required this.tooltip,
    required this.onPressed,
    this.focusable = true,
  });

  final bool back;
  final String tooltip;
  final VoidCallback onPressed;
  final bool focusable;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox.square(
      dimension: 48,
      child: WindowGlass(
        radius: 24,
        child: FocusTheme.merge(
          data: const FocusThemeData(
            borderRadius: BorderRadius.all(Radius.circular(24)),
            renderOutside: false,
          ),
          child: Tooltip(
            message: tooltip,
            child: IconButton(
              icon: Icon(back ? FluentIcons.chevron_left : FluentIcons.chevron_right, size: 24),
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.all(12)),
                shape: WidgetStatePropertyAll(CircleBorder()),
              ),
              onPressed: onPressed,
              focusable: focusable,
            ),
          ),
        ),
      ),
    ),
  );
}
