/// Shared desktop-friendly horizontal scrolling with adaptive edge controls.
library;

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

typedef HorizontalScrollBuilder = Widget Function(
  BuildContext context,
  ScrollController controller,
);

/// Wraps a horizontal scrollable with mouse dragging and page-sized edge
/// controls. Controls are removed when the content fits or their direction has
/// reached an edge.
class AdaptiveHorizontalScroller extends StatefulWidget {
  const AdaptiveHorizontalScroller({
    super.key,
    required this.builder,
    this.controller,
    this.compactControls = false,
    this.pageFraction = .85,
  }) : assert(pageFraction > 0 && pageFraction <= 1);

  final HorizontalScrollBuilder builder;
  final ScrollController? controller;
  final bool compactControls;
  final double pageFraction;

  @override
  State<AdaptiveHorizontalScroller> createState() =>
      _AdaptiveHorizontalScrollerState();
}

class _AdaptiveHorizontalScrollerState
    extends State<AdaptiveHorizontalScroller> {
  late ScrollController _controller;
  late bool _ownsController;
  bool _canScrollBack = false;
  bool _canScrollForward = false;
  bool _updateScheduled = false;

  @override
  void initState() {
    super.initState();
    _attachController(widget.controller);
    _scheduleAvailabilityUpdate();
  }

  @override
  void didUpdateWidget(covariant AdaptiveHorizontalScroller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detachController();
      _attachController(widget.controller);
    }
    _scheduleAvailabilityUpdate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleAvailabilityUpdate();
  }

  @override
  void dispose() {
    _detachController();
    super.dispose();
  }

  void _attachController(ScrollController? external) {
    _ownsController = external == null;
    _controller = external ?? ScrollController();
    _controller.addListener(_updateAvailability);
  }

  void _detachController() {
    _controller.removeListener(_updateAvailability);
    if (_ownsController) _controller.dispose();
  }

  void _scheduleAvailabilityUpdate() {
    if (_updateScheduled) return;
    _updateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateScheduled = false;
      _updateAvailability();
    });
  }

  void _updateAvailability() {
    if (!mounted) return;
    var canScrollBack = false;
    var canScrollForward = false;
    if (_controller.hasClients) {
      final position = _controller.position;
      if (position.hasContentDimensions) {
        const tolerance = .5;
        canScrollBack = position.pixels > position.minScrollExtent + tolerance;
        canScrollForward =
            position.pixels < position.maxScrollExtent - tolerance;
      }
    }
    if (canScrollBack == _canScrollBack &&
        canScrollForward == _canScrollForward) {
      return;
    }
    setState(() {
      _canScrollBack = canScrollBack;
      _canScrollForward = canScrollForward;
    });
  }

  Future<void> _scrollPage({required bool forward}) async {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final direction = forward ? 1.0 : -1.0;
    final distance = math.max(
      120.0,
      position.viewportDimension * widget.pageFraction,
    );
    final target = (position.pixels + direction * distance)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() < .5) return;
    await _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
    _updateAvailability();
  }

  @override
  Widget build(BuildContext context) {
    _scheduleAvailabilityUpdate();
    return LayoutBuilder(
      builder: (context, constraints) {
        _scheduleAvailabilityUpdate();
        return Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                _scheduleAvailabilityUpdate();
                return false;
              },
              child: ScrollConfiguration(
                behavior: const _MouseDragScrollBehavior(),
                child: Builder(
                  builder: (scrollContext) =>
                      widget.builder(scrollContext, _controller),
                ),
              ),
            ),
            _EdgeScrollControl(
              visible: _canScrollBack,
              leading: true,
              compact: widget.compactControls,
              tooltip: AppLocalizations.of(context).scrollLeft,
              onPressed: () => _scrollPage(forward: false),
            ),
            _EdgeScrollControl(
              visible: _canScrollForward,
              leading: false,
              compact: widget.compactControls,
              tooltip: AppLocalizations.of(context).scrollRight,
              onPressed: () => _scrollPage(forward: true),
            ),
          ],
        );
      },
    );
  }
}

class _MouseDragScrollBehavior extends MaterialScrollBehavior {
  const _MouseDragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        ...super.dragDevices,
        PointerDeviceKind.mouse,
      };
}

class _EdgeScrollControl extends StatelessWidget {
  const _EdgeScrollControl({
    required this.visible,
    required this.leading,
    required this.compact,
    required this.tooltip,
    required this.onPressed,
  });

  final bool visible;
  final bool leading;
  final bool compact;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final buttonSize = compact ? 32.0 : 40.0;
    final edgeWidth = compact ? 48.0 : 66.0;
    final inset = compact ? 4.0 : 8.0;
    return Positioned(
      top: 0,
      bottom: 0,
      left: leading ? 0 : null,
      right: leading ? null : 0,
      width: edgeWidth,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 140),
        reverseDuration: const Duration(milliseconds: 100),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeOutCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: .92, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: visible
            ? Stack(
                key: ValueKey(leading ? 'back-visible' : 'forward-visible'),
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(
                            leading ? -1 : 1,
                            0,
                          ),
                          end: Alignment(
                            leading ? 1 : -1,
                            0,
                          ),
                          colors: [
                            context.seal.background.withValues(alpha: .86),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment:
                        leading ? Alignment.centerLeft : Alignment.centerRight,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: leading ? inset : 0,
                        right: leading ? 0 : inset,
                      ),
                      child: Tooltip(
                        message: tooltip,
                        child: Material(
                          color: const Color(0xE82A282D),
                          elevation: 6,
                          shadowColor: Colors.black54,
                          shape: CircleBorder(
                            side: BorderSide(color: context.seal.divider),
                          ),
                          child: SizedBox.square(
                            dimension: buttonSize,
                            child: IconButton(
                              key: ValueKey(
                                leading
                                    ? 'horizontal-scroll-back'
                                    : 'horizontal-scroll-forward',
                              ),
                              onPressed: onPressed,
                              style: IconButton.styleFrom(
                                minimumSize: Size.square(buttonSize),
                                maximumSize: Size.square(buttonSize),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              padding: EdgeInsets.zero,
                              iconSize: compact ? 18 : 22,
                              color: context.seal.textPrimary,
                              icon: Icon(
                                leading
                                    ? Icons.chevron_left_rounded
                                    : Icons.chevron_right_rounded,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : SizedBox.shrink(
                key: ValueKey(leading ? 'back-hidden' : 'forward-hidden'),
              ),
      ),
    );
  }
}
