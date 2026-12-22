// The rules of playback that need no player and no network, so they can be tested alone.
import '../core/emby/models/base_item.dart';
import '../core/emby/models/media_source_info.dart';
import '../core/emby/models/media_stream.dart';

enum VideoZoom {
  fit, fill, stretch, wide('16:9'), standard('4:3'), cinema('2.35:1');

  const VideoZoom([this.ratio]);
  final String? ratio;

  Map<String, String> get properties => {
    'panscan': this == fill ? '1' : '0',
    'keepaspect': this == stretch ? 'no' : 'yes',
    'video-aspect-override': ratio ?? '-1',
  };
}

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
      'config': 'no',
      'load-scripts': 'no',
      'ytdl': 'no',
      'access-references': 'no',
      'ordered-chapters': 'no',
      'autoload-files': 'no',
      'tls-verify': 'yes',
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

/// An explicit choice for this item wins. Otherwise try each rule against all
/// versions in order, then fall back to the server's first version.
MediaSourceInfo chooseSource(List<MediaSourceInfo> sources, String? rememberedId, {String rules = ''}) {
  final remembered = sources.where((s) => s.id == rememberedId).firstOrNull;
  if (remembered != null) return remembered;
  for (final line in rules.split('\n')) {
    final rule = line.trim();
    if (rule.isEmpty) continue;
    final delimited = rule.length >= 2 && rule.startsWith('/') && rule.endsWith('/');
    final pattern = delimited ? rule.substring(1, rule.length-1) : rule;
    if (pattern.isEmpty) continue;
    if (!delimited) {
      final literal = rule.toLowerCase();
      final match = sources.where((source) => source.name?.toLowerCase().contains(literal) == true).firstOrNull;
      if (match != null) return match;
    }
    try {
      final regex = RegExp(pattern, caseSensitive: false);
      final match = sources.where((source) => regex.hasMatch(source.name ?? '')).firstOrNull;
      if (match != null) return match;
    } on FormatException {
      // A malformed expression cannot stop the remaining priorities.
    }
  }
  return sources.first;
}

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
  PlaybackSelection requested, {String secondaryLanguage = ''}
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
  final index = requested.secondaryIndex;
  final secondary = index == null
      ? _preferredSubtitle(source, subtitle, secondaryLanguage)
      : index < 0 || index == subtitle ? null : _validIndex(source,index,(s)=>s.isSubtitle);
  return (audio: audio, subtitle: subtitle, secondary: secondary);
}

int? _preferredSubtitle(MediaSourceInfo source, int? primary, String language) {
  if (language.isEmpty) return null;
  int? genericChinese;
  for (final stream in source.subtitleStreams) {
    if (stream.index == primary || stream.index < 0) continue;
    final text = [stream.language,stream.displayLanguage,stream.title,stream.displayTitle]
        .whereType<String>().join(' ').toLowerCase().replaceAll('_','-');
    if (language == 'zh-CN' || language == 'zh-TW') {
      final simplified = RegExp(r'简|簡|chs|hans|zh-cn|zh-sg|simplified').hasMatch(text);
      final traditional = RegExp(r'繁|cht|hant|zh-tw|zh-hk|traditional').hasMatch(text);
      if (language == 'zh-CN' ? simplified : traditional) return stream.index;
      if (!simplified && !traditional && RegExp(r'中文|汉语|漢語|chinese|\b(zh|chi|zho|cmn)\b').hasMatch(text)) {
        genericChinese ??= stream.index;
      }
      continue;
    }
    final pattern = switch(language) {
      'en' => r'\b(en|eng|english)\b|英[语語文]',
      'ja' => r'\b(ja|jpn|japanese)\b|日本語|日[语語文]',
      'ko' => r'\b(ko|kor|korean)\b|한국어|韩语|韓語',
      _ => null,
    };
    if (pattern != null && RegExp(pattern).hasMatch(text)) return stream.index;
  }
  return genericChinese;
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

/// Retries and version switches are part of the same viewing.
class WatchedProgress {
  bool _sent = false;

  void reset() => _sent = false;

  bool reached(double position, double duration, double percent, {bool ended = false}) {
    if (_sent || !ended && !(duration > 0 && position * 100 >= duration * percent)) return false;
    _sent = true;
    return true;
  }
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

/// An automatic jump is consumed once per viewing. Dragging back over a
/// marker (or deliberately landing inside it) opts out for that segment.
class AutoSkip {
  final _handled = <SkipKind>{};

  void manualSeek(SkipSegments segments, double from, double to, double duration) {
    final landed = skipAt(segments,to,duration);
    if (landed != null) _handled.add(landed);
    if (to >= from) return;
    if (segments.introStart case final start? when from >= start && to <= start) _handled.add(SkipKind.intro);
    if (segments.creditsStart case final start? when from >= start && to <= start) _handled.add(SkipKind.credits);
  }

  bool take(SkipKind kind) => _handled.add(kind);
}

/// Options the app must control itself, plus their aliases. User entries with these names are
/// ignored. Besides the app's own settings this keeps out everything that can change the network,
/// the TLS trust, scripts, external readers or raw low-level option values behind its back.
const reservedMpvOptions = {
  // Window, output and event flow.
  'wid', 'vo', 'gpu-api', 'gpu-context', 'idle', 'keep-open', 'osc', 'start', 'pause', //
  'input-default-bindings', 'input-vo-keyboard', 'input-cursor', 'cursor-autohide',
  // Scripts and input configuration.
  'input-conf', 'input-ipc-server', 'include', 'config', 'config-dir', 'script', 'scripts',
  'script-opts', 'script-dir', 'load-scripts', 'load-auto-profiles',
  // Network, TLS and buffering.
  'user-agent', 'network-timeout', 'http-proxy', 'http-header-fields', 'http-cookie-file', //
  'tls-verify', 'tls-ca-file', 'tls-client-cert', 'tls-client-key', 'force-seekable',
  'cache', 'cache-secs', 'cache-pause', 'demuxer-max-bytes', 'demuxer-max-back-bytes',
  'demuxer-readahead-secs', 'stream-lavf-o', 'demuxer-lavf-o',
  // External readers: sidecar files, extra files and yt-dlp.
  'sub-auto', 'sub-file', 'sub', 'sub-file-paths', 'sub-paths', 'audio-file', 'audiofile', //
  'audio-file-auto', 'audio-file-paths', 'external-file', 'ytdl', 'ytdl-format',
  // Raw low-level values, files and filters.
  'vf', 'af', 'lavfi-complex', 'vd-lavf-o', 'ad-lavf-o', 'glsl-shader', 'glsl-shaders', //
  'icc-profile', 'icc-profile-auto',
  // Tracks, transport and app settings.
  'aid', 'sid', 'secondary-sid', 'volume', 'volume-max', 'mute', 'speed', 'audio-device', //
  'audio-spdif', 'audio-exclusive', 'sub-fonts-dir', 'screenshot-high-bit-depth',
};

final _plainRe = RegExp(r'[$%{}~]');
final _tokenRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
final _scalerRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:=-]*$');
final _fontNameRe = RegExp(r'^[^\\/:*?"<>|$%{}~@]+$');
final _colorRe = RegExp(r'^#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$');
final _channelsRe = RegExp(r'^[A-Za-z0-9.]+$');
final _aspectRe = RegExp(r'^(?:\d+(?:\.\d+)?(?::\d+(?:\.\d+)?)?|-1)$');
final _assStyleRe = RegExp(r'^[A-Za-z0-9 _.,+&#=:()\[\]-]+$');

bool _flag(String v) => const {'yes', 'no', 'true', 'false', '1', '0'}.contains(v);
bool _number(String v) => double.tryParse(v)?.isFinite ?? false;
bool _count(String v) => int.tryParse(v) != null;
bool _yesNoAuto(String v) => const {'yes', 'no', 'auto'}.contains(v);
bool _token(String v) => _tokenRe.hasMatch(v);
bool _scaler(String v) => _scalerRe.hasMatch(v);
bool _fontName(String v) => _fontNameRe.hasMatch(v);
bool _color(String v) => _colorRe.hasMatch(v);
bool _channels(String v) => _channelsRe.hasMatch(v);
bool _aspect(String v) => _aspectRe.hasMatch(v);
bool _assStyle(String v) => _assStyleRe.hasMatch(v);
bool _rotate(String v) {
  if (v == 'no') return true;
  final n = int.tryParse(v);
  return n != null && n >= 0 && n < 360;
}
bool _autoNumber(String v) => v == 'auto' || _number(v);

/// The options a user may tune. Only values that cannot smuggle in a file, filter or external
/// loader: flags, numbers, enums, colours and plain font names. The app's own settings still apply
/// as defaults; a whitelisted name merely lets the user override one.
final _safeMpvValues = <String, bool Function(String)>{
  // Picture: debanding, scaling, interpolation, colour and HDR.
  'deband': _flag, 'deband-iterations': _count, 'deband-range': _count, 'deband-grain': _number, //
  'deband-threshold': _number, 'scale': _scaler, 'cscale': _scaler, 'dscale': _scaler,
  'tscale': _scaler, 'interpolation': _flag, 'video-sync': _token,
  'video-sync-max-video-change': _number, 'video-sync-max-audio-change': _number,
  'video-sync-max-factor': _number, 'brightness': _number, 'contrast': _number,
  'saturation': _number, 'gamma': _number, 'hue': _number, 'deinterlace': _yesNoAuto,
  'deinterlace-mode': _token, 'deinterlace-field-parity': _token, 'panscan': _number,
  'window-scale': _number, 'border': _flag, 'fullscreen': _flag, 'fs': _flag, 'ontop': _flag,
  'keepaspect': _flag, 'keepaspect-window': _flag, 'maximize': _flag, 'video-unscaled': _flag,
  'video-rotate': _rotate, 'video-aspect-override': _aspect, 'hwdec': _token,
  'target-colorspace-hint': _flag, 'target-peak': _autoNumber, 'hdr-compute-peak': _flag,
  'tone-mapping': _token, 'gamut-mapping-mode': _token, 'dither-depth': _autoNumber,
  'dither': _token,
  // Audio shaping.
  'audio-pitch-correction': _flag, 'audio-channels': _channels, 'audio-normalize-downmix': _flag, //
  'audio-samplerate': _count, 'audio-buffer': _number, 'audio-wait-open': _number,
  'audio-delay': _number,
  // Subtitles: font, layout, colours and ASS overrides.
  'sub-font': _fontName, 'sub-font-size': _number, 'sub-font-provider': _token, 'sub-bold': _flag, //
  'sub-italic': _flag, 'sub-color': _color, 'sub-back-color': _color, 'sub-border-size': _number,
  'sub-border-color': _color, 'sub-shadow-offset': _number, 'sub-shadow-color': _color,
  'sub-blur': _number, 'sub-pos': _number, 'sub-scale': _number, 'sub-spacing': _number,
  'sub-line-spacing': _number, 'secondary-sub-pos': _number, 'secondary-sub-scale': _number,
  'sub-align-x': _token, 'sub-align-y': _token, 'sub-margin-x': _number, 'sub-margin-y': _number,
  'sub-justify': _token, 'sub-ass-override': _token, 'sub-ass-style-overrides': _assStyle,
  'sub-ass-vsfilter-aspect-compat': _flag, 'sub-ass-vsfilter-blur-compat': _flag,
  'sub-ass-vsfilter-color-compat': _token, 'sub-fix-timing': _flag, 'sub-scale-by-window': _flag,
  'sub-scale-with-window': _flag, 'sub-use-margins': _flag,
};

/// Reads mpv.conf syntax: one `name=value` per line, `#` comments, a bare name for `yes`,
/// `no-name` for `no`. Profile sections and `+=`/`-=` appends are not supported. Only options in
/// the safe whitelist are returned; everything else is reported in [ignored].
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
    final check = _safeMpvValues[name];
    final plain = !value.startsWith('@') && !_plainRe.hasMatch(value);
    if (name.endsWith('+') || name.endsWith('-') || reservedMpvOptions.contains(name) ||
        check == null || !plain || !check(value)) {
      ignored.add(name);
    } else {
      options[name] = value;
    }
  }
  return (options: options, ignored: ignored);
}
