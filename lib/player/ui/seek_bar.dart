import 'dart:async';
import 'dart:math' show min, max;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../playback_logic.dart';
import '../playback_session.dart';
import '../seek_preview.dart';

/// Position, buffered range and chapter marks. Click or drag to seek.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.session, this.density = const []});
  final List<double> density;
  final PlaybackSession session;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// Seconds under the pointer while dragging; the player seeks when the drag ends.
  double? _drag;
  double? _hover;
  bool _focused = false;

  @override
  void dispose() {
    widget.session.scrubbing = false;
    super.dispose();
  }

  double _at(double dx, double width) =>
      (dx / width).clamp(0.0, 1.0) * widget.session.duration;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width <= 0) return const SizedBox(height: 24);
        final shown = _drag ?? _hover;
        final enabled = session.seekBarEnabled;
        return Semantics(
          slider: true,
          enabled: enabled,
          label: AppLocalizations.of(context).playerPosition,
          value: formatPosition(_drag ?? session.position),
          increasedValue: formatPosition(
            (session.position + session.forward).clamp(0.0, session.duration),
          ),
          decreasedValue: formatPosition(
            (session.position - session.rewind).clamp(0.0, session.duration),
          ),
          onIncrease: enabled ? () => session.seekBy(session.forward) : null,
          onDecrease: enabled ? () => session.seekBy(-session.rewind) : null,
          child: FocusBorder(
            focused: _focused,
            child: Focus(
              canRequestFocus: enabled,
              onFocusChange: (value) => setState(() => _focused = value),
              onKeyEvent: (_, event) {
                if (event is KeyUpEvent || !enabled) {
                  return KeyEventResult.ignored;
                }
                final step = switch (event.logicalKey) {
                  // Right bubbles to the player for tap vs hold handling.
                  LogicalKeyboardKey.arrowLeft ||
                  LogicalKeyboardKey.arrowDown => session.seekStep(
                    ahead: false,
                    large: HardwareKeyboard.instance.isControlPressed,
                  ),
                  LogicalKeyboardKey.arrowUp => session.forward,
                  _ => null,
                };
                if (step == null) return KeyEventResult.ignored;
                session.seekBy(step);
                return KeyEventResult.handled;
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onHover: (event) =>
                    setState(() => _hover = _at(event.localPosition.dx, width)),
                onExit: (_) => setState(() => _hover = null),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onHorizontalDragCancel: () => setState(() {
                    session.scrubbing = false;
                    _drag = _hover = null;
                  }),
                  onTapUp: (details) =>
                      session.seek(_at(details.localPosition.dx, width)),
                  onHorizontalDragStart: (details) => setState(() {
                    session.scrubbing = true;
                    _drag = _at(details.localPosition.dx, width);
                  }),
                  onHorizontalDragUpdate: (details) => setState(
                    () => _drag = _at(details.localPosition.dx, width),
                  ),
                  onHorizontalDragEnd: (_) {
                    session.scrubbing = false;
                    if (enabled && _drag != null) session.seek(_drag!);
                    setState(() => _drag = null);
                  },
                  child: SizedBox(
                    height: 24,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.centerLeft,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _SeekPainter(
                              position: _drag ?? session.position,
                              buffered: _drag == null ? session.buffered : 0,
                              duration: session.duration,
                              chapters: session.showChapterMarks
                                  ? session.chapterStarts
                                  : const [],
                              active: shown != null,
                              density: widget.density,
                            ),
                          ),
                        ),
                        if (shown != null && session.duration > 0)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 26,
                            child: Align(
                              alignment: Alignment(
                                (2 * shown / session.duration - 1).clamp(
                                  -1.0,
                                  1.0,
                                ),
                                0,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xE6000000),
                                  borderRadius: BorderRadius.circular(
                                    SealRadius.sm,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (session.preview case final preview?)
                                      _PreviewImage(
                                        key: ObjectKey(preview),
                                        preview: preview,
                                        second: shown.floor(),
                                      ),
                                    Text(
                                      formatPosition(shown),
                                      maxLines: 1,
                                      softWrap: false,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PreviewImage extends StatefulWidget {
  const _PreviewImage({super.key, required this.preview, required this.second});
  final SeekPreview preview;
  final int second;
  @override
  State<_PreviewImage> createState() => _PreviewImageState();
}

class _PreviewImageState extends State<_PreviewImage> {
  Timer? _timer;
  bool _loading = false;
  PreviewFrame? _frame;

  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void didUpdateWidget(_PreviewImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.second != widget.second) _request();
  }

  void _request() {
    // Coalesce fast drags without postponing the preview until the pointer stops.
    if (_loading || _timer?.isActive == true) return;
    _timer = Timer(const Duration(milliseconds: 100), () async {
      _loading = true;
      final time = widget.second;
      final frame = await widget.preview.frame(time * 1000);
      if (!mounted) return;
      _loading = false;
      if (widget.second == time) {
        setState(() => _frame = frame);
      } else {
        _request();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.preview.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    if (frame == null) return const SizedBox.shrink();
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: ClipRect(
        child: Align(
          alignment: FractionalOffset(
            frame.columns == 1 ? 0 : frame.column / (frame.columns - 1),
            frame.rows == 1 ? 0 : frame.row / (frame.rows - 1),
          ),
          widthFactor: 1 / frame.columns,
          heightFactor: 1 / frame.rows,
          child: Image.memory(
            frame.bytes,
            width: 160.0 * frame.columns,
            height: 90.0 * frame.rows,
            fit: BoxFit.fill,
            cacheWidth: 160 * frame.columns,
            cacheHeight: 90 * frame.rows,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

class _SeekPainter extends CustomPainter {
  const _SeekPainter({
    required this.position,
    required this.buffered,
    required this.duration,
    required this.chapters,
    required this.active,
    required this.density,
  });

  final double position;
  final double buffered;
  final double duration;
  final List<double> chapters;
  final bool active;
  final List<double> density;

  @override
  void paint(Canvas canvas, Size size) {
    final thickness = active ? 6.0 : 4.0;
    final y = size.height / 2;
    double x(double seconds) =>
        duration <= 0 ? 0 : (seconds / duration).clamp(0.0, 1.0) * size.width;
    void bar(double to, Color color) => canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        y - thickness / 2,
        to,
        y + thickness / 2,
        Radius.circular(thickness / 2),
      ),
      Paint()..color = color,
    );
    bar(size.width, const Color(0x40FFFFFF));
    if (duration <= 0) return;
    if (density.isNotEmpty) {
      final baseline = y - 4;
      final dx = size.width / density.length;
      final curve = Path()..moveTo(0, baseline);
      for (var i = 0; i < density.length; i++) {
        final level = density[i];
        final next = i + 1 < density.length ? density[i + 1] : 0;
        curve.quadraticBezierTo(
          (i + .5) * dx,
          baseline - 8 * level,
          (i + 1) * dx,
          baseline - 4 * (level + next),
        );
      }
      curve.lineTo(size.width, baseline);
      curve.close();
      canvas.drawPath(
        curve,
        Paint()..color = SealColors.accentBright.withValues(alpha: .48),
      );
    }
    final radius = active ? 8.0 : 6.0;
    if (buffered > position) {
      final end = min(size.width, max(x(buffered), x(position) + radius + 5));
      bar(end, const Color(0xA6FFFFFF));
    }
    bar(x(position), SealColors.accent);
    // Chapter starts as gaps in the bar.
    for (final chapter in chapters) {
      if (chapter <= 0) continue;
      canvas.drawRect(
        Rect.fromLTWH(x(chapter) - 1, y - thickness / 2, 2, thickness),
        Paint()..color = const Color(0xB3000000),
      );
    }
    canvas.drawCircle(
      Offset(x(position), y),
      radius,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.position != position ||
      old.buffered != buffered ||
      old.duration != duration ||
      old.active != active ||
      old.density != density ||
      old.chapters.length != chapters.length;
}
