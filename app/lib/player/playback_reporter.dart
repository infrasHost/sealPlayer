/// Maps player events to Emby `Sessions/Playing*` reports. See docs/protocol.md
/// §4 for the event → endpoint table.
///
/// Cadence (Emby convention, no hard SDK constant):
///   - Start once on the first `file-loaded`.
///   - Progress on `TimeUpdate` throttled to [progressInterval] (~10s), and
///     immediately on pause/unpause/seek/track-change.
///   - Ping every [pingInterval] to keep transcode sessions alive.
///   - Stopped on `end-file` (or explicit [stop]).
///
/// PositionTicks = round(time_pos_seconds * 10,000,000). See ticks.dart.
library;

import 'dart:async';

import '../emby/emby_client.dart';
import '../emby/models/enums.dart';
import '../emby/models/playback_report.dart';
import '../emby/ticks.dart';
import 'player_events.dart';

/// Drives Emby playback reporting from a stream of [PlayerEvent]s.
///
/// One reporter instance corresponds to one playback session. Construct it with
/// the identifiers resolved during PlaybackInfo, feed it events via [handle]
/// (or attach it to a stream with [bind]), and call [dispose] when done.
class PlaybackReporter {
  PlaybackReporter({
    required EmbyClient client,
    required this.itemId,
    required this.mediaSourceId,
    required this.playSessionId,
    required this.playMethod,
    this.runTimeTicks,
    this.audioStreamIndex,
    this.subtitleStreamIndex,
    this.progressInterval = const Duration(seconds: 10),
    this.pingInterval = const Duration(seconds: 10),
  }) : _client = client;

  /// Mutable so a route / network change can retarget reports without
  /// rebuilding the reporter (or interrupting the running playback).
  EmbyClient _client;

  /// Send all subsequent Emby reports through [client]. Timers and the live
  /// playback state are kept as-is.
  void updateClient(EmbyClient client) => _client = client;
  final String itemId;
  final String mediaSourceId;
  final String playSessionId;
  final PlayMethod playMethod;
  final int? runTimeTicks;

  int? audioStreamIndex;
  int? subtitleStreamIndex;

  final Duration progressInterval;
  final Duration pingInterval;

  // Live playback state, updated as events arrive.
  double _positionSeconds = 0;
  bool _paused = false;
  bool _started = false;
  bool _stopped = false;
  DateTime _lastProgress = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pingTimer;
  StreamSubscription<PlayerEvent>? _sub;

  /// Attach to a parsed event stream. Convenience over calling [handle].
  void bind(Stream<PlayerEvent> events) {
    _sub = events.listen(handle, onDone: () => stop(failed: false));
  }

  /// Process one event, issuing Emby calls as needed. Fire-and-forget: network
  /// errors are swallowed so reporting never blocks playback (they're surfaced
  /// via [onError] if set).
  Future<void> handle(PlayerEvent event) async {
    switch (event.kind) {
      case PlayerEventKind.fileLoaded:
        if (event.timePos != null) _positionSeconds = event.timePos!;
        await _start();
        break;

      case PlayerEventKind.timePos:
        if (event.timePos != null) _positionSeconds = event.timePos!;
        await _maybeProgress();
        break;

      case PlayerEventKind.seek:
        if (event.timePos != null) _positionSeconds = event.timePos!;
        // Emby's ProgressEvent has no dedicated Seek; report the new position
        // immediately as a TimeUpdate (bypassing the throttle).
        await _progress(ProgressEvent.timeUpdate);
        break;

      case PlayerEventKind.pause:
        _paused = event.paused ?? _paused;
        await _progress(_paused ? ProgressEvent.pause : ProgressEvent.unpause);
        break;

      case PlayerEventKind.endFile:
        // A reporter created for a newly switched item can still see the
        // previous file's end-file (the player emits item-changed before mpv
        // unloads the old file). Nothing was started for us yet, so it is
        // not ours to stop.
        if (!_started) break;
        // mpv's end-file time_pos defaults to 0; only accept a newer, positive
        // position so the last known position (used by Stopped and the watched
        // fraction) is not wiped out.
        final endPos = event.timePos;
        if (endPos != null && endPos > 0 && endPos > _positionSeconds) {
          _positionSeconds = endPos;
        }
        // reason "error" marks a failed stop; everything else is a clean stop.
        await stop(failed: event.reason == 'error');
        break;

      case PlayerEventKind.audioTrack:
        if (event.embyIndex != null) {
          await reportAudioTrackChange(event.embyIndex!);
        }
        break;

      case PlayerEventKind.subtitleTrack:
        if (event.embyIndex != null) {
          await reportSubtitleTrackChange(event.embyIndex!);
        }
        break;

      case PlayerEventKind.secondarySubtitleTrack:
        await reportSecondarySubtitleTrackChange(event.embyIndex ?? -1);
        break;

      case PlayerEventKind.itemChanged:
      case PlayerEventKind.settingsChanged:
      case PlayerEventKind.windowChanged:
      case PlayerEventKind.routeChanged:
      // Diagnostics only: PlaybackService records the line and never maps it
      // to an Emby session call (in particular it must not look like a failed
      // stop the way end-file does).
      case PlayerEventKind.playbackError:
        // Handled by PlaybackService (reporter swap / preference persistence).
        break;

      case PlayerEventKind.startFile:
      case PlayerEventKind.speed:
      case PlayerEventKind.unknown:
        break;
    }
  }

  /// Report an audio track change (call when the shell drives track switching;
  /// the reference player switches tracks in-process, so this is optional).
  Future<void> reportAudioTrackChange(int embyIndex) async {
    audioStreamIndex = embyIndex;
    await _progress(ProgressEvent.audioTrackChange);
  }

  Future<void> reportSubtitleTrackChange(int embyIndex) async {
    subtitleStreamIndex = embyIndex < 0 ? null : embyIndex;
    await _progress(ProgressEvent.subtitleTrackChange);
  }

  Future<void> reportSecondarySubtitleTrackChange(int embyIndex) async {
    // Emby's progress model has one subtitle index. Keep the primary index and
    // still send a structured change event for observability.
    await _progress(ProgressEvent.subtitleTrackChange);
  }

  /// Emit the final Stopped report and tear down timers. Idempotent.
  Future<void> stop({required bool failed}) async {
    if (_stopped) return;
    _stopped = true;
    _pingTimer?.cancel();
    await _sub?.cancel();
    // Never report Stopped for a session Emby never saw start.
    if (!_started) return;
    try {
      await _client.reportPlaybackStopped(PlaybackStopInfo(
        itemId: itemId,
        mediaSourceId: mediaSourceId,
        playSessionId: playSessionId,
        positionTicks: secondsToTicks(_positionSeconds),
        failed: failed,
      ));
    } catch (e) {
      onError?.call(e);
    }
  }

  Future<void> dispose() async {
    _pingTimer?.cancel();
    await _sub?.cancel();
  }

  /// Optional error sink; reporting errors are non-fatal to playback.
  void Function(Object error)? onError;

  /// Whether a Start report has been issued for this session.
  bool get started => _started;

  /// Last known playback position in seconds.
  double get positionSeconds => _positionSeconds;

  // --- internals -------------------------------------------------------------

  PlaybackProgressInfo _info({ProgressEvent? eventName}) =>
      PlaybackProgressInfo(
        itemId: itemId,
        mediaSourceId: mediaSourceId,
        playSessionId: playSessionId,
        playMethod: playMethod,
        positionTicks: secondsToTicks(_positionSeconds),
        isPaused: _paused,
        audioStreamIndex: audioStreamIndex,
        subtitleStreamIndex: subtitleStreamIndex,
        runTimeTicks: runTimeTicks,
        eventName: eventName,
      );

  Future<void> _start() async {
    if (_started || _stopped) return;
    try {
      await _client.reportPlaybackStart(_info());
    } catch (e) {
      // Stay unstarted: a later file-loaded / time-pos retries the Start, and
      // the ping timer must not run until Emby has actually seen a Start.
      onError?.call(e);
      return;
    }
    _started = true;
    _lastProgress = DateTime.now();
    _startPingTimer();
  }

  Future<void> _maybeProgress() async {
    if (_stopped) return;
    if (!_started) {
      // A Start that failed earlier is retried on the next position tick.
      await _start();
      return;
    }
    final now = DateTime.now();
    if (now.difference(_lastProgress) < progressInterval) return;
    await _progress(ProgressEvent.timeUpdate);
  }

  Future<void> _progress(ProgressEvent eventName) async {
    if (!_started || _stopped) return;
    _lastProgress = DateTime.now();
    try {
      await _client.reportPlaybackProgress(_info(eventName: eventName));
    } catch (e) {
      onError?.call(e);
    }
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(pingInterval, (_) async {
      if (_stopped) return;
      try {
        await _client.reportPlaybackPing(playSessionId);
      } catch (e) {
        onError?.call(e);
      }
    });
  }
}
