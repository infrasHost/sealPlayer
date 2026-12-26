import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// A slider drawn by the app, used instead of fluent_ui's `Slider`.
///
/// fluent_ui's slider wraps Material's. With that widget anywhere on the player page,
/// Flutter's Windows accessibility bridge rejects the page's updates ("Failed to update
/// ui::AXTree") and the process crashes the second time a menu opens. Before the
/// Flutter 3.50.4 upgrade, fluent_ui 4.16.1's slider reliably triggered the crash.
/// Removing it fixed the errors. Hiding its semantics did not help. The bridge is
/// active whenever an input method or a screen reader runs.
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
    this.valueLabel,
    this.breakpointValue,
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

  /// Optional short label shown above the thumb while dragging.
  final String Function(double value)? valueLabel;

  /// Optional reference mark on the track, for example the 100% volume level.
  final double? breakpointValue;

  @override
  State<SealSlider> createState() => _SealSliderState();
}

const _thumbRadius = 7.0;

class _SealSliderState extends State<SealSlider> {
  bool _focused = false;
  bool _active = false;
  bool _dragging = false;

  double get _range => widget.max - widget.min;
  double? get _breakpointFraction {
    final value = widget.breakpointValue;
    if (value == null || _range <= 0 || value <= widget.min || value >= widget.max) return null;
    return (value - widget.min) / _range;
  }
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
                  onHorizontalDragStart: (_) {
                    if (widget.valueLabel != null) setState(() => _dragging = true);
                  },
                  onHorizontalDragUpdate: (details) => _at(details.localPosition.dx, width),
                  onHorizontalDragEnd: (_) {
                    if (_dragging) setState(() => _dragging = false);
                  },
                  onHorizontalDragCancel: () {
                    if (_dragging) setState(() => _dragging = false);
                  },
                  child: Stack(
                    alignment: Alignment.topCenter,
                    clipBehavior: Clip.none,
                    children: [
                      SizedBox(
                        width: width,
                        height: 28,
                        child: CustomPaint(
                          painter: _SliderPainter(
                            fraction: _range <= 0 ? 0 : ((widget.value - widget.min) / _range).clamp(0.0, 1.0),
                            active: _active,
                            focused: _focused,
                            breakpointFraction: _breakpointFraction,
                          ),
                        ),
                      ),
                      if (_dragging && widget.valueLabel != null)
                        _DragValueLabel(
                          text: widget.valueLabel!(widget.value),
                          boosted: widget.breakpointValue != null && widget.value > widget.breakpointValue!,
                          fraction: _range <= 0 ? 0 : ((widget.value - widget.min) / _range).clamp(0.0, 1.0),
                          sliderWidth: width,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
}

class _DragValueLabel extends StatelessWidget {
  const _DragValueLabel({
    required this.text,
    required this.boosted,
    required this.fraction,
    required this.sliderWidth,
  });

  static const _thumbRadius = 7.0;
  static const _capsuleWidth = 44.0;

  final String text;
  final bool boosted;
  final double fraction;
  final double sliderWidth;

  @override
  Widget build(BuildContext context) {
    final track = sliderWidth - _thumbRadius * 2;
    final thumbX = track <= 0 ? sliderWidth / 2 : _thumbRadius + fraction * track;
    final capsuleWidth = math.min(boosted ? 72.0 : _capsuleWidth, sliderWidth);
    final center = thumbX.clamp(capsuleWidth / 2, sliderWidth - capsuleWidth / 2);
    return Positioned(
      top: -26,
      left: center - capsuleWidth / 2,
      child: Container(
        width: capsuleWidth,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: boosted ? SealColors.glassSelected : SealColors.glassTint,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: boosted ? SealColors.textPrimary : SealColors.glassBorder),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            style: TextStyle(
              color: boosted ? SealColors.textPrimary : SealColors.textSecondary,
              fontSize: 11,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  const _SliderPainter({required this.fraction, required this.active, required this.focused, required this.breakpointFraction});
  final double fraction;
  final bool active;
  final bool focused;
  final double? breakpointFraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= _thumbRadius * 2) return;
    final y = size.height / 2;
    final x = _thumbRadius + fraction * (size.width - _thumbRadius * 2);
    RRect track(double to) => RRect.fromLTRBR(_thumbRadius, y - 2, to, y + 2, const Radius.circular(2));
    canvas.drawRRect(track(size.width - _thumbRadius), Paint()..color = const Color(0x40FFFFFF));
    canvas.drawRRect(track(x), Paint()..color = SealColors.accent);
    if (breakpointFraction case final breakpoint?) {
      final markerX = _thumbRadius + breakpoint * (size.width - _thumbRadius * 2);
      canvas.drawLine(Offset(markerX, y - 7), Offset(markerX, y + 7), Paint()
        ..color = SealColors.backgroundDeep
        ..strokeWidth = 1.5);
    }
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
      old.fraction != fraction || old.active != active || old.focused != focused || old.breakpointFraction != breakpointFraction;
}
