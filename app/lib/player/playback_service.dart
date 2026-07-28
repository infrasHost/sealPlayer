/// Resolves Emby playback sources, applies the user's source/track choices and
/// launches the encrypted Qt/libmpv startup protocol.
library;

import 'dart:async';

import '../app/app_preferences.dart';
import '../emby/emby_auth.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../emby/models/device_profile.dart';
import '../emby/models/media_source_info.dart';
import '../emby/models/playback_info.dart';
import 'player_events.dart';
import 'player_launcher.dart';
import 'playback_reporter.dart';
import 'prepared_playback.dart';
import 'startup_payload.dart';

class PlaybackResult {
  const PlaybackResult({required this.exitCode, this.error, this.stderr = ''});
  final int exitCode;
  final Object? error;
  final String stderr;
  bool get ok => exitCode == 0 && error == null;
}

class PlaybackService {
  PlaybackService({
    required EmbyClient client,
    required PlayerLauncher launcher,
    this.preferences,
    this.networkPreferences,
    this.language,
    this.beforeLaunch,
    this.afterExit,
  })  : _client = client,
        _launcher = launcher;

  final EmbyClient _client;
  final PlayerLauncher _launcher;

  /// Read lazily so settings changes apply to the next playback session.
  final PlayerPreferences Function()? preferences;
  final NetworkPreferences Function()? networkPreferences;
  final String Function()? language;
  final Future<void> Function()? beforeLaunch;
  final Future<void> Function()? afterExit;

  PlayerProcess? _current;
  PlaybackReporter? _reporter;

  bool get isPlaying => _current != null;
  void Function(Object error)? onReportError;
  void Function(PlayerEvent event)? onPlayerEvent;

  PlayerPreferences get _prefs =>
      preferences?.call() ?? const PlayerPreferences();

  Future<PreparedPlayback> prepare(BaseItem item) async {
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
        enableTranscoding: true,
        isPlayback: false,
        autoOpenLiveStream: false,
      ),
    );
    if (response.mediaSources.isEmpty) {
      throw StateError('no playable media sources for ${item.name}');
    }
    return PreparedPlayback(item: item, mediaSources: response.mediaSources);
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
    final info = await _client.getPlaybackInfo(
      prepared.item.id,
      PlaybackInfoRequest(
        userId: creds.userId,
        deviceProfile: DeviceProfile.libmpvDefault(),
        startTimeTicks: resumeTicks > 0 ? resumeTicks : null,
        audioStreamIndex: selection.audioStreamIndex,
        subtitleStreamIndex: selection.subtitleStreamIndex,
        mediaSourceId: selection.mediaSourceId,
      ),
    );
    if (info.mediaSources.isEmpty) {
      throw StateError('no playable media sources for ${prepared.item.name}');
    }
    final source = info.mediaSources.firstWhere(
      (candidate) => candidate.id == selection.mediaSourceId,
      orElse: () => info.mediaSources.first,
    );
    final payload = _buildPayload(
      creds: creds,
      item: prepared.item,
      source: source,
      playSessionId: info.playSessionId,
      startTicks: resumeTicks,
      selection: selection,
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

    final reporter = PlaybackReporter(
      client: _client,
      itemId: prepared.item.id,
      mediaSourceId: source.id,
      playSessionId: info.playSessionId ?? '',
      playMethod: source.preferredPlayMethod,
      runTimeTicks: source.runTimeTicks ?? prepared.item.runTimeTicks,
      audioStreamIndex:
          selection.audioStreamIndex ?? source.defaultAudioStreamIndex,
      subtitleStreamIndex:
          selection.subtitleStreamIndex ?? source.defaultSubtitleStreamIndex,
    )..onError = onReportError;
    final events = parsePlayerEvents(process.stdoutLines).map((event) {
      onPlayerEvent?.call(event);
      return event;
    });
    reporter.bind(events);
    _reporter = reporter;

    final stderrBuf = <String>[];
    final stderrSub = process.stderrLines.listen(stderrBuf.add);
    Object? error;
    int code;
    try {
      code = await process.exitCode;
    } catch (e) {
      error = e;
      code = -1;
    }
    await stderrSub.cancel();
    await reporter.stop(failed: code != 0);
    await reporter.dispose();
    _reporter = null;
    _current = null;
    await afterExit?.call();
    return PlaybackResult(
      exitCode: code,
      error: error,
      stderr: stderrBuf.join('\n').trim(),
    );
  }

  void stop() {
    unawaited(_reporter?.stop(failed: false));
    _current?.kill();
  }

  StartupPayload _buildPayload({
    required EmbyCredentials creds,
    required BaseItem item,
    required MediaSourceInfo source,
    required String? playSessionId,
    required int startTicks,
    required PlaybackSelection selection,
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
      ),
      playbackData: PlaybackData(
        itemId: item.id,
        mediaSourceId: source.id,
        mediaSources: [source],
        playSessionId: playSessionId,
        startPositionTicks: startTicks,
        primaryImageItemId: item.hasPrimaryImage ? item.id : null,
        title: item.displayTitle,
      ),
      playbackOptions: {
        ...player.toPlayerJson(),
        'httpProxy': networkPreferences?.call().httpProxy ?? '',
        'ignoreCertificateErrors':
            networkPreferences?.call().ignoreCertificateErrors ?? false,
        'language': language?.call() ?? 'system',
        'initialAudioStreamIndex': selection.audioStreamIndex,
        'initialSubtitleStreamIndex': selection.subtitleStreamIndex,
        'initialSecondarySubtitleStreamIndex':
            selection.secondarySubtitleStreamIndex,
        'introStartSeconds': introStart,
        'introEndSeconds': introEnd,
        'autoSkipIntro': player.skipIntro,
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
