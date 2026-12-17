import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';

class SmoothScroll extends StatefulWidget {
  const SmoothScroll({super.key, required this.child});

  final Widget child;

  @override
  State<SmoothScroll> createState() => _SmoothScrollState();
}

class _SmoothScrollState extends State<SmoothScroll> {
  final _controller = _WheelController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate = !MediaQuery.disableAnimationsOf(context);
    return PrimaryScrollController(
      controller: _controller,
      automaticallyInheritForPlatforms: const {...TargetPlatform.values},
      child: Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          for (final position in _controller.positions) {
            if (position is _WheelPosition) position.prepare(event, animate);
          }
        },
        child: widget.child,
      ),
    );
  }
}

class _WheelController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _WheelPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

class _WheelPosition extends ScrollPositionWithSingleContext {
  _WheelPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  bool _smooth = false;

  void prepare(PointerScrollEvent event, bool animate) {
    _smooth = animate && event.kind == PointerDeviceKind.mouse;
    if (!_smooth || activity is! _WheelActivity || !atEdge) return;
    final delta = axisDirection == AxisDirection.up
        ? -event.scrollDelta.dy
        : event.scrollDelta.dy;
    if (pixels == minScrollExtent && delta < 0 ||
        pixels == maxScrollExtent && delta > 0) {
      goIdle();
    }
  }

  @override
  void pointerScroll(double delta) {
    if (!_smooth || delta == 0) {
      super.pointerScroll(delta);
      return;
    }
    updateUserScrollDirection(
      delta < 0 ? ScrollDirection.forward : ScrollDirection.reverse,
    );
    final current = activity;
    final wheel = current is _WheelActivity ? current : _WheelActivity(this);
    wheel.scroll(this, delta);
    if (current != wheel) beginActivity(wheel);
  }
}

class _WheelActivity extends ScrollActivity {
  _WheelActivity(_WheelPosition position)
    : _from = position.pixels,
      _target = position.pixels,
      super(position) {
    _ticker = position.context.vsync.createTicker(_tick)..start();
  }

  static const _duration = Duration(milliseconds: 180);
  late final Ticker _ticker;
  Duration _lastFrame = Duration.zero, _start = Duration.zero;
  double _from;
  double _target;

  void scroll(ScrollPosition position, double delta) {
    final pixels = position.pixels;
    final base = (_target - pixels) * delta > 0 ? _target : pixels;
    final next = (base + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (next == _target) return;
    _start = _lastFrame;
    _from = pixels;
    _target = next;
  }

  void _tick(Duration elapsed) {
    final progress =
        (elapsed - _start).inMicroseconds / _duration.inMicroseconds;
    _lastFrame = elapsed;
    final remaining = (1.0 - progress).clamp(0.0, 1.0);
    final distance = _target - _from;
    final next = _target - distance * remaining * remaining * remaining;
    velocity =
        3 *
        distance *
        remaining *
        remaining *
        Duration.microsecondsPerSecond /
        _duration.inMicroseconds;
    if (delegate.setPixels(next) != 0 || progress >= 1) delegate.goBallistic(0);
  }

  @override
  double velocity = 0;

  @override
  bool get isScrolling => true;

  @override
  bool get shouldIgnorePointer => false;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
