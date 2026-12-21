import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// A slider drawn by the app, used instead of fluent_ui's `Slider`.
///
/// fluent_ui's slider wraps Material's. With that widget anywhere on the player page,
/// Flutter's Windows accessibility bridge rejects the page's updates ("Failed to update
/// ui::AXTree") and the process crashes the second time a menu opens. Measured on
/// Flutter 3.44.4 with fluent_ui 4.16.1: with the widget present the crash is reliable,
/// without it there are no errors; hiding its semantics does not help. The bridge is
/// active whenever an input method or a screen reader runs. See docs/smoke.md.
class SealSlider extends StatefulWidget {
  const SealSlider({
    super.key,
    required this.semanticLabel,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.keyboardStep,
  });

  /// What the slider sets and its current value, for example "Volume 80".
  final String semanticLabel;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;

  /// Number of equal steps the value snaps to; null for a continuous slider.
  final int? divisions;

  /// A fixed keyboard and accessibility increment for a continuous slider.
  final double? keyboardStep;

  @override
  State<SealSlider> createState() => _SealSliderState();
}

const _thumbRadius = 7.0;

class _SealSliderState extends State<SealSlider> {
  bool _focused = false;
  bool _active = false;

  double get _range => widget.max - widget.min;
  double get _step => widget.divisions == null
      ? widget.keyboardStep ?? _range / 20
      : _range / widget.divisions!;

  void _set(double value) {
    var next = value.clamp(widget.min, widget.max);
    if (widget.divisions != null) next = widget.min + ((next - widget.min) / _step).round() * _step;
    if (next != widget.value) widget.onChanged(next);
  }

  void _at(double dx, double width) {
    final track = width - _thumbRadius * 2;
    if (track <= 0 || _range <= 0) return;
    _set(widget.min + (dx - _thumbRadius) / track * _range);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.arrowUp => _step,
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.arrowDown => -_step,
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;
    _set(widget.value + delta);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Semantics(
        slider: true,
        label: widget.semanticLabel,
        onIncrease: () => _set(widget.value + _step),
        onDecrease: () => _set(widget.value - _step),
        // Focused with Tab only: a click must not take the arrow keys away from the page.
        child: Focus(
          onFocusChange: (focused) => setState(() => _focused = focused),
          onKeyEvent: _onKey,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _active = true),
                onExit: (_) => setState(() => _active = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) => _at(details.localPosition.dx, width),
                  onHorizontalDragUpdate: (details) => _at(details.localPosition.dx, width),
                  child: SizedBox(
                    height: 28,
                    child: CustomPaint(
                      painter: _SliderPainter(
                        fraction: _range <= 0 ? 0 : ((widget.value - widget.min) / _range).clamp(0.0, 1.0),
                        active: _active,
                        focused: _focused,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({required this.fraction, required this.active, required this.focused});
  final double fraction;
  final bool active;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= _thumbRadius * 2) return;
    final y = size.height / 2;
    final x = _thumbRadius + fraction * (size.width - _thumbRadius * 2);
    RRect track(double to) => RRect.fromLTRBR(_thumbRadius, y - 2, to, y + 2, const Radius.circular(2));
    canvas.drawRRect(track(size.width - _thumbRadius), Paint()..color = const Color(0x40FFFFFF));
    canvas.drawRRect(track(x), Paint()..color = SealColors.accent);
    final thumb = Offset(x, y);
    canvas.drawCircle(thumb, _thumbRadius, Paint()..color = SealColors.surfaceHover);
    canvas.drawCircle(thumb, active ? 5 : 4, Paint()..color = SealColors.accent);
    if (focused) {
      canvas.drawCircle(
        thumb,
        _thumbRadius + 3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_SliderPainter old) =>
      old.fraction != fraction || old.active != active || old.focused != focused;
}
