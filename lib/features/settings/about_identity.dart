import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import 'settings_widgets.dart';

const _openDelay = Duration(milliseconds: 350);
const _tapWindow = Duration(seconds: 3);
const _tapThreshold = 5;
const _shakeDuration = Duration(milliseconds: 500);
const _burstDuration = Duration(milliseconds: 800);
const _logoSize = 88.0;
const _topInset = 26.0;

class AboutIdentity extends StatefulWidget {
  const AboutIdentity({
    super.key,
    required this.onOpen,
    required this.versions,
    required this.logoLabel,
  });

  final VoidCallback onOpen;
  final Widget versions;
  final String logoLabel;

  @override
  State<AboutIdentity> createState() => _AboutIdentityState();
}

class _AboutIdentityState extends State<AboutIdentity>
    with SingleTickerProviderStateMixin {
  Timer? _open;
  Timer? _window;
  int _taps = 0;
  bool _hovered = false;
  bool _focused = false;
  bool _released = false;
  late bool _reduced;
  final _elapsed = ValueNotifier(Duration.zero);
  Duration _resumeAt = Duration.zero;
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (ModalRoute.isCurrentOf(context) == false ||
        !TickerMode.valuesOf(context).enabled) {
      _cancelTaps();
      _ticker.stop();
      _released = false;
      _elapsed.value = Duration.zero;
    } else if (_reduced && _ticker.isActive) {
      _ticker.stop();
      _released = true;
      if (_elapsed.value < _shakeDuration + _burstDuration) {
        _elapsed.value = _shakeDuration + _burstDuration;
      }
    } else if (!_reduced && _released && !_ticker.isActive) {
      _resumeAt = _elapsed.value;
      _ticker.start();
    }
  }

  void _cancelTaps() {
    _open?.cancel();
    _window?.cancel();
    _taps = 0;
  }

  @override
  void dispose() {
    _cancelTaps();
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  void _tap() {
    _taps++;
    if (_taps == 1) {
      _open = Timer(_openDelay, () => widget.onOpen());
      _window = Timer(_tapWindow, () => _taps = 0);
      return;
    }
    // Only the first tap in a sequence can open the link.
    _open?.cancel();
    if (_taps != _tapThreshold) return;
    _ticker.stop();
    _resumeAt = Duration.zero;
    setState(() => _released = _reduced);
    _elapsed.value = _reduced ? _shakeDuration + _burstDuration : Duration.zero;
    if (!_reduced) _ticker.start();
  }

  void _tick(Duration elapsed) {
    _elapsed.value = _resumeAt + elapsed;
    if (!_released && _elapsed.value >= _shakeDuration) {
      setState(() => _released = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(SealRadius.lg);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: settingsCard,
        borderRadius: radius,
        border: Border.all(color: settingsHairline),
      ),
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          if (_released)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: radius,
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Dolphins(_elapsed)),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, _topInset, 20, SealSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _logo(),
                const SizedBox(height: 14),
                Text(
                  AppLocalizations.of(context).appTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                    letterSpacing: .2,
                    color: SealColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 7),
                DefaultTextStyle.merge(
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: SealColors.textSecondary,
                  ),
                  child: widget.versions,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _logo() {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: TweenAnimationBuilder<double>(
        duration: _reduced ? Duration.zero : SealMotion.fast,
        tween: Tween(end: _hovered ? 1.08 : 1),
        builder: (_, brightness, _) => SvgPicture.asset(
          'assets/logo.svg',
          width: _logoSize,
          height: _logoSize,
          excludeFromSemantics: true,
          colorFilter: brightness == 1 ? null : _brightness(brightness),
        ),
      ),
    );
    return RepaintBoundary(
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _tap(),
          ),
        },
        child: Semantics(
          label: widget.logoLabel,
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            child: FocusBorder(
              focused: _focused,
              style: const FocusThemeData(
                borderRadius: BorderRadius.all(Radius.circular(27)),
                primaryBorder: BorderSide(color: SealColors.accent, width: 2),
                secondaryBorder: BorderSide(
                  color: Colors.transparent,
                  width: 3,
                ),
              ),
              child: ValueListenableBuilder<Duration>(
                valueListenable: _released
                    ? const AlwaysStoppedAnimation(Duration.zero)
                    : _elapsed,
                builder: _shake,
                child: image,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// dart format off
ColorFilter _brightness(double gain) => ColorFilter.matrix([
  gain,    0,    0, 0, 0,
     0, gain,    0, 0, 0,
     0,    0, gain, 0, 0,
     0,    0,    0, 1, 0,
]);
// dart format on

Widget _shake(BuildContext context, Duration elapsed, Widget? child) {
  // Time fraction, horizontal offset and rotation in degrees.
  const frames = [
    (0.0, 0, 0),
    (.15, -6, -4),
    (.30, 6, 4),
    (.45, -4, -2),
    (.60, 4, 2),
    (.80, -2, -1),
    (1.0, 0, 0),
  ];
  final time = elapsed.inMicroseconds / _shakeDuration.inMicroseconds;
  for (var i = 1; i < frames.length; i++) {
    final (end, x, angle) = frames[i];
    if (time > end) continue;
    final (start, fromX, fromAngle) = frames[i - 1];
    final t = Curves.easeInOut.transform((time - start) / (end - start));
    return Transform.translate(
      offset: Offset(lerpDouble(fromX, x, t)!, 0),
      child: Transform.rotate(
        angle: lerpDouble(fromAngle, angle, t)! * math.pi / 180,
        child: child,
      ),
    );
  }
  return child!;
}

class _Dolphins extends CustomPainter {
  _Dolphins(this.elapsed) : super(repaint: elapsed);

  final ValueNotifier<Duration> elapsed;

  static const _side = [
    '....b.....',
    '....bb....',
    'b..bbbbbb.',
    '.bbbbbbeb.',
    'b.ddbbdbbb',
    '....dbd...',
    '.....d....',
  ];
  static const _round = [
    '.....bbb.',
    '...bbbbbb',
    'b.bbbbbeb',
    '.bbbbbbbb',
    'b.ddbbdd.',
    '....bd...',
  ];
  static const _long = [
    '.....b......',
    '.....bb.....',
    'b..bbbbbbb..',
    'bbbbbddddeb.',
    'b.ddbbbbbbbb',
    '....ddbdd...',
    '......d.....',
  ];
  static const _sprites = [
    (_side, 2.0),
    (_round, 2.0),
    (_long, 1.0),
    (_side, 1.0),
  ];
  static const _palettes = [
    (Color(0xF2C9D4E8), Color(0xF26E7FA8), Color(0xF210182E)),
    (Color(0xF2F3B8C8), Color(0xF2B86A82), Color(0xF23A1420)),
    (Color(0xF2F4F8FF), Color(0xF29FB2D6), Color(0xF21B2540)),
    (Color(0xF29CC4FF), Color(0xF24B6FBF), Color(0xF20F1B3D)),
    (Color(0xF25B6B8C), Color(0xF22E3A54), Color(0xF2E8F0FF)),
  ];

  // Normalized resting positions leave space around the logo and title.
  static const _spots = [
    Offset(.08, .14),
    Offset(.86, .48),
    Offset(.22, .75),
    Offset(.66, .14),
    Offset(.31, .37),
    Offset(.93, .82),
    Offset(.10, .61),
    Offset(.73, .72),
    Offset(.23, .18),
    Offset(.89, .11),
    Offset(.12, .91),
    Offset(.67, .44),
    Offset(.05, .36),
    Offset(.78, .29),
    Offset(.35, .05),
    Offset(.84, .91),
    Offset(.21, .50),
    Offset(.96, .30),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final time = elapsed.value - _shakeDuration;
    final burst = time.inMicroseconds / _burstDuration.inMicroseconds;
    final seconds = time.inMicroseconds / Duration.microsecondsPerSecond;
    final origin = Offset(size.width / 2, _topInset + _logoSize / 2);
    final paint = Paint()..isAntiAlias = false;
    for (final (i, spot) in _spots.indexed) {
      final phase = i * 2.4 + seconds * math.pi / (5 + i % 6);
      final drift = math.sin(phase);
      final target = Offset(
        (spot.dx * size.width + drift * math.min(70, size.width * .07)).clamp(
          18.0,
          math.max(18.0, size.width - 18),
        ),
        (spot.dy * size.height + math.cos(phase * 1.5) * 14).clamp(
          15.0,
          math.max(15.0, size.height - 15),
        ),
      );
      final t = Curves.easeOutCubic.transform(
        (burst * (1 + i % 4 * .15)).clamp(0.0, 1.0),
      );
      final center =
          Offset.lerp(origin, target, t)! - Offset(0, 48 * t * (1 - t));
      final left = t < 1 ? target.dx < origin.dx : math.cos(phase) < 0;
      _drawDolphin(canvas, paint, i, center, left);
    }
  }

  void _drawDolphin(
    Canvas canvas,
    Paint paint,
    int index,
    Offset center,
    bool left,
  ) {
    final (rows, cell) = _sprites[index % _sprites.length];
    final (body, shade, eye) = _palettes[index % _palettes.length];
    final width = rows.first.length;
    final x = (center.dx - width * cell / 2).roundToDouble();
    final y = (center.dy - rows.length * cell / 2).roundToDouble();
    for (final (row, line) in rows.indexed) {
      for (var column = 0; column < width; column++) {
        final pixel = line[column];
        if (pixel == '.') continue;
        paint.color = switch (pixel) {
          'b' => body,
          'd' => shade,
          _ => eye,
        };
        final dx = (left ? width - 1 - column : column) * cell;
        canvas.drawRect(
          Rect.fromLTWH(x + dx, y + row * cell, cell, cell),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Dolphins oldDelegate) => oldDelegate.elapsed != elapsed;
}
