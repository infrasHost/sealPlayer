/// Parses the `HILLS_MPV_EVENT:` lines emitted by the player process (via the
/// injected reporter.lua) into typed Dart events. See docs/protocol.md §3.
///
/// The player writes one compact JSON object per line, prefixed with
/// [kEventPrefix]. Non-matching stdout lines (mpv logs) are ignored.
library;

import 'dart:convert';

/// The line prefix reporter.lua uses. Kept identical to the reference impl so
/// the two can be diffed.
const String kEventPrefix = 'HILLS_MPV_EVENT:';

/// The kind of player event, matching reporter.lua's `event` field.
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

  /// The full decoded JSON, for fields we don't model explicitly.
  final Map<String, dynamic> raw;

  /// Parse a single stdout line. Returns null if it is not an event line or is
  /// malformed.
  static PlayerEvent? tryParse(String line) {
    if (!line.startsWith(kEventPrefix)) return null;
    final jsonPart = line.substring(kEventPrefix.length).trim();
    if (jsonPart.isEmpty) return null;

    late final Map<String, dynamic> map;
    try {
      final decoded = jsonDecode(jsonPart);
      if (decoded is! Map<String, dynamic>) return null;
      map = decoded;
    } catch (_) {
      return null;
    }

    return PlayerEvent(
      kind: PlayerEventKind.fromWire(map['event'] as String?),
      timePos: _asDouble(map['time_pos']),
      playlistPos: _asInt(map['playlist_pos']),
      paused: map['paused'] as bool?,
      speed: _asDouble(map['speed']),
      reason: map['reason'] as String?,
      mediaTitle: map['media_title'] as String?,
      path: map['path'] as String?,
      embyIndex: _asInt(map['emby_index'] ?? map['embyIndex']),
      raw: map,
    );
  }

  static double? _asDouble(dynamic v) => v is num ? v.toDouble() : null;

  static int? _asInt(dynamic v) => v is num ? v.toInt() : null;
}

/// Transforms a stream of raw stdout lines into parsed [PlayerEvent]s, dropping
/// non-event lines.
Stream<PlayerEvent> parsePlayerEvents(Stream<String> lines) async* {
  await for (final line in lines) {
    final event = PlayerEvent.tryParse(line);
    if (event != null) yield event;
  }
}
