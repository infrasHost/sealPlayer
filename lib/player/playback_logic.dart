// The rules of playback that need no player and no network, so they can be tested alone.
import '../core/emby/models/base_item.dart';
import '../core/emby/models/media_source_info.dart';
import '../core/emby/models/media_stream.dart';

/// mpv options fixed for the lifetime of a player. [wid] is the native video window.
Map<String, String> mpvOptions(int wid) => {
      'wid': '$wid',
      'vo': 'gpu-next',
      'gpu-api': 'd3d11',
      'gpu-context': 'd3d11',
      'hwdec': 'auto-safe',
      // HDR and Dolby Vision go to the display untouched when Windows HDR is on.
      'target-colorspace-hint': 'yes',
      'idle': 'yes',
      // Stay on the last frame; the session decides what the end of a file means.
      'keep-open': 'yes',
      // Flutter owns every key, click and the cursor.
      'osc': 'no',
      'input-default-bindings': 'no',
      'input-vo-keyboard': 'no',
      'input-cursor': 'no',
      'cursor-autohide': 'no',
      // Tracks come from Emby, never from files that happen to sit next to the URL.
      'sub-auto': 'no',
      'audio-file-auto': 'no',
      'user-agent': 'Seal Player/Windows',
      'network-timeout': '30',
      'stream-lavf-o': 'reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_delay_max=31',
      'cache': 'yes',
      'cache-secs': '30',
      'demuxer-max-bytes': '150MiB',
      'demuxer-max-back-bytes': '75MiB',
      'volume-max': '100',
      'screenshot-high-bit-depth': 'no',
    };

/// The version to play: the one the user picked last time for this item, else the server's first.
MediaSourceInfo chooseSource(List<MediaSourceInfo> sources, String? rememberedId) =>
    sources.where((s) => s.id == rememberedId).firstOrNull ?? sources.first;

/// The version, audio and subtitles chosen on the detail page for one playback.
///
/// A null audio or subtitle means the source's own default; a subtitle or secondary of -1
/// means off. Only the version is remembered across openings, by [PlaybackSession].
class PlaybackSelection {
  const PlaybackSelection({this.sourceId, this.audioIndex, this.subtitleIndex, this.secondaryIndex});

  final String? sourceId;
  final int? audioIndex;
  final int? subtitleIndex;
  final int? secondaryIndex;

  static const none = PlaybackSelection();

  bool get isEmpty => sourceId == null && audioIndex == null && subtitleIndex == null && secondaryIndex == null;

  Map<String, String> toQuery() => {
        'source': ?sourceId,
        if (audioIndex != null) 'audio': '$audioIndex',
        if (subtitleIndex != null) 'sub': '$subtitleIndex',
        if (secondaryIndex != null) 'sub2': '$secondaryIndex',
      };

  factory PlaybackSelection.fromQuery(Map<String, String> query) => PlaybackSelection(
        sourceId: query['source'],
        audioIndex: int.tryParse(query['audio'] ?? ''),
        subtitleIndex: int.tryParse(query['sub'] ?? ''),
        secondaryIndex: int.tryParse(query['sub2'] ?? ''),
      );
}

int? _validIndex(MediaSourceInfo source, int? index, bool Function(MediaStream stream) test) => index == null
    ? null
    : source.mediaStreams.where((s) => s.index == index && test(s)).firstOrNull?.index;

/// Turns [requested] into concrete tracks of [source]: a choice the source no longer has
/// falls back to the source's default. Subtitles stay off for -1 and follow the default for null.
({int? audio, int? subtitle, int? secondary}) resolveSelection(
  MediaSourceInfo source,
  PlaybackSelection requested,
) {
  final fallbackSubtitle = switch (source.defaultSubtitleStreamIndex) {
    final index? when index >= 0 => index,
    _ => null,
  };
  final audio = requested.audioIndex == null
      ? source.defaultAudioStreamIndex
      : _validIndex(source, requested.audioIndex, (s) => s.isAudio) ?? source.defaultAudioStreamIndex;
  final int? subtitle;
  if (requested.subtitleIndex == null) {
    subtitle = fallbackSubtitle;
  } else if (requested.subtitleIndex! < 0) {
    subtitle = null;
  } else {
    subtitle = _validIndex(source, requested.subtitleIndex, (s) => s.isSubtitle) ?? fallbackSubtitle;
  }
  final secondary = requested.secondaryIndex == null || requested.secondaryIndex! < 0
      ? null
      : _validIndex(source, requested.secondaryIndex, (s) => s.isSubtitle);
  return (audio: audio, subtitle: subtitle, secondary: secondary);
}

List<MediaStream> audioStreams(MediaSourceInfo source) => [
      for (final s in source.mediaStreams)
        if (s.isAudio) s,
    ];

List<MediaStream> subtitleStreams(MediaSourceInfo source) => [
      for (final s in source.mediaStreams)
        if (s.isSubtitle) s,
    ];

/// mpv numbers the tracks inside the file 1, 2, 3... per kind, in file order, which is
/// Emby's order with the external streams left out. Null for an external or unknown stream.
int? embeddedTrackId(MediaSourceInfo source, MediaStream stream) {
  if (stream.isExternal) return null;
  final sameKind = source.mediaStreams.where((s) => s.type == stream.type && !s.isExternal).toList();
  final position = sameKind.indexWhere((s) => s.index == stream.index);
  return position < 0 ? null : position + 1;
}

/// keep-open reports the end of the file for a dropped connection too. A real end is
/// near the known duration; anything earlier is a failure to recover from.
bool endedEarly({required double position, required double duration}) =>
    duration > 0 && position < duration * 0.9;

const maxRetries = 5;

/// Wait before reload number [attempt] (1-based): 1, 2, 4, 8, 8 seconds.
Duration retryDelay(int attempt) => Duration(seconds: 1 << (attempt - 1).clamp(0, 3));

/// The episode after [current] in [episodes] (a whole series in order), or null at the end.
BaseItem? nextEpisode(List<BaseItem> episodes, BaseItem current) {
  final index = episodes.indexWhere((e) => e.id == current.id);
  return index < 0 || index + 1 >= episodes.length ? null : episodes[index + 1];
}

BaseItem? previousEpisode(List<BaseItem> episodes, BaseItem current) {
  final index = episodes.indexWhere((e) => e.id == current.id);
  return index <= 0 ? null : episodes[index - 1];
}

/// Where "previous chapter" lands: the start of the current chapter, or of the one before
/// when playback is within its first 3 seconds. [starts] are chapter starts in seconds.
double? previousChapterStart(List<double> starts, double position) {
  final current = starts.lastIndexWhere((s) => s <= position);
  if (current < 0) return null;
  return position - starts[current] < 3 && current > 0 ? starts[current - 1] : starts[current];
}

double? nextChapterStart(List<double> starts, double position) =>
    starts.where((s) => s > position).firstOrNull;

/// `Title_01h02m03s.png`, with characters Windows forbids in file names replaced.
String screenshotName(String title, double position, String format) {
  final safe = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  final t = Duration(seconds: position.floor());
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${two(t.inHours)}h${two(t.inMinutes % 60)}m${two(t.inSeconds % 60)}s';
  return '${safe.isEmpty ? 'screenshot' : safe}_$stamp.$format';
}

/// `1:02:03` or `2:03`.
String formatPosition(double seconds) {
  final t = Duration(seconds: seconds.isFinite && seconds > 0 ? seconds.floor() : 0);
  final rest = '${(t.inMinutes % 60).toString().padLeft(t.inHours > 0 ? 2 : 1, '0')}:'
      '${(t.inSeconds % 60).toString().padLeft(2, '0')}';
  return t.inHours > 0 ? '${t.inHours}:$rest' : rest;
}

typedef SkipSegments = ({double? introStart, double? introEnd, double? creditsStart});

enum SkipKind { intro, credits }

/// Intro and credits marked by the server's intro detection, in seconds. The markers are
/// chapters with a `MarkerType` of IntroStart, IntroEnd or CreditsStart.
SkipSegments skipSegments(List<ChapterInfo> chapters) {
  double? at(String marker) {
    final found = chapters.where((c) => c.markerType.toLowerCase() == marker).lastOrNull;
    return found == null ? null : found.startPositionTicks / 10000000;
  }

  return (introStart: at('introstart'), introEnd: at('introend'), creditsStart: at('creditsstart'));
}

/// What can be skipped at [position]. A segment counts from a quarter second before its start,
/// so the offer is already up when playback reaches it.
SkipKind? skipAt(SkipSegments segments, double position, double duration) {
  final (:introStart, :introEnd, :creditsStart) = segments;
  if (introStart != null && introEnd != null && position >= introStart - 0.25 && position < introEnd) {
    return SkipKind.intro;
  }
  if (creditsStart != null && creditsStart > 0 && position >= creditsStart - 0.25 && position < duration) {
    return SkipKind.credits;
  }
  return null;
}

/// Options the app must control itself; the same names in the user's mpv options are ignored.
const reservedMpvOptions = {
  'wid', 'vo', 'gpu-api', 'gpu-context', 'idle', 'keep-open', 'osc', 'start', 'pause', //
  'input-default-bindings', 'input-vo-keyboard', 'input-cursor', 'cursor-autohide', 'input-conf',
  'input-ipc-server', 'include', 'config', 'config-dir', 'script', 'scripts', 'script-opts',
  'load-scripts', 'sub-auto', 'audio-file-auto', 'aid', 'sid', 'secondary-sid', 'volume', 'mute',
  'speed', 'http-header-fields', 'http-proxy', 'tls-verify',
};

/// Reads mpv.conf syntax: one `name=value` per line, `#` comments, a bare name for `yes`,
/// `no-name` for `no`. Profile sections are not supported and are reported in [ignored].
({Map<String, String> options, List<String> ignored}) parseMpvConf(String text) {
  final options = <String, String>{};
  final ignored = <String>[];
  for (final raw in text.split('\n')) {
    var line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    if (line.startsWith('[')) {
      ignored.add(line);
      continue;
    }
    if (line.startsWith('--')) line = line.substring(2);
    final equals = line.indexOf('=');
    var name = (equals < 0 ? line : line.substring(0, equals)).trim();
    var value = equals < 0 ? 'yes' : line.substring(equals + 1).trim();
    if (equals < 0 && name.startsWith('no-')) {
      name = name.substring(3);
      value = 'no';
    }
    if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
      value = value.substring(1, value.length - 1);
    }
    reservedMpvOptions.contains(name) ? ignored.add(name) : options[name] = value;
  }
  return (options: options, ignored: ignored);
}
