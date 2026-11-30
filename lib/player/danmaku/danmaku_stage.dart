// Danmaku without any drawing or network: the comment model, filtering, and which comment
// goes on which lane at what time.
import 'dart:math';

enum DanmakuMode { scroll, top, bottom }

class DanmakuComment {
  const DanmakuComment({required this.time, required this.text, this.mode = DanmakuMode.scroll, this.color = 0xFFFFFF});

  /// Seconds from the start of the video.
  final double time;
  final String text;
  final DanmakuMode mode;

  /// RGB.
  final int color;

  /// One entry of dandanplay's `comments`: `{"p": "time,mode,color,userId", "m": "text"}`.
  /// Null when the entry cannot be shown.
  static DanmakuComment? fromJson(Map<String, dynamic> json) {
    final parts = '${json['p']}'.split(',');
    final time = double.tryParse(parts[0]);
    final text = '${json['m'] ?? ''}'.trim();
    if (time == null || text.isEmpty) return null;
    return DanmakuComment(
      time: time,
      text: text,
      mode: switch (parts.length > 1 ? parts[1] : '') { '4' => DanmakuMode.bottom, '5' => DanmakuMode.top, _ => DanmakuMode.scroll },
      color: (parts.length > 2 ? int.tryParse(parts[2]) : null) ?? 0xFFFFFF,
    );
  }
}

typedef DanmakuFilter = ({
  List<String> keywords,
  bool blockScroll,
  bool blockTop,
  bool blockBottom,
  bool blockColored,
});

/// Comments the user wants to see, in time order.
List<DanmakuComment> filterDanmaku(Iterable<DanmakuComment> comments, DanmakuFilter filter) {
  final keywords = [
    for (final keyword in filter.keywords)
      if (keyword.trim().isNotEmpty) keyword.trim().toLowerCase(),
  ];
  return [
    for (final comment in comments)
      if (!(switch (comment.mode) {
            DanmakuMode.scroll => filter.blockScroll,
            DanmakuMode.top => filter.blockTop,
            DanmakuMode.bottom => filter.blockBottom,
          } ||
          filter.blockColored && comment.color != 0xFFFFFF ||
          keywords.any(comment.text.toLowerCase().contains)))
        comment,
  ]..sort((a, b) => a.time.compareTo(b.time));
}

class DanmakuItem {
  DanmakuItem(this.comment, this.start, this.lane, this.width);
  final DanmakuComment comment;

  /// Video time at which it appeared.
  final double start;
  final int lane;
  final double width;
}

/// How long a top or bottom comment stays.
const pinnedSeconds = 4.0;

/// Free space kept between two comments on one scrolling lane.
const _gap = 48.0;

/// Pixels per second of video for scrolling comments on a stage [width] wide.
double scrollSpeed(double width, double factor) => max(40, width / 8) * factor;

/// Decides what is on screen. Feed it the video time every frame with [advance].
class DanmakuStage {
  DanmakuStage(this.comments);

  /// Sorted by time.
  final List<DanmakuComment> comments;
  final active = <DanmakuItem>[];

  /// Per mode, the video time at which each lane can take another comment.
  final _free = {for (final mode in DanmakuMode.values) mode: <double>[]};
  int _next = 0;
  double _time = double.negativeInfinity;

  /// Moves to [time]. [lanes] is how many text lines fit the display area, [speed] is from
  /// [scrollSpeed], [measure] gives the drawn width of a comment.
  void advance(
    double time, {
    required double width,
    required int lanes,
    required double speed,
    required int maxOnScreen,
    required double Function(DanmakuComment comment) measure,
  }) {
    // A seek: start clean rather than dumping everything in between on screen.
    if (time < _time - 0.5 || time > _time + 3) {
      active.clear();
      for (final lanes in _free.values) {
        lanes.clear();
      }
      _next = comments.indexWhere((c) => c.time > time - 0.5);
      if (_next < 0) _next = comments.length;
    }
    _time = time;
    active.removeWhere((item) => item.comment.mode == DanmakuMode.scroll
        ? (time - item.start) * speed > width + item.width
        : time - item.start > pinnedSeconds);
    while (_next < comments.length && comments[_next].time <= time) {
      final comment = comments[_next++];
      if (active.length >= maxOnScreen) continue;
      final free = _free[comment.mode]!;
      while (free.length < lanes) {
        free.add(double.negativeInfinity);
      }
      final lane = free.take(lanes).toList().indexWhere((until) => until <= time);
      // No room: the comment is dropped, never stacked on top of another.
      if (lane < 0) continue;
      final textWidth = measure(comment);
      free[lane] = time + (comment.mode == DanmakuMode.scroll ? (textWidth + _gap) / speed : pinnedSeconds);
      active.add(DanmakuItem(comment, time, lane, textWidth));
    }
  }
}

/// The episode of [episodes] (dandanplay's list for one anime) that is episode [number].
/// dandanplay numbers specials as "S1", "C1"; those never match a regular episode.
int? matchEpisodeId(List<({int id, String number})> episodes, int? number) {
  if (episodes.isEmpty) return null;
  if (number == null) return episodes.first.id;
  return episodes.where((e) => int.tryParse(e.number) == number).firstOrNull?.id;
}
