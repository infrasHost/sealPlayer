// Native window frame for the browse shell and windowed playback.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../theme/tokens.dart';

const _commands = MethodChannel('sealplayer/window');
const _events = MethodChannel('sealplayer/window_chrome');

/// Height of the native caption strip, in logical pixels.
const browseChromeHeight = 40.0;
const standaloneChromeHeight = browseChromeHeight + SealSpace.xl;

final navigationIndicator = BoxDecoration(
  border: Border.all(color: const Color(0x54FFFFFF)),
  borderRadius: BorderRadius.circular(22),
  color: const Color(0xFF434955),
);

/// Width of one native caption button at 100% DPI.
const browseChromeButtonWidth = 46.0;

/// Width the buttons occupy at the window's top-right.
const browseChromeButtonsWidth = browseChromeButtonWidth * 3;

const _closeHover = Color(0xFF832F36);

int _nextToken = 0;
_WindowChromeHostState? _eventOwner;

Future<void> _invoke(String method, [Object? arguments]) async {
  try {
    await _commands.invokeMethod<void>(method, arguments);
  } on MissingPluginException {
    // Widget tests, other platforms.
  } on PlatformException {
    // The runner is busy; the next layout reports again.
  }
}

/// Each surface owns its hit rectangles only while its route is on top.
class WindowChromeHost extends StatefulWidget {
  const WindowChromeHost({
    super.key,
    this.playback = false,
    this.standalone = false,
    this.fullscreen = false,
    this.onButtonHover,
    required this.child,
  });
  final bool playback;
  final bool standalone;
  final bool fullscreen;
  final ValueChanged<bool>? onButtonHover;
  final Widget child;

  @override
  State<WindowChromeHost> createState() => _WindowChromeHostState();
}

class _WindowChromeHostState extends State<WindowChromeHost> {
  var _active = false;
  var _scheduled = false;
  String? _pendingRoute;
  String? _ownedRoute;
  var _token = 0;
  var _hover = -1;
  var _pressed = false;
  var _maximized = false;
  var _pinned = false;
  var _layout = 0;

  @override
  void dispose() {
    if (identical(_eventOwner, this)) {
      _events.setMethodCallHandler(null);
      _eventOwner = null;
    }
    if (_active) unawaited(_invoke('chromeDisable', _token));
    super.dispose();
  }

  void _schedule(String? route) {
    _pendingRoute = route;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _sync(_pendingRoute);
    });
  }

  void _sync(String? route) {
    if (route == _ownedRoute) return;
    _ownedRoute = route;
    _active = route != null;
    _hover = -1;
    _pressed = false;
    if (_active) {
      _eventOwner = this;
      _events.setMethodCallHandler(_event);
      _token = ++_nextToken;
      unawaited(_invoke('chromeEnable', _token));
    } else {
      unawaited(_invoke('chromeDisable', _token));
    }
    setState(() {});
  }

  Future<void> _event(MethodCall call) async {
    if (!mounted || !_active) return;
    switch (call.method) {
      case 'chromeHover':
        final value = call.arguments;
        final next = value is num ? value.toInt() : -1;
        if ((_hover >= 0) != (next >= 0)) widget.onButtonHover?.call(next >= 0);
        setState(() => _hover = next);
      case 'chromePressed':
        final value = call.arguments;
        setState(() => _pressed = value == true);
      case 'chromePinned':
        setState(() => _pinned = call.arguments == true);
      case 'chromeMaximized':
        final value = call.arguments;
        setState(() => _maximized = value == true);
      case 'chromeLayout':
        // Resized or DPI changed: dependencies rebuild the drag area, which
        // reports its rect again.
        setState(() => _layout++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    Widget shell(String? location) {
      final standalone =
          location == null ||
          location == '/login' ||
          location == '/debug/player';
      final owns = standalone
          ? widget.standalone
          : !widget.standalone &&
                location.startsWith('/play/') == widget.playback;
      final owner = owns ? (widget.playback ? location : 'browse') : null;
      _schedule(owner);
      // Snapshot the state: the inherited widget compares its own final fields,
      // so mutating this state does not make every notification look equal.
      return WindowChromeScope(
        overVideo: widget.playback,
        active: owns && _active && _ownedRoute == owner,
        token: _token,
        hover: _hover,
        pressed: _pressed,
        maximized: _maximized,
        pinned: _pinned,
        layout: _layout,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: owns && !_maximized && !widget.fullscreen
                ? Border.all(color: const Color(0x56B4BEC8))
                : null,
            borderRadius: _maximized ? null : BorderRadius.circular(8),
          ),
          child: widget.child,
        ),
      );
    }

    if (router == null) return shell(null);
    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) => shell(
        router.routerDelegate.currentConfiguration.lastOrNull?.matchedLocation,
      ),
    );
  }
}

class StandaloneWindow extends StatelessWidget {
  const StandaloneWindow({
    super.key,
    this.extendBody = false,
    required this.child,
  });
  final bool extendBody;
  final Widget child;

  @override
  Widget build(BuildContext context) => WindowChromeHost(
    standalone: true,
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (extendBody)
          child
        else
          ColoredBox(
            color: SealColors.backgroundDeep,
            child: Padding(
              padding: const EdgeInsets.only(top: standaloneChromeHeight),
              child: child,
            ),
          ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: standaloneChromeHeight,
          child: WindowChromeDragArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: SealSpace.browseInset(
                  MediaQuery.sizeOf(context).width,
                ),
                vertical: SealSpace.md,
              ),
              child: const Align(
                alignment: Alignment.topRight,
                child: ChromeControl(child: WindowChromeCapsule()),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Shared state for the drag area and the buttons. Values are snapshots, not
/// the mutable state, so [updateShouldNotify] can see changes. A custom bar can
/// read it for hover/pressed/maximized by calling [maybeOf].
class WindowChromeScope extends InheritedWidget {
  const WindowChromeScope({
    super.key,
    this.overVideo = false,
    required this.active,
    required this.token,
    required this.hover,
    required this.pressed,
    required this.maximized,
    this.pinned = false,
    required this.layout,
    required super.child,
  });

  final bool overVideo;
  final bool active;
  final int token;
  final int hover;
  final bool pressed;
  final bool maximized;
  final bool pinned;
  final int layout;

  static WindowChromeScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WindowChromeScope>();

  @override
  bool updateShouldNotify(WindowChromeScope old) =>
      overVideo != old.overVideo ||
      active != old.active ||
      token != old.token ||
      hover != old.hover ||
      pressed != old.pressed ||
      maximized != old.maximized ||
      pinned != old.pinned ||
      layout != old.layout;
}

/// A circular toolbar action. A fixed square also keeps rotating icons centered.
class WindowRoundButton extends StatelessWidget {
  const WindowRoundButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.toggled,
    required this.child,
  });
  final String label;
  final VoidCallback onPressed;
  final bool? toggled;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: HoverButton(
      onPressed: onPressed,
      builder: (context, states) => Semantics(
        button: true,
        label: label,
        toggled: toggled,
        excludeSemantics: true,
        child: WindowGlass(
          blur: WindowChromeScope.maybeOf(context)?.overVideo != true,
          borderColor: states.isFocused
              ? SealColors.accent
              : SealColors.glassBorder,
          child: SizedBox.square(
            dimension: browseChromeHeight,
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : SealMotion.fast,
              curve: Curves.easeOut,
              color: states.isPressed
                  ? SealColors.glassSelected
                  : states.isHovered
                  ? SealColors.glassHover
                  : Colors.transparent,
              child: Center(child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Only the visible windowed player owns this action. Windows reports the
/// actual topmost style; the icon never changes optimistically.
class PlayerPinButton extends StatelessWidget {
  const PlayerPinButton({super.key});
  @override
  Widget build(BuildContext context) {
    final chrome = WindowChromeScope.maybeOf(context);
    if (chrome == null || !chrome.active || !chrome.overVideo) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    return WindowRoundButton(
      label: chrome.pinned ? l.playerUnpinWindow : l.playerPinWindow,
      toggled: chrome.pinned,
      onPressed: () => _invoke('chromeTogglePin', chrome.token),
      child: Icon(
        chrome.pinned ? FluentIcons.pinned : FluentIcons.pin,
        size: 16,
        color: chrome.pinned ? SealColors.accentBright : SealColors.textPrimary,
      ),
    );
  }
}

/// Common header row. Only the non-interactive title/empty space is draggable.
class WindowChromeBar extends StatelessWidget {
  const WindowChromeBar({
    super.key,
    this.leading,
    this.title,
    this.center,
    this.trailing,
    this.actions = const [],
    this.overVideo = false,
  });
  final Widget? leading, title, center, trailing;
  final List<Widget> actions;
  final bool overVideo;

  // Reserve equal space for the title and window controls on either side.
  static double centerWidth(double width) =>
      (width - 450).clamp(0.0, double.infinity);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: browseChromeHeight),
      child: WindowChromeDragArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: overVideo && MediaQuery.sizeOf(context).width < 380
                ? SealSpace.sm
                : SealSpace.xl,
            right: overVideo
                ? SealSpace.md
                : SealSpace.browseInset(MediaQuery.sizeOf(context).width),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: SealSpace.sm,
            children: center == null
                ? [
                    if (leading != null) ChromeControl(child: leading!),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: browseChromeHeight,
                        ),
                        child: Align(
                          heightFactor: 1,
                          alignment: AlignmentDirectional.centerStart,
                          child: title,
                        ),
                      ),
                    ),
                    for (final action in actions) ChromeControl(child: action),
                    if (trailing != null) ChromeControl(child: trailing!),
                    _caption,
                  ]
                : [
                    Expanded(
                      child: Row(
                        spacing: SealSpace.sm,
                        children: [
                          if (leading != null) ChromeControl(child: leading!),
                          if (title != null) Flexible(child: title!),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: centerWidth(MediaQuery.sizeOf(context).width),
                      ),
                      child: ChromeControl(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: center!,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        spacing: SealSpace.sm,
                        children: [
                          for (final action in actions)
                            ChromeControl(child: action),
                          if (trailing != null) ChromeControl(child: trailing!),
                          _caption,
                        ],
                      ),
                    ),
                  ],
          ),
        ),
      ),
    ),
  );

  Widget get _caption => ChromeControl(
    child: overVideo
        ? const WindowChromeCapsule(overVideo: true)
        : const SizedBox(
            width: browseChromeButtonsWidth,
            height: browseChromeHeight,
          ),
  );
}

/// Same capsule in all window modes. Never blur the separate native video surface.
class WindowChromeCapsule extends StatelessWidget {
  const WindowChromeCapsule({super.key, this.overVideo = false});
  final bool overVideo;
  @override
  Widget build(BuildContext context) =>
      WindowGlass(blur: !overVideo, child: const WindowChromeButtons());
}

/// One focusable button per target. Clear any previously focused trigger
/// before a pointer opens another route, including after an Esc dismissal.
class ToolbarFlyoutTarget extends StatelessWidget {
  const ToolbarFlyoutTarget({
    super.key,
    required this.controller,
    required this.child,
  });
  final FlyoutController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    child: Focus(
      canRequestFocus: false,
      child: FlyoutTarget(controller: controller, child: child),
    ),
  );
}

extension ToolbarFlyout on FlyoutController {
  Future<VoidCallback?> showToolbarFlyout({
    required FlyoutPlacementMode placementMode,
    required Widget Function(BuildContext context, VoidCallback close) builder,
  }) {
    final context = attachState.context;
    final target = Focus.of(context, createDependency: false);
    var keyboard = target.hasFocus;
    // Prevent the route itself from restoring a white focus ring on pop.
    target.unfocus();
    void restore() {
      if (context.mounted && isAttached) {
        target.traversalDescendants.firstOrNull?.requestFocus();
      }
    }

    return showFlyout<VoidCallback>(
      placementMode: placementMode,
      margin: SealSpace.md,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : SealMotion.short,
      transitionCurve: Curves.easeOutCubic,
      dismissWithEsc: false,
      builder: (flyout) => FocusScope(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent ||
              event.logicalKey != LogicalKeyboardKey.escape) {
            return KeyEventResult.ignored;
          }
          Navigator.pop(flyout, restore);
          return KeyEventResult.handled;
        },
        child: Listener(
          onPointerDown: (_) => keyboard = false,
          child: builder(
            flyout,
            () => Navigator.pop(flyout, keyboard ? restore : null),
          ),
        ),
      ),
    );
  }
}

Button panelNavigationButton({
  Key? key,
  IconData icon = FluentIcons.settings,
  required String label,
  required VoidCallback? onPressed,
}) => Button(
  key: key,
  onPressed: onPressed,
  child: Row(
    spacing: SealSpace.sm,
    children: [
      Icon(icon, size: 14),
      Expanded(child: Text(label, textAlign: TextAlign.start)),
      const Icon(FluentIcons.chevron_right, size: 12),
    ],
  ),
);

/// One material for the bar, its text field, window actions and dock. Native
/// video lives in another HWND; there only the tint can be composited.
class WindowGlass extends StatelessWidget {
  const WindowGlass({
    super.key,
    required this.child,
    this.blur = true,
    this.tint = SealColors.glassTint,
    this.sigma = 12,
    this.radius = 28,
    this.borderColor = SealColors.glassBorder,
  });
  final Widget child;
  final bool blur;
  final Color tint;
  final double sigma;
  final double radius;
  final Color borderColor;
  @override
  Widget build(BuildContext context) {
    final curve = BorderRadius.circular(radius);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: curve,
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
    return ClipRRect(
      borderRadius: curve,
      child: blur
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: surface,
            )
          : surface,
    );
  }
}

/// Marks the actual laid-out bounds of an interactive control inside a caption row.
class ChromeControl extends SingleChildRenderObjectWidget {
  const ChromeControl({super.key, required super.child});
  @override
  RenderProxyBox createRenderObject(BuildContext context) => _ControlBounds();
}

class _ControlBounds extends RenderProxyBox {}

/// Reports the full caption row minus each control, in window coordinates.
class WindowChromeDragArea extends StatefulWidget {
  const WindowChromeDragArea({super.key, this.child}) : _buttons = false;
  const WindowChromeDragArea._buttons({required this.child}) : _buttons = true;
  final bool _buttons;

  final Widget? child;

  @override
  State<WindowChromeDragArea> createState() => _WindowChromeDragAreaState();
}

class _WindowChromeDragAreaState extends State<WindowChromeDragArea> {
  final _key = GlobalKey();
  WindowChromeScope? _scope;
  ModalRoute<dynamic>? _route;
  List<Rect>? _last;
  var _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A const capsule can move on resize without rebuilding its child.
    MediaQuery.sizeOf(context);
    final next = WindowChromeScope.maybeOf(context);
    // The runner clears its hit rectangle on resize, even when its logical
    // coordinates have not changed (height-only resize or a DPI transition).
    if (next?.layout != _scope?.layout || next?.token != _scope?.token) {
      _last = null;
    }
    final route = ModalRoute.of(context);
    // Dialogs add a pageless route. The top page still owns its native
    // caption while a modal is open, including after a resize or DPI change.
    final pages = route?.navigator?.widget.pages;
    final topPage =
        route == null ||
        route.isCurrent ||
        (route.isActive &&
            (pages?.isEmpty == true || pages?.lastOrNull == route.settings));
    final visible = TickerMode.valuesOf(context).enabled && topPage;
    _track(visible ? route : null);
    if (!visible && _last != null && _scope != null) {
      unawaited(_clear(_scope!.token));
      _last = null;
    }
    _scope = visible ? next : null;
    _schedule();
  }

  void _track(ModalRoute<dynamic>? route) {
    if (_route == route) return;
    _route?.animation?.removeListener(_schedule);
    _route?.secondaryAnimation?.removeListener(_schedule);
    _route = route;
    _route?.animation?.addListener(_schedule);
    _route?.secondaryAnimation?.addListener(_schedule);
  }

  @override
  void dispose() {
    _track(null);
    // Do not leave a rect behind that swallows clicks after this area is gone.
    final scope = _scope;
    if (scope != null && scope.active && _last != null) {
      unawaited(_clear(scope.token));
    }
    super.dispose();
  }

  Future<void> _clear(int token) =>
      _invoke(widget._buttons ? 'chromeBounds' : 'chromeDrag', [token]);

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _report();
    });
  }

  Future<void> _report() async {
    final scope = _scope;
    if (!mounted || scope == null || !scope.active) return;
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final rects = [rect];
    void visit(RenderObject node) {
      if (node is _ControlBounds) {
        rects.add(node.localToGlobal(Offset.zero) & node.size);
      } else {
        node.visitChildren(visit);
      }
    }

    if (!widget._buttons) box.visitChildren(visit);
    if (listEquals(_last, rects)) return;
    _last = rects;
    await _invoke(widget._buttons ? 'chromeBounds' : 'chromeDrag', [
      scope.token,
      for (final r in rects) ...[r.left, r.top, r.right, r.bottom],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    return SizedBox(
      width: double.infinity,
      child: KeyedSubtree(
        key: _key,
        child: widget.child ?? const SizedBox.shrink(),
      ),
    );
  }
}

/// Native-looking glyphs drawn as geometry, so they do not depend on the
/// Segoe icon font being present (widget tests, fallback platforms).
enum _Glyph { minimize, maximize, restore, close }

class _CaptionGlyph extends StatelessWidget {
  const _CaptionGlyph(this.glyph, {required this.color});

  final _Glyph glyph;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(10, 10),
    painter: _GlyphPainter(glyph, color),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);

  final _Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square
      ..style = PaintingStyle.stroke;
    const a = 0.5;
    final b = size.width - a;
    switch (glyph) {
      case _Glyph.minimize:
        final y = size.height / 2;
        canvas.drawLine(Offset(a, y), Offset(b, y), paint);
      case _Glyph.maximize:
        canvas.drawRect(Rect.fromLTRB(a, a, b, b), paint);
      case _Glyph.restore:
        canvas.drawPath(
          Path()
            ..moveTo(a + 3, a)
            ..lineTo(b, a)
            ..lineTo(b, b - 3),
          paint,
        );
        canvas.drawRect(Rect.fromLTRB(a, a + 3, b - 3, b), paint);
      case _Glyph.close:
        canvas.drawLine(Offset(a, a), Offset(b, b), paint);
        canvas.drawLine(Offset(b, a), Offset(a, b), paint);
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

/// The native minimize, maximize/restore and close buttons.
///
/// Reports its painted position to the runner. [browseChromeButtonsWidth] wide
/// and [browseChromeHeight] high. Clicks are handled by the OS, so do not wrap
/// it in buttons or a GestureDetector. Hover and maximized state come from the
/// runner.
class WindowChromeButtons extends StatelessWidget {
  const WindowChromeButtons({super.key});

  Widget _button(
    BuildContext context, {
    required int index,
    required _Glyph glyph,
    required String label,
    bool close = false,
  }) {
    final scope = WindowChromeScope.maybeOf(context)!;
    final hovered = scope.hover == index;
    final pressed = hovered && scope.pressed;
    final background = !hovered
        ? Colors.transparent
        : close
        ? (pressed ? const Color(0xFF582125) : _closeHover)
        : pressed
        ? const Color(0x46FFFFFF)
        : const Color(0x24FFFFFF);
    return Semantics(
      button: true,
      label: label,
      onTap: () => _invoke('chromeButton', index),
      child: Container(
        width: browseChromeButtonWidth,
        height: browseChromeHeight,
        padding: const EdgeInsets.all(SealSpace.xs),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: hovered ? const Color(0x45FFFFFF) : Colors.transparent,
            ),
          ),
          child: Center(
            child: _CaptionGlyph(
              glyph,
              color: hovered
                  ? SealColors.textPrimary
                  : SealColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = WindowChromeScope.maybeOf(context);
    if (scope?.active != true) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      width: browseChromeButtonsWidth,
      height: browseChromeHeight,
      child: WindowChromeDragArea._buttons(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _button(
              context,
              index: 0,
              glyph: _Glyph.minimize,
              label: FluentLocalizations.of(context).minimizeWindowTooltip,
            ),
            _button(
              context,
              index: 1,
              glyph: scope!.maximized ? _Glyph.restore : _Glyph.maximize,
              label: scope.maximized
                  ? FluentLocalizations.of(context).restoreWindowTooltip
                  : l10n.maximizeWindow,
            ),
            _button(
              context,
              index: 2,
              glyph: _Glyph.close,
              label: l10n.close,
              close: true,
            ),
          ],
        ),
      ),
    );
  }
}
