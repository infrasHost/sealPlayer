/// Resolves Emby playback sources, applies the user's source/track choices and
/// launches the encrypted Qt/libmpv startup protocol.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../app/app_logs.dart';
import '../app/app_preferences.dart';
import '../emby/emby_auth.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../emby/models/device_profile.dart';
import '../emby/models/enums.dart';
import '../emby/models/media_source_info.dart';
import '../emby/models/playback_info.dart';
import 'external_player.dart';
import 'player_events.dart';
import 'player_launcher.dart';
import 'playback_reporter.dart';
import 'prepared_playback.dart';
import 'startup_payload.dart';

class PlaybackResult {
  const PlaybackResult({
    required this.exitCode,
    this.error,
    this.stderr = '',
    this.diagnosticLogPath,
    this.lastPlaybackError,
  });
  final int exitCode;
  final Object? error;

  /// Already redacted: secret query values never reach a SnackBar.
  final String stderr;

  /// Redacted diagnostic log written during this session, when available.
  final String? diagnosticLogPath;

  /// Last structured `playback-error` message, for an actionable UI hint.
  final String? lastPlaybackError;
  bool get ok => exitCode == 0 && error == null;
}

/// Describes a finished playback of one item.
class PlaybackFinishInfo {
  const PlaybackFinishInfo({
    required this.itemId,
    required this.watchedFraction,
    this.item,
  });

  final String itemId;

  /// How much of the item was played, 0..1.
  final double watchedFraction;

  /// The item the shell prepared, when it is the one that finished.
  final BaseItem? item;
}

class PlaybackService {
  PlaybackService({
    required EmbyClient client,
    required PlayerLauncher launcher,
    this.preferences,
    this.networkPreferences,
    this.language,
    this.accentColor,
    this.logDirectory,
    this.diagnosticDirectory,
    this.fontsDirectory,
    this.mpvConfigPath,
    this.cacheDirectory,
    this.serverRoutes,
    this.activeRouteId,
    this.externalPreferences,
    ExternalPlayerLauncher? externalLauncher,
    SystemProxy systemProxy = const SystemProxy(),
    this.beforeLaunch,
    this.afterExit,
  })  : _client = client,
        _launcher = launcher,
        _externalLauncher = externalLauncher ?? ExternalPlayerLauncher(),
        _systemProxy = systemProxy;

  EmbyClient _client;
  final PlayerLauncher _launcher;

  /// Retarget this service and its running reporter after the server route or
  /// network settings changed. The active playback and its event subscription
  /// are kept; a reporter created later also picks up the new client.
  void updateClient(EmbyClient client) {
    _client = client;
    _reporter?.updateClient(client);
  }

  /// Read lazily so settings changes apply to the next playback session.
  final PlayerPreferences Function()? preferences;
  final NetworkPreferences Function()? networkPreferences;
  final String Function()? language;

  /// Shell accent colour as `#AARRGGBB`, so the player's chrome matches.
  final String Function()? accentColor;

  /// Folder the player writes mpv logs into when `mpvLogEnabled` is set.
  final Future<String?> Function()? logDirectory;

  /// Folder for the always-on, redacted diagnostic log. Injectable so pure
  /// Dart tests can point it at a temporary directory; defaults to
  /// [AppLogs.playerDirectory].
  final Future<Directory> Function()? diagnosticDirectory;

  /// Folder with user-imported subtitle fonts (mpv `sub-fonts-dir`).
  final Future<String?> Function()? fontsDirectory;

  /// Path of the user's own mpv.conf, injected as a whole file
  /// (reference: 自定义 mpv.conf). Empty when there is none.
  final Future<String?> Function()? mpvConfigPath;

  /// Folder the player writes its on-disk video cache into
  /// (mpv `demuxer-cache-dir`).
  final Future<String?> Function()? cacheDirectory;

  /// Server routes as `[{id, name, url}]` (main first) and the id of the one
  /// this service's client uses, so the player can offer switching.
  final List<Map<String, dynamic>> Function()? serverRoutes;
  final String Function()? activeRouteId;

  /// External mpv configuration (path, proxy switch).
  final ExternalPlayerPreferences Function()? externalPreferences;
  final ExternalPlayerLauncher _externalLauncher;
  final SystemProxy _systemProxy;
  final Future<void> Function()? beforeLaunch;
  final Future<void> Function()? afterExit;

  PlayerProcess? _current;
  PlaybackReporter? _reporter;

  /// The item the shell prepared and the id of the item that is playing
  /// (the player may switch to another episode on its own).
  BaseItem? _preparedItem;
  String? _playingItemId;

  bool get isPlaying => _current != null;
  void Function(Object error)? onReportError;
  void Function(PlayerEvent event)? onPlayerEvent;

  /// A structured `playback-error` arrived. Diagnostics only: the shell may
  /// surface the message, but must not treat it as an Emby session event.
  void Function(PlayerEvent event)? onPlaybackError;

  /// Writes one redacted line to the current session's diagnostic log. Set by
  /// [_runSession] for the lifetime of the process, then cleared.
  void Function(String line)? _diagnosticSink;
  String? _diagnosticLogPath;
  String? _lastPlaybackErrorMessage;

  /// The user changed player-side settings (subtitle appearance) during
  /// playback; the shell persists them into [PlayerPreferences].
  void Function(Map<String, dynamic> settings)? onSettingsChanged;

  /// The player switched to another server route (`route-changed`).
  void Function(String routeId, String url)? onRouteChanged;

  /// The player window was moved / resized; the shell remembers it.
  void Function(PlayerWindowGeometry geometry)? onWindowChanged;

  /// Called when an item was played to (or near) its end so the shell can
  /// mirror the watched state to Trakt (reference: addTraktHistory).
  ///
  /// [PlaybackFinishInfo.item] is the item the shell prepared; when the
  /// player switched to another item on its own only the id is known and the
  /// shell looks the item up.
  Future<void> Function(PlaybackFinishInfo info)? onPlaybackFinished;

  PlayerPreferences get _prefs =>
      preferences?.call() ?? const PlayerPreferences();

  Future<PreparedPlayback> prepare(BaseItem item) async {
    if (item.type == 'TvChannel') {
      return _prepareLiveChannel(item);
    }
    if (item.mediaSources.isNotEmpty) {
      return PreparedPlayback(item: item, mediaSources: item.mediaSources);
    }
    final response = await _client.getPlaybackInfo(
      item.id,
      PlaybackInfoRequest(
        userId: _client.credentials.userId,
        deviceProfile: DeviceProfile.libmpvDefault(),
        enableDirectPlay: true,
        enableDirectStream: true,
        enableTranscoding: false,
        isPlayback: false,
        autoOpenLiveStream: false,
      ),
    );
    // With transcoding disabled the server may refuse to hand out any source.
    // There is nothing to fall back to here (item.mediaSources was empty, or
    // we would have returned above), and PreparedPlayback.defaultSelection()
    // requires at least one source. Fail with an actionable message instead
    // of letting an empty-list exception leak to the UI.
    if (response.mediaSources.isEmpty) {
      throw StateError(
        'no direct-play media sources for ${item.name}: the server did not '
        'provide an original file (transcoding is disabled); check the '
        'account\'s direct-play permission and the source file availability',
      );
    }
    return PreparedPlayback(item: item, mediaSources: response.mediaSources);
  }

  /// A live-TV channel: Emby opens a live stream for it and returns a media
  /// source whose `DirectStreamUrl` is the direct tuner / IPTV link
  /// (reference: 电视直播直链播放).
  Future<PreparedPlayback> _prepareLiveChannel(BaseItem item) async {
    try {
      final response = await _client.getPlaybackInfo(
        item.id,
        PlaybackInfoRequest(
          userId: _client.credentials.userId,
          deviceProfile: DeviceProfile.libmpvDefault(),
          enableDirectPlay: true,
          enableDirectStream: true,
          // Live TV is the only exception to "never transcode": keep the
          // existing AutoOpenLiveStream/transcoding behaviour. Written
          // explicitly because the request default is now false.
          enableTranscoding: true,
          // This request is the playback request: the server opens the live
          // stream for the channel and hands out a play session.
          isPlayback: true,
          autoOpenLiveStream: true,
        ),
      );
      if (response.mediaSources.isNotEmpty) {
        return PreparedPlayback(
          item: item,
          mediaSources: response.mediaSources,
          playSessionId: response.playSessionId,
        );
      }
    } catch (error) {
      onReportError?.call(error);
    }
    // The server did not open a live stream: fall back to its channel route.
    return PreparedPlayback(
      item: item,
      mediaSources: [
        MediaSourceInfo(
          id: item.id,
          container: 'ts',
          supportsDirectPlay: false,
          supportsDirectStream: true,
        ),
      ],
    );
  }

  Future<PlaybackResult> play(
    BaseItem item, {
    int? startTicks,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    int? secondarySubtitleStreamIndex,
  }) async {
    final prepared = await prepare(item);
    final defaults = prepared.defaultSelection(_prefs);
    final selection = defaults.copyWith(
      audioStreamIndex: audioStreamIndex,
      clearAudio: audioStreamIndex == null && defaults.audioStreamIndex == null,
      subtitleStreamIndex: subtitleStreamIndex,
      clearSubtitle:
          subtitleStreamIndex == null && defaults.subtitleStreamIndex == null,
      secondarySubtitleStreamIndex: secondarySubtitleStreamIndex,
      clearSecondarySubtitle: secondarySubtitleStreamIndex == null &&
          defaults.secondarySubtitleStreamIndex == null,
    );
    return playPrepared(
      prepared,
      selection: selection,
      startTicks: startTicks,
    );
  }

  Future<PlaybackResult> playPrepared(
    PreparedPlayback prepared, {
    required PlaybackSelection selection,
    int? startTicks,
  }) async {
    if (_current != null) {
      throw StateError('a playback session is already running');
    }
    final creds = _client.credentials;
    final resumeTicks =
        startTicks ?? prepared.item.userData?.playbackPositionTicks ?? 0;
    final (info, source) = await _resolvePlayback(
      prepared,
      selection: selection,
      resumeTicks: resumeTicks,
    );
    final episodes = await _siblingEpisodes(prepared.item);
    final logDir = await logDirectory?.call();
    final fontsDir = await fontsDirectory?.call();
    final mpvConfigFile = await mpvConfigPath?.call();
    final cacheDir = await cacheDirectory?.call();
    _preparedItem = prepared.item;
    _playingItemId = prepared.item.id;
    final payload = _buildPayload(
      creds: creds,
      item: prepared.item,
      source: source,
      allSources: info.mediaSources,
      playSessionId: info.playSessionId,
      startTicks: resumeTicks,
      selection: selection,
      episodes: episodes,
      logDir: logDir,
      fontsDir: fontsDir,
      mpvConfigFile: mpvConfigFile,
      cacheDirectory: cacheDir,
    );

    await beforeLaunch?.call();
    PlayerProcess process;
    try {
      process = await _launcher.launch(payload);
    } catch (_) {
      await afterExit?.call();
      rethrow;
    }
    _current = process;

    _reporter = _makeReporter(
      itemId: prepared.item.id,
      mediaSourceId: source.id,
      playSessionId: info.playSessionId ?? '',
      playMethod: source.preferredPlayMethod,
      runTimeTicks: source.runTimeTicks ?? prepared.item.runTimeTicks,
      audioStreamIndex:
          selection.audioStreamIndex ?? source.defaultAudioStreamIndex,
      subtitleStreamIndex:
          selection.subtitleStreamIndex ?? source.defaultSubtitleStreamIndex,
    );
    return _runSession(
      process,
      events: parsePlayerEvents(process.stdoutLines),
      exitCode: process.exitCode,
    );
  }

  /// Play through a user-installed mpv instead of the built-in player
  /// (reference: 使用外部 mpv 播放). Emby sees the same session lifecycle:
  /// PlaybackInfo → start / progress / stopped reports, driven by the same
  /// reporter.lua injected with `--script=`.
  Future<PlaybackResult> playExternal(
    PreparedPlayback prepared, {
    required PlaybackSelection selection,
    ExternalPlayerKind kind = ExternalPlayerKind.mpv,
    int? startTicks,
  }) async {
    if (_current != null) {
      throw StateError('a playback session is already running');
    }
    final external =
        externalPreferences?.call() ?? const ExternalPlayerPreferences();
    final resumeTicks =
        startTicks ?? prepared.item.userData?.playbackPositionTicks ?? 0;
    final (info, source) = await _resolvePlayback(
      prepared,
      selection: selection,
      resumeTicks: resumeTicks,
    );
    final item = prepared.item;
    final url = _streamUrl(
      item.id,
      source,
      info.playSessionId,
      liveChannel: item.type == 'TvChannel',
    );
    _preparedItem = item;
    _playingItemId = item.id;
    final plan = planExternalTracks(source, selection);
    final externalSubtitle = plan.externalSubtitle;
    final script = await _externalLauncher.ensureReporterScript();
    // The app-level proxy wins; otherwise forward the system proxy when the
    // user asked for it.
    final appProxy = networkPreferences?.call().httpProxy.trim() ?? '';
    final proxy = appProxy.isNotEmpty
        ? appProxy
        : external.mpvUseSystemProxy
            ? await _systemProxy.resolve()
            : null;
    final arguments = buildMpvArguments(
      url: url,
      title: item.displayTitle,
      startSeconds: resumeTicks / 10000000.0,
      audioId: plan.audioId,
      subtitleId: plan.subtitleId,
      subtitleFiles: [
        if (externalSubtitle != null)
          _client.buildSubtitleUrl(item.id, source.id, externalSubtitle),
      ],
      proxy: proxy,
      scriptPath: script.path,
    );

    await beforeLaunch?.call();
    PlayerProcess process;
    try {
      process = await _externalLauncher.launch(ExternalLaunchSpec(
        kind: kind,
        executable: ExternalPlayerLauncher.resolveExecutable(
          kind,
          external.mpvPath,
        ),
        arguments: arguments,
        tempFiles: [script],
      ));
    } catch (_) {
      await afterExit?.call();
      rethrow;
    }
    _current = process;
    _reporter = _makeReporter(
      itemId: item.id,
      mediaSourceId: source.id,
      playSessionId: info.playSessionId ?? '',
      playMethod: source.preferredPlayMethod,
      runTimeTicks: source.runTimeTicks ?? item.runTimeTicks,
      audioStreamIndex:
          selection.audioStreamIndex ?? source.defaultAudioStreamIndex,
      subtitleStreamIndex:
          selection.subtitleStreamIndex ?? source.defaultSubtitleStreamIndex,
    );
    return _runSession(
      process,
      events: parsePlayerEvents(process.stdoutLines),
      exitCode: process.exitCode,
    );
  }

  /// PlaybackInfo for the chosen version, returning the response and the
  /// selected source (falling back to the first one).
  Future<(PlaybackInfoResponse, MediaSourceInfo)> _resolvePlayback(
    PreparedPlayback prepared, {
    required PlaybackSelection selection,
    required int resumeTicks,
  }) async {
    final creds = _client.credentials;
    // A live channel already has its stream open; asking again would make
    // the server open a second one.
    final info = prepared.item.type == 'TvChannel'
        ? PlaybackInfoResponse(
            mediaSources: prepared.mediaSources,
            playSessionId: prepared.playSessionId,
          )
        : await _client.getPlaybackInfo(
            prepared.item.id,
            PlaybackInfoRequest(
              userId: creds.userId,
              deviceProfile: DeviceProfile.libmpvDefault(),
              enableTranscoding: false,
              startTimeTicks: resumeTicks > 0 ? resumeTicks : null,
              audioStreamIndex: selection.audioStreamIndex,
              subtitleStreamIndex: selection.subtitleStreamIndex,
              mediaSourceId: selection.mediaSourceId,
            ),
          );
    // With transcoding disabled the server may return an empty MediaSources
    // list for a playback request. Fall back to the sources gathered during
    // prepare() and force Static=true on the chosen one instead of giving up.
    final sources = info.mediaSources.isNotEmpty
        ? info.mediaSources
        : prepared.mediaSources;
    if (sources.isEmpty) {
      throw StateError(
        'no direct-play media sources for ${prepared.item.name}: the server '
        'did not provide an original file (transcoding is disabled); check '
        'the account\'s direct-play permission and the source file availability',
      );
    }
    final source = sources.firstWhere(
      (candidate) => candidate.id == selection.mediaSourceId,
      orElse: () => sources.first,
    );
    return (
      PlaybackInfoResponse(
        mediaSources: sources,
        playSessionId: info.playSessionId,
        errorCode: info.errorCode,
      ),
      source,
    );
  }

  /// Never transcode. Ordinary items follow the reference player's URL policy
  /// (DirectStreamUrl with the `/emby` prefix, or a self-built `Static=true`
  /// original-file URL); when the server grants no direct stream at all the
  /// Static URL is forced. Live TV keeps its own isolated branch.
  String _streamUrl(
    String itemId,
    MediaSourceInfo source,
    String? playSessionId, {
    bool liveChannel = false,
  }) {
    if (!liveChannel &&
        !source.supportsDirectPlay &&
        !source.supportsDirectStream) {
      return _client.buildStreamUrl(
        itemId,
        source,
        staticStream: true,
        playSessionId: playSessionId,
        preferDirectLink: false,
        forceStatic: true,
      );
    }
    if (liveChannel) {
      // The direct link of a channel is only used when the user asked for it.
      if (_prefs.tvChannelDirectLinkPlay) {
        final direct = source.directStreamUrl;
        if (direct != null && direct.isNotEmpty) {
          return _client.buildStreamUrl(
            itemId,
            source,
            staticStream: false,
            playSessionId: playSessionId,
          );
        }
      }
      return _client.buildLiveChannelStreamUrl(
        itemId,
        source,
        playSessionId: playSessionId,
      );
    }
    return _client.buildStreamUrl(
      itemId,
      source,
      staticStream: true,
      playSessionId: playSessionId,
      preferDirectLink: _prefs.strmDirectLinkPlay,
    );
  }

  /// Pump [events] into the reporter until [exitCode] completes, then close
  /// the Emby session and restore the shell.
  Future<PlaybackResult> _runSession(
    PlayerProcess process, {
    required Stream<PlayerEvent> events,
    required Future<int> exitCode,
  }) async {
    // Always-on, redacted diagnostic log. Lines are appended synchronously
    // while the process is alive: a player stuck on "buffering" never reaches
    // its exitCode, so the old in-memory stderr tail would lose the only
    // evidence. Setup itself is deferred until after both subscriptions exist
    // (see below) so awaiting a directory can never delay draining stdout.
    File? diagnosticLog;
    int diagnosticBytes = 0;
    int diagnosticLines = 0;
    final pendingDiagnosticLines = <String>[];

    void appendDiagnostic(String text) {
      final safe = AppLogs.redactSecrets(text);
      if (diagnosticLog == null) {
        if (pendingDiagnosticLines.length < 50) {
          pendingDiagnosticLines.add(safe);
        }
        return;
      }
      if (diagnosticLines >= AppLogs.maxDiagnosticLines ||
          diagnosticBytes >= AppLogs.maxDiagnosticBytes) {
        return;
      }
      try {
        diagnosticLog.writeAsStringSync('$safe\n',
            mode: FileMode.append, flush: true);
        diagnosticBytes += safe.length + 1;
        diagnosticLines += 1;
      } catch (_) {
        // Diagnostics must never break playback.
      }
    }

    _lastPlaybackErrorMessage = null;
    _diagnosticLogPath = null;
    _diagnosticSink = appendDiagnostic;

    // Events are dispatched sequentially so an item-changed swap completes
    // before the following events reach the new reporter.
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    final eventSub = events.listen(
      null,
      onDone: finish,
      onError: (Object error, StackTrace stack) {
        debugPrint('player event stream error: $error\n$stack');
        finish();
      },
    );
    // Never pause() this subscription: it is backed by the child's stdout OS
    // pipe. Pausing stops draining that pipe, and once the pipe buffer fills,
    // the player's fwrite/fflush(stdout) blocks - on the GUI thread for C++
    // business events and on mpv's thread for reporter.lua. The visible result
    // is a frozen window stuck on "buffering" while an Emby report is in
    // flight. Keep dispatch sequential (an item-changed swap must finish before
    // following events reach the new reporter), but serialise through an
    // in-memory queue so the pipe is always read.
    final pendingEvents = Queue<PlayerEvent>();
    var draining = false;
    Future<void> drainEvents() async {
      if (draining) return;
      draining = true;
      while (pendingEvents.isNotEmpty) {
        final event = pendingEvents.removeFirst();
        try {
          await _dispatch(event);
        } catch (error, stack) {
          debugPrint('player event dispatch failed: $error\n$stack');
        }
      }
      draining = false;
    }

    eventSub.onData((event) {
      pendingEvents.add(event);
      drainEvents();
    });

    // Keep only the tail of stderr so enabling mpv debug logging cannot grow
    // the buffer without bound; delivery order is preserved. Every line is
    // also redacted and appended to the diagnostic log immediately, because
    // a stuck player may never exit and flush that tail.
    const maxStderrLines = 200;
    final stderrBuf = <String>[];
    final stderrSub = process.stderrLines.listen((line) {
      final safe = AppLogs.redactSecrets(line);
      stderrBuf.add(safe);
      if (stderrBuf.length > maxStderrLines) {
        stderrBuf.removeRange(0, stderrBuf.length - maxStderrLines);
      }
      appendDiagnostic('[stderr] $safe');
    });

    // Both stdout and stderr subscriptions are live now, so awaiting the log
    // directory can no longer delay draining the child's OS pipes. Lines that
    // arrived in the meantime are replayed from the small pending buffer.
    try {
      final dir = await (diagnosticDirectory?.call() ??
          AppLogs.playerDirectory());
      await AppLogs.rotateDiagnosticLogs(dir);
      diagnosticLog = AppLogs.diagnosticLogFile(dir, DateTime.now());
      _diagnosticLogPath = diagnosticLog.path;
      appendDiagnostic('[session] playback started');
      for (final line in pendingDiagnosticLines) {
        appendDiagnostic(line);
      }
      pendingDiagnosticLines.clear();
    } catch (_) {
      diagnosticLog = null;
      _diagnosticSink = null;
    }

    Object? error;
    int code;
    try {
      code = await exitCode;
    } catch (e) {
      error = e;
      code = -1;
    }
    await done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    await eventSub.cancel();
    await stderrSub.cancel();
    final reporter = _reporter;
    _reporter = null;
    if (reporter != null) {
      await reporter.stop(failed: code != 0);
      await reporter.dispose();
      await _notifyFinished(reporter);
    }
    _current = null;
    await afterExit?.call();
    appendDiagnostic('[session] player exited with code $code');
    _diagnosticSink = null;
    return PlaybackResult(
      exitCode: code,
      error: error,
      stderr: stderrBuf.join('\n').trim(),
      diagnosticLogPath: _diagnosticLogPath,
      lastPlaybackError: _lastPlaybackErrorMessage,
    );
  }

  PlaybackReporter _makeReporter({
    required String itemId,
    required String mediaSourceId,
    required String playSessionId,
    required PlayMethod playMethod,
    int? runTimeTicks,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
  }) =>
      PlaybackReporter(
        client: _client,
        itemId: itemId,
        mediaSourceId: mediaSourceId,
        playSessionId: playSessionId,
        playMethod: playMethod,
        runTimeTicks: runTimeTicks,
        audioStreamIndex: audioStreamIndex,
        subtitleStreamIndex: subtitleStreamIndex,
      )..onError = onReportError;

  Future<void> _dispatch(PlayerEvent event) async {
    onPlayerEvent?.call(event);
    if (event.kind == PlayerEventKind.playbackError) {
      _recordPlaybackError(event);
      return;
    }
    if (event.kind == PlayerEventKind.itemChanged) {
      await _switchReporter(event);
      return;
    }
    if (event.kind == PlayerEventKind.settingsChanged) {
      final settings = event.changedSettings;
      if (settings.isNotEmpty) onSettingsChanged?.call(settings);
      return;
    }
    if (event.kind == PlayerEventKind.windowChanged) {
      final geometry = PlayerWindowGeometry.fromJson(event.raw);
      if (geometry.isValid) onWindowChanged?.call(geometry);
      return;
    }
    if (event.kind == PlayerEventKind.routeChanged) {
      onRouteChanged?.call(event.routeId ?? '', event.routeUrl ?? '');
      return;
    }
    await _reporter?.handle(event);
  }

  /// Persist a structured `playback-error` and remember its message. This is
  /// deliberately local file IO only: no Emby calls, so a slow server report
  /// can never stall the stdout consumer (the backpressure regression guard).
  void _recordPlaybackError(PlayerEvent event) {
    final message = event.message;
    if (message != null && message.isNotEmpty) {
      _lastPlaybackErrorMessage = message;
    }
    onPlaybackError?.call(event);
    _diagnosticSink?.call('[playback-error] ${jsonEncode(event.raw)}');
  }

  /// The player switched to another item (next episode / other version). Close
  /// the Emby session of the previous item and open one for the new item.
  Future<void> _switchReporter(PlayerEvent event) async {
    final itemId = event.itemId;
    if (itemId == null || itemId.isEmpty) return;
    final previous = _reporter;
    if (previous != null) {
      await previous.stop(failed: false);
      await previous.dispose();
      // The previous item is done; the player is moving on to the next one.
      await _notifyFinished(previous);
    }
    PlayMethod method;
    try {
      method = PlayMethod.fromWire(event.playMethod ?? '');
    } catch (_) {
      method = PlayMethod.directStream;
    }
    _reporter = _makeReporter(
      itemId: itemId,
      mediaSourceId: event.mediaSourceId ?? '',
      playSessionId: event.playSessionId ?? '',
      playMethod: method,
      runTimeTicks: event.runTimeTicks,
      audioStreamIndex: event.audioStreamIndex,
      subtitleStreamIndex: event.subtitleStreamIndex,
    );
    _playingItemId = itemId;
  }

  /// Tell the shell how much of the item was watched so it can mirror the
  /// watched state to Trakt (reference: addTraktHistory).
  Future<void> _notifyFinished(PlaybackReporter reporter) async {
    final callback = onPlaybackFinished;
    if (callback == null) return;
    final itemId = _playingItemId ?? reporter.itemId;
    if (itemId.isEmpty) return;
    final runTimeTicks = reporter.runTimeTicks;
    final seconds =
        runTimeTicks == null ? null : runTimeTicks / 10000000.0;
    final fraction = seconds == null || seconds <= 0
        ? 0.0
        : (reporter.positionSeconds / seconds).clamp(0.0, 1.0).toDouble();
    final prepared = _preparedItem;
    try {
      await callback(PlaybackFinishInfo(
        itemId: itemId,
        watchedFraction: fraction,
        item: prepared != null && prepared.id == itemId ? prepared : null,
      ));
    } catch (error) {
      onReportError?.call(error);
    }
  }

  /// Episodes of the same season as [item], so the player can offer a playlist
  /// and auto-advance. Best effort: a failure just yields no playlist.
  Future<List<Map<String, dynamic>>> _siblingEpisodes(BaseItem item) async {
    final seriesId = item.seriesId;
    if (item.type != 'Episode' || seriesId == null || seriesId.isEmpty) {
      return const [];
    }
    try {
      final result =
          await _client.getEpisodes(seriesId, seasonId: item.seasonId);
      return result.items.map((e) => e.toJson()).toList();
    } catch (error) {
      onReportError?.call(error);
      return const [];
    }
  }

  void stop() {
    unawaited(_reporter?.stop(failed: false));
    _current?.kill();
  }

  StartupPayload _buildPayload({
    required EmbyCredentials creds,
    required BaseItem item,
    required MediaSourceInfo source,
    required List<MediaSourceInfo> allSources,
    required String? playSessionId,
    required int startTicks,
    required PlaybackSelection selection,
    List<Map<String, dynamic>> episodes = const [],
    String? logDir,
    String? fontsDir,
    String? mpvConfigFile,
    String? cacheDirectory,
  }) {
    final player = _prefs;
    final introStart = _markerSeconds(item, 'introstart');
    final introEnd = _markerSeconds(item, 'introend');
    return StartupPayload(
      playerConfig: PlayerConfig(
        embyServerUrl: _client.serverUrl,
        embyUserId: creds.userId,
        accessToken: creds.token,
        deviceId: creds.deviceId,
        deviceProfile: DeviceProfile.libmpvDefault().toJson(),
        serverRoutes: serverRoutes?.call() ?? const [],
        selectedRouteId: activeRouteId?.call() ?? '',
      ),
      playbackData: PlaybackData(
        itemId: item.id,
        mediaSourceId: source.id,
        // All versions, so the player can offer in-player version switching;
        // MediaSourceId marks the chosen one.
        mediaSources: allSources,
        playSessionId: playSessionId,
        startPositionTicks: startTicks,
        primaryImageItemId: item.hasPrimaryImage ? item.id : null,
        title: item.displayTitle,
        item: item.toJson(),
        episodes: episodes,
      ),
      playbackOptions: {
        ...player.toPlayerJson(),
        'httpProxy': networkPreferences?.call().httpProxy ?? '',
        'ignoreCertificateErrors':
            networkPreferences?.call().ignoreCertificateErrors ?? false,
        'http2': networkPreferences?.call().http2Enabled ?? true,
        if (cacheDirectory != null && cacheDirectory.isNotEmpty)
          'diskCacheDirectory': cacheDirectory,
        'language': language?.call() ?? 'system',
        if (accentColor != null) 'accentColor': accentColor!.call(),
        if (logDir != null && logDir.isNotEmpty) 'logDir': logDir,
        if (fontsDir != null && fontsDir.isNotEmpty) 'subFontsDir': fontsDir,
        if (mpvConfigFile != null && mpvConfigFile.isNotEmpty)
          'mpvConfig': mpvConfigFile,
        'initialAudioStreamIndex': selection.audioStreamIndex,
        'initialSubtitleStreamIndex': selection.subtitleStreamIndex,
        'initialSecondarySubtitleStreamIndex':
            selection.secondarySubtitleStreamIndex,
        'introStartSeconds': introStart,
        'introEndSeconds': introEnd,
        'autoSkipIntro': player.skipIntro,
        'introSkipMode': player.introSkipMode.name,
        'preferredVersions': player.preferredVersions,
      },
    );
  }

  double? _markerSeconds(BaseItem item, String marker) {
    for (final chapter in item.chapters) {
      if (chapter.markerType.toLowerCase() == marker) {
        return chapter.startPositionTicks / 10000000.0;
      }
    }
    return null;
  }
}
