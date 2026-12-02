import 'package:fluent_ui/fluent_ui.dart';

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

  double _at(double dx, double width) =>
      (dx / width).clamp(0.0, 1.0) * widget.session.duration;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final shown = _drag ?? _hover;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onHover: (event) => setState(() => _hover = _at(event.localPosition.dx, width)),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => session.seek(_at(details.localPosition.dx, width)),
            onHorizontalDragStart: (details) => setState(() => _drag = _at(details.localPosition.dx, width)),
            onHorizontalDragUpdate: (details) => setState(() => _drag = _at(details.localPosition.dx, width)),
            onHorizontalDragEnd: (_) {
              session.seek(_drag!);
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
                        chapters: session.chapterStarts,
                        active: shown != null,
                      ),
                    ),
                  ),
                  if (shown != null && session.duration > 0)
                    Positioned(
                      left: (shown / session.duration * width - 28).clamp(0.0, (width - 56).clamp(0.0, width)),
                      bottom: 26,
                      child: Container(
                        width: 56,
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xE6000000),
                          borderRadius: BorderRadius.circular(SealRadius.sm),
                        ),
                        child: Text(
                          formatPosition(shown),
                          style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                      ),
                    ),
                ],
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
    double x(double seconds) => duration <= 0 ? 0 : (seconds / duration).clamp(0.0, 1.0) * size.width;
    void bar(double to, Color color) => canvas.drawRRect(
          RRect.fromLTRBR(0, y - thickness / 2, to, y + thickness / 2, Radius.circular(thickness / 2)),
          Paint()..color = color,
        );
    bar(size.width, const Color(0x40FFFFFF));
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
    canvas.drawCircle(Offset(x(position), y), active ? 8 : 6, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.position != position ||
      old.buffered != buffered ||
      old.duration != duration ||
      old.active != active ||
      old.chapters.length != chapters.length;
}
