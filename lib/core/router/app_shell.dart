import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/home/home_page.dart';
import '../l10n/app_localizations.dart';
import '../storage/pref.dart';
import 'router.dart';

/// Pane width the user dragged to, in logical pixels.
final prefNavWidth = Pref<double>('nav.width', 320);

/// Whether the user collapsed the pane to its icon rail.
final prefNavCollapsed = Pref<bool>('nav.collapsed', false);

const _minWidth = 220.0;
const _maxWidth = 420.0;

/// Below these widths the pane follows the window instead of the user's choice,
/// with the same breakpoints Fluent uses for its automatic layout.
const _railWidth = 1008.0;
const _minimalWidth = 640.0;

/// Left navigation pane around the current page.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// Detail and list pages belong to no pane item; the one they were opened from stays lit.
  int? _selected;

  /// Width while a drag is in progress. Only the end of the drag is written to disk.
  double? _dragWidth;

  void _setCollapsed(bool value) =>
      ref.read(prefNavCollapsed.provider.notifier).set(value);

  @override
  Widget build(BuildContext context) {
    final location = widget.location;
    final child = widget.child;
    final l10n = AppLocalizations.of(context);
    PaneItem item(AppDestination destination) => PaneItem(
          key: ValueKey(destination),
          icon: Icon(destination.icon),
          title: Text(destination.label(l10n)),
          body: const SizedBox.shrink(),
          // Re-clicking Home reloads the page; plain rebuilds do not.
          onTap: () {
            if (destination == AppDestination.home) refreshHome(ref);
            context.go(destination.path);
          },
        );
    // The pane indexes items and footer items as one list, in this order.
    final ordered = [
      ...AppDestination.values.where((d) => !d.footer),
      ...AppDestination.values.where((d) => d.footer),
    ];
    final match = ordered.indexWhere((d) => location.startsWith(d.path));
    if (match >= 0) _selected = match;
    final collapsed = ref.watch(prefNavCollapsed.provider);
    final openWidth = _dragWidth ?? ref.watch(prefNavWidth.provider).clamp(_minWidth, _maxWidth);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      // A narrow window keeps the pane reachable but out of the way; there the
      // toggle opens Fluent's own rail overlay or hamburger pane.
      final canResize = width > _railWidth;
      final minimal = width <= _minimalWidth;
      final displayMode = minimal
          ? PaneDisplayMode.minimal
          : (collapsed || !canResize ? PaneDisplayMode.compact : PaneDisplayMode.expanded);
      return Stack(
        fit: StackFit.expand,
        children: [
          NavigationView(
            // Only a minimal pane needs a title bar to host its toggle.
            titleBar: !canResize ? TitleBar(title: Text(l10n.appTitle), isBackButtonVisible: false) : null,
            pane: NavigationPane(
              selected: _selected,
              displayMode: canResize ? displayMode : PaneDisplayMode.auto,
              size: NavigationPaneSize(
                openWidth: openWidth,
                openMinWidth: _minWidth,
                openMaxWidth: _maxWidth,
              ),
              // Fluent puts the toggle outside the pane when it is off-canvas.
              toggleButtonPosition:
                  canResize ? PaneToggleButtonPreferredPosition.pane : PaneToggleButtonPreferredPosition.titleBar,
              toggleButton: _PaneToggle(
                // In a narrow window the toggle opens the pane; wide, it collapses it.
                label: minimal
                    ? l10n.navOpenPane
                    : (collapsed ? l10n.navExpandPane : l10n.navCollapsePane),
                onPressed: canResize ? () => _setCollapsed(!collapsed) : null,
              ),
              items: [for (final d in ordered.where((d) => !d.footer)) item(d)],
              footerItems: [
                for (final d in ordered.where((d) => d.footer)) item(d),
                if (kDebugMode)
                  PaneItemAction(
                    icon: const Icon(FluentIcons.bug),
                    title: Text(l10n.navDebugPlayer),
                    onTap: () => context.go(debugPlayerPath),
                  ),
              ],
            ),
            paneBodyBuilder: (item, body) => child,
          ),
          if (displayMode == PaneDisplayMode.expanded)
            Positioned(
              left: openWidth - 3,
              top: 38,
              bottom: 0,
              width: 7,
              child: _WidthHandle(
                key: const Key('paneResize'),
                width: openWidth,
                onDrag: (value) => setState(() => _dragWidth = value.clamp(_minWidth, _maxWidth)),
                onEnd: (value) {
                  setState(() => _dragWidth = null);
                  ref.read(prefNavWidth.provider.notifier).set(value.clamp(_minWidth, _maxWidth));
                },
              ),
            ),
        ],
      );
    });
  }
}

/// The pane toggle with a translated tooltip, in place of Fluent's English one.
class _PaneToggle extends StatelessWidget {
  const _PaneToggle({required this.label, this.onPressed});

  final String label;

  /// Null falls back to Fluent's own pane toggle, for narrow windows.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: NavigationView.dataOf(context).pane?.size?.compactWidth ?? kCompactNavigationPaneWidth,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Tooltip(
            message: label,
            child: IconButton(
              icon: const Icon(WindowsIcons.global_nav_button),
              onPressed: onPressed ?? () => NavigationView.maybeOf(context)?.togglePane(),
            ),
          ),
        ),
      );
}

/// The drag strip on the pane's edge.
class _WidthHandle extends StatefulWidget {
  const _WidthHandle({super.key, required this.width, required this.onDrag, required this.onEnd});

  final double width;

  /// The new width after [delta], during the drag.
  final ValueChanged<double> onDrag;

  /// The final width, once the pointer is released.
  final ValueChanged<double> onEnd;

  @override
  State<_WidthHandle> createState() => _WidthHandleState();
}

class _WidthHandleState extends State<_WidthHandle> {
  var _hovered = false;
  var _start = 0.0;
  var _moved = 0.0;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            // Measure once: moves can arrive several to a frame.
            _start = widget.width;
            _moved = 0;
          },
          onHorizontalDragUpdate: (details) {
            _moved += details.delta.dx;
            widget.onDrag(_start + _moved);
          },
          onHorizontalDragEnd: (_) => widget.onEnd(_start + _moved),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 1,
              color: _hovered ? FluentTheme.of(context).accentColor : Colors.transparent,
            ),
          ),
        ),
      );
}
