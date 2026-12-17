import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../core/theme/tokens.dart';

abstract final class CrtExit {
  static OverlayEntry? _active;
  static ui.ImageShader? _snow;

  static void prepare() {
    _dismiss();
    _snow ??= _makeSnow();
  }

  static ui.ImageShader _makeSnow() {
    const side = 96;
    final random = Random(23);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..isAntiAlias = false;
    for (var row = 0.0; row < side; row++) {
      for (var column = 0.0; column < side; column++) {
        final shade = 4 + random.nextInt(42);
        paint.color = Color.fromARGB(255, shade, shade, shade);
        canvas.drawRect(Rect.fromLTWH(column, row, 1, 1), paint);
      }
    }
    final picture = recorder.endRecording();
    final tile = picture.toImageSync(side, side);
    picture.dispose();
    final snow = ui.ImageShader(
      tile,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.none,
    );
    tile.dispose();
    return snow;
  }

  static void _dismiss() {
    _active
      ?..remove()
      ..dispose();
    _active = null;
  }

  static void show(BuildContext context) {
    if (_active != null || MediaQuery.disableAnimationsOf(context)) return;
    final entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: SealMotion.crt.inMilliseconds.toDouble()),
          duration: SealMotion.crt,
          onEnd: _dismiss,
          builder: (_, elapsed, _) =>
              CustomPaint(painter: _PowerOff(_snow!, elapsed)),
        ),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(entry);
    _active = entry;
  }
}

class _PowerOff extends CustomPainter {
  const _PowerOff(this.snow, this.time);

  final ui.ImageShader snow;
  final double time;

  double _phase(double start, double end) =>
      ((time - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final black = const Color(
      0xff000000,
    ).withValues(alpha: 1 - _phase(240, 320));
    canvas.drawRect(Offset.zero & size, Paint()..color = black);
    if (time < 150) {
      final height = 1 - Curves.easeInQuad.transform(_phase(40, 150));
      canvas.save();
      canvas.translate(0, center.dy * (1 - height));
      canvas.scale(1, height);
      canvas.drawRect(Offset.zero & size, Paint()..shader = snow);
      canvas.restore();
    }
    if (time <= 120 || time >= 280) return;
    const white = Color(0xffeffaff);
    if (time < 220) {
      final width =
          size.width * (1 - Curves.easeInQuad.transform(_phase(150, 220)));
      final line = Rect.fromCenter(center: center, width: width, height: 1.6);
      final paint = Paint()..color = white.withValues(alpha: _phase(120, 150));
      canvas.drawRect(line, paint);
      paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawRect(line.inflate(1), paint);
    }
    final glow = _phase(125, 225) * (1 - _phase(225, 280));
    final paint = Paint()..color = white.withValues(alpha: glow);
    canvas.drawCircle(center, 4 * glow, paint);
    paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawOval(
      Rect.fromCenter(center: center, width: 68 * glow, height: 12),
      paint,
    );
  }

  @override
  bool shouldRepaint(_PowerOff oldDelegate) => time != oldDelegate.time;
}
