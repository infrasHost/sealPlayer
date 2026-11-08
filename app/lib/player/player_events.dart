/// Parses the `HILLS_MPV_EVENT:` lines emitted by the player process (from its
/// single C++ ShellReporter) into typed Dart events. See docs/protocol.md §3.
///
/// The player writes one compact JSON object per line, prefixed with
/// [kEventPrefix]. Non-matching stdout lines (mpv logs) are ignored.
library;

import 'dart:convert';

/// The line prefix ShellReporter uses. Kept identical to the reference impl so
/// the two can be diffed.
const String kEventPrefix = 'HILLS_MPV_EVENT:';

/// The kind of player event, matching ShellReporter's `event` field.
enum PlayerEventKind {
  startFile('start-file'),
  fileLoaded('file-loaded'),
  seek('seek'),
  endFile('end-file'),
  timePos('time-pos'),
  pause('pause'),
  speed('speed'),
  audioTrack('audio-track'),
  subtitleTrack('subtitle-track'),
  secondarySubtitleTrack('secondary-subtitle-track'),
  itemChanged('item-changed'),
  settingsChanged('settings-changed'),
  windowChanged('window-changed'),
  routeChanged('route-changed'),
  /// Structured, redacted load/URL/decode diagnostics emitted by the native
  /// player (docs/protocol.md §3.3). Not an Emby reporting event.
  playbackError('playback-error'),
  unknown('');

  const PlayerEventKind(this.wire);
  final String wire;

  static PlayerEventKind fromWire(String? value) {
    for (final k in PlayerEventKind.values) {
      if (k.wire == value) return k;
    }
    return PlayerEventKind.unknown;
  }
}

/// A parsed player event. Fields are populated per-kind (see the table in
/// docs/protocol.md §3.2); absent fields stay null.
class PlayerEvent {
  const PlayerEvent({
    required this.kind,
    this.timePos,
    this.playlistPos,
    this.paused,
    this.speed,
    this.reason,
    this.mediaTitle,
    this.path,
    this.embyIndex,
    this.itemId,
    this.mediaSourceId,
    this.playSessionId,
    this.playMethod,
    this.runTimeTicks,
    this.audioStreamIndex,
    this.subtitleStreamIndex,
    this.stage,
    this.code,
    this.mpvError,
    this.message,
    this.attempt,
    this.maxAttempts,
    this.elapsedMs,
    this.url,
    this.displayKind,
    this.doviSoftwareDecode,
    this.hwdec,
    this.raw = const {},
  });

  final PlayerEventKind kind;

  /// Playback position in seconds (double), when present.
  final double? timePos;
  final int? playlistPos;

  /// Only on `pause` events.
  final bool? paused;

  /// Only on `speed` events.
  final double? speed;

  /// Only on `end-file`: mpv reason (`eof`, `stop`, `quit`, `error`, ...).
  final String? reason;

  /// Only on `file-loaded`.
  final String? mediaTitle;
  final String? path;

  /// Emby stream index for runtime audio/subtitle selection events.
  final int? embyIndex;

  /// Only on `item-changed`: identifiers of the item the player switched to
  /// (episode / version change driven from inside the player). The shell
  /// finishes the previous Emby session and starts a new one from these.
  final String? itemId;
  final String? mediaSourceId;
  final String? playSessionId;
  final String? playMethod;
  final int? runTimeTicks;
  final int? audioStreamIndex;
  final int? subtitleStreamIndex;

  // --- `playback-error` diagnostics (docs/protocol.md §3.3) ----------------

  /// Where the failure happened: url-build / playback-info / load / buffer /
  /// end-file.
  final String? stage;

  /// Machine-readable reason, e.g. load_timeout / stall_timeout /
  /// end_file_error / load_failed_giveup. `load_started` is the baseline
  /// snapshot, logged as `[load-started]` rather than a failure.
  final String? code;

  /// mpv's end-file error (ShellReporter stringifies mpv_error_string()).
  final String? mpvError;

  /// Redacted, user-facing explanation; never contains an access token.
  final String? message;
  final int? attempt;
  final int? maxAttempts;
  final int? elapsedMs;

  /// Redacted playback URL (secret query values replaced with `***`).
  final String? url;
  final String? displayKind;
  final bool? doviSoftwareDecode;
  final String? hwdec;

  /// First video stream snapshot plus `fields_present`; a missing `DvProfile`
  /// here means the shell's MediaStream model dropped it.
  Map<String, dynamic> get video {
    final value = raw['video'];
    return value is Map<String, dynamic> ? value : const {};
  }

  /// The full decoded JSON, for fields we don't model explicitly.
  final Map<String, dynamic> raw;

  /// Only on `settings-changed`: playbackOptions keys the user changed inside
  /// the player (subtitle appearance), to be persisted by the shell.
  /// `route-changed`: the server route the player switched to.
  String? get routeId {
    final value = raw['route_id'];
    return value is String ? value : null;
  }

  String? get routeUrl {
    final value = raw['url'];
    return value is String ? value : null;
  }

  Map<String, dynamic> get changedSettings {
    final settings = raw['settings'];
    return settings is Map<String, dynamic> ? settings : const {};
  }

  /// Parse a single stdout line. Returns null if it is not an event line or is
  /// malformed.
  static PlayerEvent? tryParse(String line) {
    if (!line.startsWith(kEventPrefix)) return null;
    final jsonPart = line.substring(kEventPrefix.length).trim();
    if (jsonPart.isEmpty) return null;

    try {
      final decoded = jsonDecode(jsonPart);
      if (decoded is! Map<String, dynamic>) return null;
      final map = decoded;
      // The whole construction is guarded: a field with an unexpected type
      // must never throw into the event stream (that would stall the session).
      return PlayerEvent(
        kind: PlayerEventKind.fromWire(_asString(map['event'])),
        timePos: _asDouble(map['time_pos']),
        playlistPos: _asInt(map['playlist_pos']),
        paused: _asBool(map['paused']),
        speed: _asDouble(map['speed']),
        reason: _asString(map['reason']),
        mediaTitle: _asString(map['media_title']),
        path: _asString(map['path']),
        embyIndex: _asInt(map['emby_index'] ?? map['embyIndex']),
        itemId: _asString(map['item_id']),
        mediaSourceId: _asString(map['media_source_id']),
        playSessionId: _asString(map['play_session_id']),
        playMethod: _asString(map['play_method']),
        runTimeTicks: _asInt(map['run_time_ticks']),
        audioStreamIndex: _asInt(map['audio_index']),
        subtitleStreamIndex: _asInt(map['subtitle_index']),
        stage: _asString(map['stage']),
        code: _asString(map['code']),
        mpvError: _asString(map['mpv_error'] ?? map['error']),
        message: _asString(map['message']),
        attempt: _asInt(map['attempt']),
        maxAttempts: _asInt(map['max_attempts']),
        elapsedMs: _asInt(map['elapsed_ms']),
        url: _asString(map['url']),
        displayKind: _asString(map['display_kind']),
        doviSoftwareDecode: _asBool(map['dovi_software_decode']),
        hwdec: _asString(map['hwdec']),
        raw: map,
      );
    } catch (_) {
      // Malformed JSON or a shape we cannot model: drop just this line.
      return null;
    }
  }

  static double? _asDouble(dynamic v) => v is num ? v.toDouble() : null;

  static int? _asInt(dynamic v) => v is num ? v.toInt() : null;

  static bool? _asBool(dynamic v) => v is bool ? v : null;

  static String? _asString(dynamic v) => v is String ? v : null;
}

/// Transforms a stream of raw stdout lines into parsed [PlayerEvent]s, dropping
/// non-event lines.
Stream<PlayerEvent> parsePlayerEvents(Stream<String> lines) async* {
  await for (final line in lines) {
    final event = PlayerEvent.tryParse(line);
    if (event != null) yield event;
  }
}
