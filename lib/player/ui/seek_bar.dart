import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../playback_logic.dart';
import '../playback_session.dart';

/// Position, buffered range and chapter marks. Click or drag to seek.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.session});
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
                              buffered: session.buffered,
                              duration: session.duration,
                              chapters: session.showChapterMarks ? session.chapterStarts : const [],
                              active: shown != null,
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
                                child: Text(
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

class _SeekPainter extends CustomPainter {
  const _SeekPainter({
    required this.position,
    required this.buffered,
    required this.duration,
    required this.chapters,
    required this.active,
  });

  final double position;
  final double buffered;
  final double duration;
  final List<double> chapters;
  final bool active;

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
    bar(x(buffered), const Color(0x59FFFFFF));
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
      active ? 8 : 6,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.position != position ||
      old.buffered != buffered ||
      old.duration != duration ||
      old.active != active ||
      old.chapters.length != chapters.length;
}
