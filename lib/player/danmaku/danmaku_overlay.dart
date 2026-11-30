// Draws danmaku over the video, in step with the playback position.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/pref.dart';
import '../../core/storage/secret.dart';
import '../playback_session.dart';
import 'danmaku_stage.dart';

final prefDanmakuOn = Pref<bool>('danmaku.on', false);
final prefDanmakuOpacity = Pref<double>('danmaku.opacity', 0.8);
final prefDanmakuScale = Pref<double>('danmaku.scale', 1);
final prefDanmakuSpeed = Pref<double>('danmaku.speed', 1);

/// Share of the picture height, from the top, that comments may use.
final prefDanmakuArea = Pref<double>('danmaku.area', 0.5);

/// Seconds added to the video time; positive shows comments earlier.
final prefDanmakuOffset = Pref<double>('danmaku.offset', 0);
final prefDanmakuMax = Pref<double>('danmaku.max', 100);
final prefDanmakuBold = Pref<bool>('danmaku.bold', false);
final prefDanmakuOutline = Pref<bool>('danmaku.outline', true);
final prefDanmakuKeywords = Pref<String>('danmaku.keywords', '');
final prefDanmakuBlockScroll = Pref<bool>('danmaku.blockScroll', false);
final prefDanmakuBlockTop = Pref<bool>('danmaku.blockTop', false);
final prefDanmakuBlockBottom = Pref<bool>('danmaku.blockBottom', false);
final prefDanmakuBlockColored = Pref<bool>('danmaku.blockColored', false);

final secretDandanplayAppId = Secret('dandanplay.appId');
final secretDandanplayAppSecret = Secret('dandanplay.appSecret');

final danmakuFilterProvider = Provider<DanmakuFilter>((ref) => (
      keywords: ref.watch(prefDanmakuKeywords.provider).split(RegExp(r'[,，\n]')),
      blockScroll: ref.watch(prefDanmakuBlockScroll.provider),
      blockTop: ref.watch(prefDanmakuBlockTop.provider),
      blockBottom: ref.watch(prefDanmakuBlockBottom.provider),
      blockColored: ref.watch(prefDanmakuBlockColored.provider),
    ));

const _baseFontSize = 25.0;

/// A thin dark edge on every side keeps comments readable on a bright picture.
const _outline = [
  Shadow(offset: Offset(1, 1), blurRadius: 1),
  Shadow(offset: Offset(-1, -1), blurRadius: 1),
  Shadow(offset: Offset(1, -1), blurRadius: 1),
  Shadow(offset: Offset(-1, 1), blurRadius: 1),
];

class DanmakuOverlay extends ConsumerStatefulWidget {
  const DanmakuOverlay({super.key, required this.session, required this.comments});
  final PlaybackSession session;

  /// Already filtered, in time order.
  final List<DanmakuComment> comments;

  @override
  ConsumerState<DanmakuOverlay> createState() => _DanmakuOverlayState();
}

class _DanmakuOverlayState extends ConsumerState<DanmakuOverlay> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late DanmakuStage _stage = DanmakuStage(widget.comments);
  final _time = ValueNotifier<double>(0);
  final _painters = Expando<TextPainter>();
  Size _size = Size.zero;

  /// The video position is reported a few times a second; between reports it is
  /// extrapolated from the wall clock so comments move every frame.
  double _basePosition = 0;
  Duration _baseElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(DanmakuOverlay old) {
    super.didUpdateWidget(old);
    if (!identical(old.comments, widget.comments)) _stage = DanmakuStage(widget.comments);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  TextPainter _painter(DanmakuComment comment) => _painters[comment] ??= TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 1,
        text: TextSpan(
          text: comment.text,
          style: TextStyle(
            fontFamily: 'MiSans',
            fontSize: _baseFontSize * ref.read(prefDanmakuScale.provider),
            fontWeight: ref.read(prefDanmakuBold.provider) ? FontWeight.w600 : FontWeight.w400,
            color: Color(0xFF000000 | comment.color),
            shadows: ref.read(prefDanmakuOutline.provider) ? _outline : null,
          ),
        ),
      )..layout();

  void _tick(Duration elapsed) {
    final session = widget.session;
    final moving = !session.paused && !session.buffering && !session.loading && !session.finished;
    var estimate = _basePosition + (elapsed - _baseElapsed).inMicroseconds / 1e6 * session.speed;
    if (!moving || (session.position - estimate).abs() > 0.4) {
      _basePosition = estimate = session.position;
      _baseElapsed = elapsed;
    }
    if (_size.isEmpty) return;
    final lineHeight = _baseFontSize * ref.read(prefDanmakuScale.provider) * 1.3;
    _stage.advance(
      estimate + ref.read(prefDanmakuOffset.provider),
      width: _size.width,
      lanes: (_size.height * ref.read(prefDanmakuArea.provider) / lineHeight).floor(),
      speed: scrollSpeed(_size.width, ref.read(prefDanmakuSpeed.provider)),
      maxOnScreen: ref.read(prefDanmakuMax.provider).round(),
      measure: (comment) => _painter(comment).width,
    );
    _time.value = estimate + ref.read(prefDanmakuOffset.provider);
  }

  @override
  Widget build(BuildContext context) {
    // Text built with the old size or weight is dropped when these change.
    ref.listen(prefDanmakuScale.provider, (_, _) => _restyle());
    ref.listen(prefDanmakuBold.provider, (_, _) => _restyle());
    ref.listen(prefDanmakuOutline.provider, (_, _) => _restyle());
    final scale = ref.watch(prefDanmakuScale.provider);
    return IgnorePointer(
      child: Opacity(
        opacity: ref.watch(prefDanmakuOpacity.provider),
        child: LayoutBuilder(
          builder: (context, constraints) {
            _size = constraints.biggest;
            return CustomPaint(
              size: _size,
              painter: _DanmakuPainter(
                stage: _stage,
                time: _time,
                speed: scrollSpeed(_size.width, ref.watch(prefDanmakuSpeed.provider)),
                lineHeight: _baseFontSize * scale * 1.3,
                painter: _painter,
              ),
            );
          },
        ),
      ),
    );
  }

  void _restyle() => setState(() => _stage = DanmakuStage(widget.comments));
}

class _DanmakuPainter extends CustomPainter {
  _DanmakuPainter({
    required this.stage,
    required this.time,
    required this.speed,
    required this.lineHeight,
    required this.painter,
  }) : super(repaint: time);

  final DanmakuStage stage;
  final ValueNotifier<double> time;
  final double speed;
  final double lineHeight;
  final TextPainter Function(DanmakuComment comment) painter;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    for (final item in stage.active) {
      final offset = switch (item.comment.mode) {
        DanmakuMode.scroll => Offset(size.width - (time.value - item.start) * speed, item.lane * lineHeight),
        DanmakuMode.top => Offset((size.width - item.width) / 2, item.lane * lineHeight),
        DanmakuMode.bottom => Offset((size.width - item.width) / 2, size.height - (item.lane + 1) * lineHeight),
      };
      painter(item.comment).paint(canvas, offset);
    }
  }

  @override
  bool shouldRepaint(_DanmakuPainter old) => old.stage != stage || old.speed != speed || old.lineHeight != lineHeight;
}
