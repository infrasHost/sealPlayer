/// External mpv (reference: 外部播放器 — 外部 mpv).
///
/// The shell resolves playback exactly like the built-in player (PlaybackInfo,
/// stream URL, track selection) and then hands the URL to a user-installed
/// mpv instead of `sealPlayer-player.exe`. mpv gets our reporter.lua via
/// `--script=` so its stdout carries the same `HILLS_MPV_EVENT:` lines and
/// Emby reporting reuses [PlaybackReporter] unchanged. Tracks map to `--aid` /
/// `--sid`, the selected external subtitle rides along as `--sub-file`, and
/// the Windows system proxy can be forwarded as `--http-proxy`.
library;

import 'dart:async';
import 'dart:io';

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:win32_registry/win32_registry.dart';

import '../emby/models/media_source_info.dart';
import '../emby/models/media_stream.dart';
import 'player_launcher.dart';
import 'prepared_playback.dart';

enum ExternalPlayerKind {
  mpv('mpv.exe');

  const ExternalPlayerKind(this.defaultExecutable);

  /// Executable looked up on PATH when the user set no explicit location
  /// (reference: 未选择则使用环境变量位置).
  final String defaultExecutable;
}

/// Everything needed to spawn one external player instance.
class ExternalLaunchSpec {
  const ExternalLaunchSpec({
    required this.kind,
    required this.executable,
    required this.arguments,
    this.tempFiles = const [],
  });

  final ExternalPlayerKind kind;
  final String executable;
  final List<String> arguments;

  /// Files written for this launch (the reporter script); deleted on exit.
  final List<File> tempFiles;
}

/// How a [PlaybackSelection] maps onto an external player's track ids.
class ExternalTrackPlan {
  const ExternalTrackPlan({
    this.audioId,
    this.subtitleId,
    this.externalSubtitle,
  });

  /// mpv `aid` (1-based, Emby audio order) or null for mpv's default.
  final int? audioId;

  /// mpv `sid`: 1-based embedded ordinal, [noTrack] for "off", or the id the
  /// first `--sub-file` will get when [externalSubtitle] is set.
  final int? subtitleId;

  /// The chosen subtitle when it is a server-side external file.
  final MediaStream? externalSubtitle;

  static const noTrack = -1;
}

/// Same ordinal rules as the built-in player's TrackController: the Nth audio
/// stream is aid N; the Nth *embedded* subtitle is sid N; external subtitle
/// files load after the embedded ones.
ExternalTrackPlan planExternalTracks(
  MediaSourceInfo source,
  PlaybackSelection selection,
) {
  final audio = source.mediaStreams.where((s) => s.isAudio).toList();
  final subtitles = source.mediaStreams.where((s) => s.isSubtitle).toList();
  final embedded = subtitles.where((s) => !_isExternal(s)).toList();

  int? audioId;
  if (selection.audioStreamIndex != null) {
    final row = audio.indexWhere((s) => s.index == selection.audioStreamIndex);
    if (row >= 0) audioId = row + 1;
  }

  final subIndex = selection.subtitleStreamIndex;
  if (subIndex == null) {
    return ExternalTrackPlan(
      audioId: audioId,
      subtitleId: ExternalTrackPlan.noTrack,
    );
  }
  final chosen = subtitles.where((s) => s.index == subIndex).firstOrNull;
  if (chosen == null) return ExternalTrackPlan(audioId: audioId);
  if (_isExternal(chosen)) {
    return ExternalTrackPlan(
      audioId: audioId,
      subtitleId: embedded.length + 1,
      externalSubtitle: chosen,
    );
  }
  return ExternalTrackPlan(
    audioId: audioId,
    subtitleId: embedded.indexOf(chosen) + 1,
  );
}

bool _isExternal(MediaStream s) =>
    s.isExternal || s.deliveryMethod?.wire == 'External';

/// mpv command line. Flags mirror the reference launcher (`--start`, `--aid`,
/// `--sid`, `--sub-file`, `--force-media-title`, `--http-proxy`,
/// `--force-window=immediate`, `--script`) plus its network resilience
/// options (`network-timeout`, `stream-lavf-o` reconnect, `user-agent`,
/// `stream-buffer-size`). The last one keeps interleaved mp4 reads inside the
/// AVIO buffer instead of turning every small seek into an HTTP Range request.
/// reconnect* is a stream/protocol option: the reference's `demuxer-lavf-o`
/// made mpv log "Could not set AVOption reconnect='1'" and ignore it.
List<String> buildMpvArguments({
  required String url,
  required String title,
  double startSeconds = 0,
  int? audioId,
  int? subtitleId,
  List<String> subtitleFiles = const [],
  String? proxy,
  String? scriptPath,
}) =>
    [
      '--force-window=immediate',
      '--force-media-title=$title',
      '--network-timeout=30',
      '--stream-lavf-o=reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_delay_max=31',
      '--user-agent=sealPlayer/Windows',
      '--stream-buffer-size=32MiB',
      if (startSeconds > 0) '--start=${startSeconds.toStringAsFixed(3)}',
      if (audioId != null) '--aid=$audioId',
      if (subtitleId != null)
        '--sid=${subtitleId == ExternalTrackPlan.noTrack ? 'no' : subtitleId}',
      for (final file in subtitleFiles) '--sub-file=$file',
      if (proxy != null && proxy.isNotEmpty) '--http-proxy=$proxy',
      if (scriptPath != null && scriptPath.isNotEmpty) '--script=$scriptPath',
      url,
    ];

/// Turns the Windows `ProxyServer` registry value (or an env var) into an
/// `http://host:port` URL mpv accepts. Returns null when nothing usable.
String? parseSystemProxyValue(String? value) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) return null;
  String? candidate;
  if (raw.contains('=')) {
    // "http=127.0.0.1:7890;https=127.0.0.1:7890;socks=…" — per-scheme form.
    final entries = <String, String>{};
    for (final part in raw.split(';')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      entries[part.substring(0, eq).trim().toLowerCase()] =
          part.substring(eq + 1).trim();
    }
    candidate = entries['https'] ?? entries['http'];
  } else {
    candidate = raw;
  }
  if (candidate == null || candidate.isEmpty) return null;
  if (!candidate.contains('://')) candidate = 'http://$candidate';
  final uri = Uri.tryParse(candidate);
  if (uri == null || uri.host.isEmpty) return null;
  return uri.hasPort
      ? '${uri.scheme}://${uri.host}:${uri.port}'
      : '${uri.scheme}://${uri.host}';
}

/// Reads the current Windows system proxy (Internet Settings), falling back to
/// `HTTPS_PROXY` / `HTTP_PROXY` (reference: 套用当前系统代理).
class SystemProxy {
  const SystemProxy();

  static const registryPath =
      r'Software\Microsoft\Windows\CurrentVersion\Internet Settings';

  Future<String?> resolve({Map<String, String>? environment}) async {
    final fromRegistry = _readRegistry();
    if (fromRegistry != null) return fromRegistry;
    final env = environment ?? Platform.environment;
    for (final key in const [
      'HTTPS_PROXY',
      'https_proxy',
      'HTTP_PROXY',
      'http_proxy'
    ]) {
      final parsed = parseSystemProxyValue(env[key]);
      if (parsed != null) return parsed;
    }
    return null;
  }

  String? _readRegistry() {
    if (!Platform.isWindows) return null;
    try {
      final key = Registry.openPath(
        RegistryHive.currentUser,
        path: registryPath,
      );
      try {
        final enabled = key.getIntValue('ProxyEnable') ?? 0;
        if (enabled == 0) return null;
        return parseSystemProxyValue(key.getStringValue('ProxyServer'));
      } finally {
        key.close();
      }
    } catch (_) {
      return null;
    }
  }
}

/// Spawns external players and stages the files they need.
class ExternalPlayerLauncher {
  ExternalPlayerLauncher({
    Directory? tempDir,
    Future<Process> Function(String executable, List<String> arguments)?
        startProcess,
    Future<String> Function()? loadReporterScript,
  })  : _tempDir = tempDir,
        _startProcess = startProcess ?? _defaultStart,
        _loadReporterScript = loadReporterScript ?? _noReporterScript;

  /// The same reporter script the built-in player ships, bundled as a
  /// Flutter asset; the shell passes `rootBundle.loadString(reporterAsset)`
  /// so this library stays free of Flutter imports (tools run it with plain
  /// `dart`).
  static const reporterAsset = '../player/scripts/reporter.lua';

  static Future<String> _noReporterScript() async =>
      throw StateError('external mpv needs a reporter script loader');

  final Directory? _tempDir;
  final Future<Process> Function(String, List<String>) _startProcess;
  final Future<String> Function() _loadReporterScript;

  static Future<Process> _defaultStart(String exe, List<String> args) =>
      Process.start(exe, args);

  /// Executable to spawn: the configured path, else the default name so the
  /// OS resolves it on PATH.
  static String resolveExecutable(ExternalPlayerKind kind, String configured) {
    final path = configured.trim();
    return path.isEmpty ? kind.defaultExecutable : path;
  }

  /// Materialise reporter.lua next to the payload files so `--script=` can
  /// point at it. Rewritten on every launch (cheap, and survives upgrades).
  Future<File> ensureReporterScript() async {
    final dir = await _ensureTempDir();
    final file = File(p.join(dir.path, 'external_reporter.lua'));
    await file.writeAsString(await _loadReporterScript(), flush: true);
    return file;
  }

  Future<PlayerProcess> launch(ExternalLaunchSpec spec) async {
    Process process;
    try {
      process = await _startProcess(spec.executable, spec.arguments);
    } on ProcessException catch (error) {
      for (final file in spec.tempFiles) {
        await _bestEffortDelete(file);
      }
      throw ExternalPlayerNotFound(spec.kind, spec.executable, error);
    }
    return PlayerProcess.external(process, tempFiles: spec.tempFiles);
  }

  Future<Directory> _ensureTempDir() async {
    final dir =
        _tempDir ?? Directory(p.join(Directory.systemTemp.path, 'sealPlayer'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<void> _bestEffortDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Temp files; nothing to do.
    }
  }

  @visibleForTesting
  Directory? get tempDir => _tempDir;
}

/// The configured (or PATH-resolved) executable could not be started.
class ExternalPlayerNotFound implements Exception {
  ExternalPlayerNotFound(this.kind, this.executable, this.cause);
  final ExternalPlayerKind kind;
  final String executable;
  final ProcessException cause;

  @override
  String toString() => 'ExternalPlayerNotFound(${kind.name}): $executable';
}
