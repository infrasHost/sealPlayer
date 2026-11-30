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
    this._client, {
    required this.itemId,
    required this.mediaSourceId,
    required this.playSessionId,
    required this.playMethod,
    required this.read,
    this.runTimeTicks,
    this.liveStreamId,
    this.now = DateTime.now,
  });

  static const interval = Duration(seconds: 10);

  final EmbyClient _client;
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
  bool _stopped = false;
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
    if (_stopped) return;
    final time = now();
    if (_last != null && time.difference(_last!) < interval) return;
    _last = time;
    if (_started) return _send(() => _client.reportPlaybackProgress(_info(ProgressEvent.timeUpdate)));
    await _send(() async {
      await _client.reportPlaybackStart(_info(null));
      _started = true;
    });
  }

  /// Reports a change the server should see at once: pause, seek, a track switch.
  Future<void> event(ProgressEvent event) async {
    if (!_started || _stopped) return;
    _last = now();
    await _send(() => _client.reportPlaybackProgress(_info(event)));
  }

  /// Ends the session on the server and saves the position. Sent once, and only after a start.
  Future<void> stopped({bool failed = false}) async {
    if (!_started || _stopped) return;
    _stopped = true;
    await _send(() => _client.reportPlaybackStopped(PlaybackStopInfo(
          itemId: itemId,
          mediaSourceId: mediaSourceId,
          playSessionId: playSessionId,
          positionTicks: secondsToTicks(read().position),
          liveStreamId: liveStreamId,
          failed: failed,
        )));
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
