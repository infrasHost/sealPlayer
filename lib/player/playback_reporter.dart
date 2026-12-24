// Tells the Emby server what is playing, so it can show the session and save the resume point.
import '../core/emby/emby_client.dart';
import '../core/emby/models/enums.dart';
import '../core/emby/models/playback_report.dart';
import '../core/emby/ticks.dart';
import '../core/log/app_log.dart';

typedef ReportState = ({
  double position,
  bool paused,
  bool muted,
  int volume,
  double speed,
  int? audioIndex,
  int? subtitleIndex,
});

/// Reports one play of one item. Make a new one for every item or version.
class PlaybackReporter {
  PlaybackReporter(
    EmbyClient client, {
    required this.itemId,
    required this.mediaSourceId,
    required this.playSessionId,
    required this.playMethod,
    required this.read,
    this.runTimeTicks,
    this.liveStreamId,
    this.now = DateTime.now,
  }) : _client = client;

  static const interval = Duration(seconds: 10);

  EmbyClient _client;
  void switchClient(EmbyClient client) => _client = client;
  final String itemId;
  final String mediaSourceId;
  final String playSessionId;
  final PlayMethod playMethod;
  final int? runTimeTicks;

  /// Set for live TV. The stop report carrying it makes the server close the stream.
  final String? liveStreamId;

  /// The player's state at the moment of a report.
  final ReportState Function() read;
  final DateTime Function() now;

  bool _started = false;
  Future<void>? _starting;
  Future<void>? _stopping;
  Future<void> _inFlight = Future<void>.value();
  DateTime? _last;

  PlaybackProgressInfo _info(ProgressEvent? event) {
    final state = read();
    return PlaybackProgressInfo(
      itemId: itemId,
      mediaSourceId: mediaSourceId,
      playSessionId: playSessionId,
      playMethod: playMethod,
      positionTicks: secondsToTicks(state.position),
      isPaused: state.paused,
      isMuted: state.muted,
      volumeLevel: state.volume,
      playbackRate: state.speed,
      audioStreamIndex: state.audioIndex,
      subtitleStreamIndex: state.subtitleIndex,
      runTimeTicks: runTimeTicks,
      liveStreamId: liveStreamId,
      eventName: event,
    );
  }

  /// Call on every position change. Sends the start report first, and again until it
  /// succeeds; after that, a progress report every [interval].
  Future<void> tick() async {
    if (_stopping != null) return;
    if (_starting != null) return _starting!;
    final time = now();
    if (_last != null && time.difference(_last!) < interval) return;
    _last = time;
    if (_started) {
      final info = _info(ProgressEvent.timeUpdate);
      return _enqueue(() => _client.reportPlaybackProgress(info));
    }
    _starting = _enqueue(() async {
      await _client.reportPlaybackStart(_info(null));
      _started = true;
    });
    await _starting;
    _starting = null;
  }

  /// Reports a change the server should see at once: pause, seek, a track switch.
  Future<void> event(ProgressEvent event) async {
    if (!_started || _stopping != null) return;
    _last = now();
    final info = _info(event);
    await _enqueue(() => _client.reportPlaybackProgress(info));
  }

  /// Ends the session on the server and saves the position. Sent once, and only after a start
  /// and any in-flight progress reports have completed.
  Future<void> stopped({bool failed = false}) {
    if (!_started && _starting == null) return Future.value();
    if (_stopping != null) return _stopping!;
    final stop = PlaybackStopInfo(
      itemId: itemId,
      mediaSourceId: mediaSourceId,
      playSessionId: playSessionId,
      positionTicks: secondsToTicks(read().position),
      liveStreamId: liveStreamId,
      failed: failed,
    );
    return _stopping = _enqueue(() async {
      if (_started) await _client.reportPlaybackStopped(stop);
    });
  }

  /// Serializes reports so an older progress request cannot overwrite a later event or stop.
  Future<void> _enqueue(Future<void> Function() request) {
    final next = _inFlight.then((_) => _send(request));
    _inFlight = next;
    return next;
  }

  /// A failed report must never interrupt playback.
  Future<void> _send(Future<void> Function() request) async {
    try {
      await request();
    } on Object catch (error) {
      AppLog.error('playback report failed', error);
    }
  }
}
