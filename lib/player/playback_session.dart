// One playback: owns the player, loads items, picks tracks, recovers from failures,
// reports to Emby and moves on to the next episode. The page only renders this and calls it.
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

import '../core/emby/emby_client.dart';
import '../core/emby/models/base_item.dart';
import '../core/emby/models/device_profile.dart';
import '../core/emby/models/enums.dart';
import '../core/emby/models/media_source_info.dart';
import '../core/emby/models/media_stream.dart';
import '../core/emby/models/playback_info.dart';
import '../core/emby/ticks.dart';
import '../core/log/app_log.dart';
import '../core/net/network_profile.dart';
import '../core/net/proxy.dart';
import '../core/storage/watch_history.dart';
import '../features/beacon/beacon.dart';
import '../features/offline/offline_manager.dart';
import '../features/offline/offline_record.dart';
import 'disk_cache.dart';
import 'media_relay.dart';
import 'mpv/mpv_player.dart';
import 'playback_logic.dart';
import 'playback_reporter.dart';
import 'player_prefs.dart';
import 'seek_preview.dart';
import 'watch_sync.dart';

part 'session_controls.dart';
part 'watch_party.dart';

const _host = MethodChannel('sealplayer/video_host');

class _OpenRequest {
  const _OpenRequest({
    required this.id,
    required this.startTicks,
    this.selection,
    this.localSubtitle,
    this.copy,
    this.matchRoom = false,
  });
  final String id;
  final int startTicks;
  final PlaybackSelection? selection;
  final String? localSubtitle;
  final OfflineRecord? copy;
  final bool matchRoom;
}

/// Playback turns the input method off so letter keys reach the shortcuts. Turn it back on
/// while a text field is in use.
Future<void> setInputMethod(bool enabled) =>
    _host.invokeMethod<void>('setInputMethod', enabled);

class PlaybackSession extends ChangeNotifier {
  PlaybackSession(
    this._online,
    this._state, {
    this.accountId,
    this.options = const {},
    this.userOptions = const {},
    this.subtitleDir = '',
    this.liveDirect = false,
    this.strmDirect = false,
    this.onWatched,
    this.history,
    this.offlineProgress,
    this.downloads,
  }) {
    softwareDecoding = (userOptions['hwdec'] ?? options['hwdec']) == 'no';
    active = this;
    _network = coreChanges.listen((_) => _networkChanged());
    _routes = routeChanges.listen((profile) {
      final client = _online;
      if (client != null &&
          profile.serverMode(client.routeOverride) ==
              NetworkMode.subscription) {
        _networkChanged();
      }
    });
  }

  void _networkChanged() {
    if (_disposed || offline || finished) return;
    _discardNext();
    _retryTimer?.cancel();
    if (_url == null && _pendingOpen != null) {
      // Ignore the interrupted metadata request, even if it fails before recovery.
      if (coreReady) {
        retry();
      } else {
        _generation++;
      }
    } else if (error == null && _url != null) {
      unawaited(_load());
    }
  }

  /// The session on screen, so that quitting the app can stop it and save the position first.
  static PlaybackSession? active;
  static Completer<void>? _hostTail;
  Completer<void>? _hostLease;
  Future<void>? _closing;

  /// Replaced when the user switches routes during playback.
  EmbyClient? _online;
  EmbyClient get _client => _online!;
  final Future<void> Function(String id, int ticks, bool played)?
  offlineProgress;
  final OfflineManager? downloads;
  final _copies = <String, OfflineRecord>{};
  OfflineRecord? _local;
  bool get offline => _local != null;
  bool get canStream {
    if (_online?.credentials.isAuthenticated != true) return false;
    final party = _party;
    // A local session can outlive the account's visibility and its client.
    return party == null ||
        downloads == null ||
        accountId != null &&
            downloads!.roomAccountAvailable(accountId!, party.serverId);
  }

  bool playedDownload = false;
  String? get downloadId => _local?.id;
  bool _played = false;
  DateTime? _savedAt;
  Future<void> _progressWrite = Future.value();

  void _saveProgress({bool force = false}) {
    final row = _local;
    if (row == null || !_fileLoaded) return;
    playedDownload = true;
    final now = DateTime.now();
    if (!force &&
        _savedAt != null &&
        now.difference(_savedAt!).inSeconds < 10) {
      return;
    }
    _savedAt = now;
    final ticks = secondsToTicks(position);
    final saved = _copies[row.item.id];
    if (saved?.localPositionTicks == ticks && saved?.localPlayed == _played) {
      return;
    }
    // The library is a snapshot. A quick return can precede the manifest write.
    _copies[row.item.id] = row.copyWith(
      localPositionTicks: ticks,
      localPlayed: _played,
    );
    final save = offlineProgress ?? downloads?.progress;
    if (save != null) _progressWrite = save(row.id, ticks, _played);
  }

  Future<void> openOffline(OfflineRecord row, Iterable<OfflineRecord> library) {
    _setLibrary(row, library);
    return open(row.item.id);
  }

  void _setLibrary(OfflineRecord row, Iterable<OfflineRecord> library) {
    _copies.clear();
    episodes = const [];
    if (row.item.seriesId != null) {
      for (final copy in library) {
        if (copy.status == DownloadStatus.completed &&
            copy.serverId == row.serverId &&
            copy.item.seriesId == row.item.seriesId) {
          _copies[copy.item.id] = copy;
        }
      }
    }
    _copies[row.item.id] = row;
    if (row.item.seriesId != null) {
      episodes = _copies.values.map((r) => r.item).toList()
        ..sort((a, b) {
          final season = (a.parentIndexNumber ?? 0).compareTo(
            b.parentIndexNumber ?? 0,
          );
          return season != 0
              ? season
              : (a.indexNumber ?? 0).compareTo(b.indexNumber ?? 0);
        });
    }
  }

  Future<MediaSourceInfo> _offlineSource(OfflineRecord local) async {
    final source = local.source;
    final tracks = [
      for (final track in source.mediaStreams)
        if (!track.isExternal ||
            local.subtitles.containsKey(track.index) &&
                await File(local.subtitlePath(track.index)).exists())
          track,
    ];
    return MediaSourceInfo.fromJson({
      ...source.toJson(),
      'MediaStreams': [for (final track in tracks) track.toJson()],
      if (!tracks.any((t) => t.index == source.defaultSubtitleStreamIndex))
        'DefaultSubtitleStreamIndex': null,
    });
  }

  final String? accountId;

  /// mpv options from the app's settings, on top of [mpvOptions].
  final Map<String, String> options;

  /// Options the user typed in Settings. One that mpv rejects is logged and skipped.
  final Map<String, String> userOptions;

  /// Where downloaded subtitles are kept, one folder per item.
  final String subtitleDir;

  /// Live TV: play the channel's own address instead of the server's stream when it has one.
  final bool liveDirect;
  final bool strmDirect;

  /// Once per play, at the chosen threshold, end of file or skipped credits.
  final void Function(BaseItem item)? onWatched;
  final WatchTracker? history;

  /// Remembers the version picked per item and the volume.
  final Box<Object?> _state;

  MpvPlayer? _player;
  @visibleForTesting
  ({String? primary, String? secondary}) get selectedMpvSubtitles => (
    primary: _player?.getProperty('sid'),
    secondary: _player?.getProperty('secondary-sid'),
  );
  @visibleForTesting
  String? get playbackHandle => _relay?.root;
  StreamSubscription<MpvEvent>? _events;
  PlaybackReporter? _reporter;
  final _pendingStops = <PlaybackReporter, Future<void>>{};
  Timer? _retryTimer;
  Timer? _seekTimer;
  Timer? _forwardTimer;
  double? _normalSpeed;
  bool get holdingForward => _normalSpeed != null;
  final _watched = WatchedProgress();
  bool get seeking => _seekTimer != null;
  bool scrubbing = false;
  Timer? _slowTimer;
  Timer? _countdownTimer;
  String? _url;
  String? _fallbackUrl;
  bool _disposed = false;
  bool _fileLoaded = false;
  bool _resumePaused = false;
  _WatchParty? _party;
  BeaconRoom? get room => _party?.room;
  bool get canChangeMedia => _party == null || _party!.canChangeMedia;
  bool get canSeek => _party == null || _party!.allowed('seek');
  bool get seekBarEnabled =>
      canSeek && !loading && error == null && duration > 0;
  bool get canPause => _party == null || _party!.allowed('pause');
  bool get canSetSpeed =>
      _party == null || _party!.publishing && _party!._mismatch == null;
  bool get waitingForGroup => _party?.waiting ?? false;
  String? get roomProblem => _party?.problem;
  int _retries = 0;
  double _retryFrom = 0;
  double _notifiedPosition = 0;

  /// Bumped on every [open], so a slow answer for an earlier item is dropped.
  int _generation = 0;
  _OpenRequest? _pendingOpen;

  /// mpv track ids of subtitles added to the current file, by Emby stream index or file path.
  final _addedSids = <Object, Future<String>>{};
  int _trackChange = 0;
  late final StreamSubscription<void> _network;
  late final StreamSubscription<NetworkProfile> _routes;
  MediaRelay? _relay;
  int _loadId = 0;
  void _revoke() {
    history?.suspend();
    _seekTimer?.cancel();
    _seekTimer = null;
    preview?.cancel();
    preview = null;
    _loadId++;
    final relay = _relay;
    _relay = null;
    _diskBudget = null;
    _resetBuffer();
    _addedSids.clear();
    unawaited(relay?.close());
  }

  BaseItem? item;
  final openedItems = <({String id, String? seriesId, String? seasonId})>{};
  List<MediaSourceInfo> sources = const [];
  MediaSourceInfo? source;

  /// Every episode of the series in order, or every channel for live TV; empty for a movie.
  List<BaseItem> episodes = const [];

  /// A live channel: no seeking, no speed, and its end is a failure to recover from.
  bool get live => item?.type == 'TvChannel';

  double position = 0;
  double duration = 0;
  double buffered = 0;
  Map<String, dynamic> _cache = const {};
  double? _cacheTime, _cacheDuration;
  Timer? _bufferTimer;

  void _resetBuffer() {
    _bufferTimer?.cancel();
    _bufferTimer = null;
    buffered = 0;
    _cache = const {};
    _cacheTime = _cacheDuration = null;
  }

  // Initial observations can precede file-loaded or arrive during a seek.
  void _readBuffer(MpvPlayer player) {
    _cache = decodeCacheState(player.getProperty('demuxer-cache-state'));
    _diskBudget?.observe(_cache);
    _cacheTime = double.tryParse(
      player.getProperty('demuxer-cache-time') ?? '',
    );
    _cacheDuration = double.tryParse(
      player.getProperty('demuxer-cache-duration') ?? '',
    );
    _updateBuffer();
  }

  void _updateBuffer() {
    buffered = bufferedEnd(
      _cache,
      position,
      duration,
      _cacheTime,
      _cacheDuration,
    );
  }

  bool paused = false;
  bool buffering = false;
  bool muted = false;
  double speed = 1;
  bool softwareDecoding = false;
  String hwdecCurrent = '';
  bool fullscreen = false;

  /// mpv's own stats overlay; off until toggled from the playback settings menu.
  bool statsVisible = false;

  /// Emby stream indexes; null means off (or the file's own default for audio).
  int? audioIndex;
  int? subtitleIndex;
  int? secondaryIndex;

  /// Path of the downloaded subtitle in use instead of [subtitleIndex].
  String? localSubtitle;

  /// Seconds the subtitles are shifted by; starts at 0 for every item.
  double subDelay = 0;

  /// True until the first frame of the current item.
  bool loading = true;

  /// The load or a buffering pause has run for 15 seconds.
  bool slow = false;

  /// Number of the automatic reload in progress, 0 when none.
  int retrying = 0;

  /// Set when playback gave up; the page offers retry and route switching.
  Object? error;

  /// The item played to its end.
  bool finished = false;

  /// Seconds until the next episode starts by itself; null when not counting.
  int? countdown;

  int get volumeMax =>
      (int.tryParse(options['volume-max'] ?? '') ?? 100).clamp(100, 150);
  int get volume => ((_state.get('volume') as int?) ?? 100).clamp(0, volumeMax);
  int get volumeStep => prefVolumeStep.read(_state).clamp(2, 10);
  double get forward => prefForward.read(_state).clamp(3, 60);
  double get rewind => prefRewind.read(_state).clamp(3, 60);
  double get holdRate => prefHoldRate.read(_state).clamp(1.5, 4);
  late final _watchedAt = prefWatchedPercent.read(_state).clamp(70.0, 95.0);

  void _reportWatched({bool ended = false}) {
    if (!live &&
        (offline || onWatched != null) &&
        _watched.reached(position, duration, _watchedAt, ended: ended)) {
      if (offline) {
        _played = true;
        _saveProgress(force: true);
      } else {
        onWatched!(item!);
      }
    }
  }

  List<double> get chapterStarts => [
    for (final chapter in item?.chapters ?? const <ChapterInfo>[])
      ticksToSeconds(chapter.startPositionTicks),
  ];

  VideoZoom _initialZoom() => prefRememberZoom.read(_state)
      ? VideoZoom.values
                .where((mode) => mode.name == prefZoom.read(_state))
                .firstOrNull ??
            VideoZoom.fit
      : VideoZoom.fit;
  late VideoZoom zoom = _initialZoom();

  void setZoom(VideoZoom mode) {
    zoom = mode;
    if (prefRememberZoom.read(_state)) _state.put(prefZoom.key, mode.name);
    setProperties(zoom.properties);
    _changed();
  }

  Future<({String hash, int size})?> fingerprint(CancelToken cancel) async =>
      _relay?.fingerprint(cancel);

  SeekPreview? preview;

  bool get showChapterMarks => prefChapterMarks.read(_state);
  AutoSkip _autoSkip = AutoSkip();
  SkipSegments _segments = skipSegments(const []);
  SkipKind? get _segment =>
      item == null || finished || !_fileLoaded || !canChangeMedia || !canSeek
      ? null
      : skipAt(_segments, position, duration);

  String _skipMode(SkipKind kind) =>
      (kind == SkipKind.intro ? prefIntro : prefCredits).read(_state);

  SkipKind? get skippable {
    final kind = _segment;
    return kind != null && _skipMode(kind) == 'button' ? kind : null;
  }

  void _changed() => notifyListeners();

  BaseItem? get next => item == null ? null : nextEpisode(episodes, item!);
  BaseItem? get previous =>
      item == null ? null : previousEpisode(episodes, item!);

  CancelToken? _preloading;
  String? _nextId;
  Future<PlaybackInfoResponse?>? _nextInfo;
  Timer? _expiry;

  void _discardNext() {
    _expiry?.cancel();
    _preloading?.cancel();
    _preloading = null;
    _nextId = null;
    _nextInfo = null;
  }

  Future<PlaybackInfoResponse> _playbackInfo(
    String id, {
    bool live = false,
    CancelToken? cancel,
  }) => _client.getPlaybackInfo(
    id,
    PlaybackInfoRequest(
      userId: _client.credentials.userId,
      deviceProfile: DeviceProfile.libmpvDefault(),
      enableTranscoding: live,
      autoOpenLiveStream: live || cancel == null,
    ),
    cancelToken: cancel,
  );

  void _maybePreload() {
    if (_nextInfo != null ||
        item?.type != 'Episode' ||
        !canChangeMedia ||
        duration <= 0 ||
        position < duration * .8 ||
        duration - position > 90 ||
        !prefPreloadNext.read(_state)) {
      return;
    }
    final episode = next;
    if (episode == null || episode.id == item!.id) return;
    _nextId = episode.id;
    final cancel = _preloading = CancelToken();
    _nextInfo = _preload(episode.id, cancel);
    // A paused player must not reuse stale signed stream URLs hours later.
    _expiry = Timer(const Duration(minutes: 5), _discardNext);
  }

  Future<PlaybackInfoResponse?> _preload(String id, CancelToken cancel) async {
    try {
      final info = await _playbackInfo(id, cancel: cancel).timeout(
        const Duration(seconds: 8),
        onTimeout: () {
          cancel.cancel();
          throw TimeoutException('PlaybackInfo');
        },
      );
      if (cancel.isCancelled || info.mediaSources.isEmpty) return null;
      final selected = chooseSource(
        info.mediaSources,
        _state.get(versionKey(accountId, id)) as String?,
        rules: prefVersionRules.read(_state),
      );
      if (selected.requiresOpening ||
          selected.requiresClosing ||
          selected.liveStreamId != null) {
        return null;
      }
      if (id == _nextId && _relay != null && !finished) {
        final stream = _videoUrls(id, selected, info.playSessionId);
        unawaited(_relay!.warm(stream.url, cancel).catchError((Object _) {}));
      }
      return info;
    } on Object {
      // A failed speculative request gets a normal fresh attempt when opened.
      return null;
    }
  }

  ({String url, String? fallback}) _videoUrls(
    String id,
    MediaSourceInfo source,
    String? sessionId,
  ) {
    final original = _client.buildStreamUrl(
      id,
      source,
      forceStatic: true,
      playSessionId: sessionId,
    );
    if (strmDirect &&
        source.isStrm &&
        source.directStreamUrl?.isNotEmpty == true) {
      try {
        final direct = _client.buildStreamUrl(id, source);
        if (direct != original) return (url: direct, fallback: original);
      } on EmbyApiException {
        AppLog.info('Invalid STRM address, using server stream');
      }
    }
    return (url: original, fallback: null);
  }

  /// Loads [itemId] and starts playing at [startTicks]. [selection] are the tracks picked on
  /// the detail page; without one the remembered version and the source's own defaults apply.
  Future<void> open(
    String itemId, {
    int? startTicks,
    PlaybackSelection? selection,
  }) async {
    if (!canChangeMedia) return;
    if (_party case final party?) party.shareEpoch = party.room.epoch;
    final copy = _copies[itemId];
    await _open(
      _OpenRequest(
        id: itemId,
        copy: copy,
        startTicks:
            startTicks ??
            (copy == null || copy.localPlayed ? 0 : copy.localPositionTicks),
        selection: selection,
      ),
    );
  }

  Future<void> _open(_OpenRequest request) async {
    if (_disposed) return;
    _saveProgress(force: true);
    endForward(cancel: true);
    if (item?.id != request.id || finished) {
      _watched.reset();
      _played = false;
      zoom = _initialZoom();
      _autoSkip = AutoSkip();
    }
    _resumePaused =
        paused && !finished && (_party != null || item?.id == request.id);
    _pendingOpen = request;
    _fallbackUrl = null;
    final itemId = request.id;
    if (_nextId != itemId || !prefPreloadNext.read(_state)) _discardNext();
    final oldSource = item?.id == itemId ? source?.id : null;
    final wanted = request.selection?.sourceId;
    final generation = ++_generation;
    final party = _party;
    final roomMedia = party?.room.media;
    final revision = party?.revision;
    bool stale() =>
        _disposed ||
        generation != _generation ||
        party != null &&
            _party == party &&
            !party.sharing &&
            party.room.revision != revision;
    _revoke();
    _url = null;
    _player?.commandAsync(['stop']);
    _cancelTimers();
    final previous = _reporter;
    if (previous != null) {
      final stopping = previous.stopped();
      _pendingStops[previous] = stopping;
      unawaited(stopping.whenComplete(() => _pendingStops.remove(previous)));
    }
    _reporter = null;
    _fileLoaded = false;
    _local = request.copy;
    _party?.beginLoad();
    loading = true;
    buffering = false;
    slow = false;
    finished = false;
    countdown = null;
    error = null;
    retrying = 0;
    _retries = 0;
    position = ticksToSeconds(request.startTicks);
    _retryFrom = position;
    if (oldSource == null || wanted != null && wanted != oldSource) {
      duration = 0;
    }
    notifyListeners();
    try {
      var copy = request.copy;
      if (party != null &&
          downloads != null &&
          accountId != null &&
          (request.matchRoom || copy != null)) {
        copy = await downloads!.roomDownload(
          accountId!,
          media: party.sharing ? null : roomMedia,
          selected: copy,
        );
        if (stale()) return;
        if (copy != null) {
          if (copy.nativeId != party.serverId || copy.item.id != itemId) {
            throw const BeaconError('wrong_server');
          }
          _setLibrary(copy, downloads!.roomCopies(accountId!));
          if (!party.publishing &&
              party._syncPolicy.mode == SyncMode.playPause) {
            position = copy.localPlayed
                ? 0
                : ticksToSeconds(copy.localPositionTicks);
          }
        } else if (roomMedia != null) {
          final copies = downloads!
              .roomCopies(accountId!)
              .where((r) => r.sameRoomItem(roomMedia))
              .toList();
          final alternatives = copies
              .where((r) => !r.sameRoomVersion(roomMedia))
              .toList();
          if (alternatives.isNotEmpty) {
            throw VersionMissing(wanted ?? '', [
              for (final r in alternatives) r.source,
            ], downloads: alternatives);
          }
          if (copies.isNotEmpty && !canStream) {
            throw const BeaconError('offline_missing');
          }
        }
      }
      if (copy == null) {
        if (_copies.isNotEmpty) episodes = const [];
        _copies.clear();
        if (party != null && !canStream) throw const BeaconError('no_media');
      }
      final local = copy == null ? null : await copy.load();
      if (stale()) return;
      _local = local;
      _savedAt = null;
      if (local != null) {
        if (party != null &&
            (local.nativeId != party.serverId ||
                local.serverId != accountId ||
                local.item.id != itemId)) {
          throw const BeaconError('offline_identity');
        }
        if (!await local.movie.exists()) {
          throw const BeaconError('offline_missing');
        }
        if (stale()) return;
      }
      final loaded = local?.item ?? await _client.getItem(itemId);
      if (stale()) return;
      final live = loaded.type == 'TvChannel';
      if (_party != null && (loaded.id != itemId || live)) {
        throw const BeaconError('bad_item');
      }
      final warmed = live || local != null ? null : await _nextInfo;
      if (stale()) return;
      _discardNext();
      final info = local == null
          ? warmed ?? await _playbackInfo(itemId, live: live)
          : PlaybackInfoResponse(mediaSources: [await _offlineSource(local)]);
      if (stale()) return;
      if (info.mediaSources.isEmpty) {
        if (_party != null) throw const BeaconError('no_media');
        throw EmbyApiException('no playable version');
      }
      item = loaded;
      _segments = skipSegments(loaded.chapters);
      if (local == null) {
        openedItems.add((
          id: loaded.id,
          seriesId: loaded.seriesId,
          seasonId: loaded.seasonId,
        ));
      }
      sources = info.mediaSources;
      final requested = request.selection ?? PlaybackSelection.none;
      final key = versionKey(accountId, itemId);
      final remembered = _state.get(key) as String?;
      final explicit = sources
          .where((source) => source.id == requested.sourceId)
          .firstOrNull;
      if (_party != null && requested.sourceId != null && explicit == null) {
        throw VersionMissing(requested.sourceId!, sources);
      }
      final chosen =
          explicit ??
          chooseSource(
            sources,
            remembered,
            rules: prefVersionRules.read(_state),
          );
      source = chosen;
      // Track indexes belong to the version they were picked in. When the server no longer
      // offers that version, the fallback version's own defaults are used instead of its
      // same-numbered but unrelated tracks.
      final tracks = resolveSelection(
        chosen,
        explicit != null || requested.sourceId == null
            ? requested
            : PlaybackSelection(
                subtitleIndex: requested.subtitleIndex == -1 ? -1 : null,
              ),
        secondaryLanguage: prefSecondary.read(_state)
            ? prefSecondaryLanguage.read(_state)
            : '',
      );
      audioIndex = tracks.audio;
      subtitleIndex = tracks.subtitle;
      secondaryIndex = tracks.secondary;
      // Reconnecting and replaying use the current track IDs too. They must
      // not turn an automatically chosen version into a manual preference.
      if (!offline &&
          _party == null &&
          explicit != null &&
          explicit.id != remembered &&
          explicit.id != oldSource) {
        _state.put(key, explicit.id);
      }
      localSubtitle = request.localSubtitle;
      subDelay = 0;
      if (chosen.id != oldSource) duration = 0;
      final runtime = (chosen.runTimeTicks ?? 0) > 0
          ? chosen.runTimeTicks!
          : loaded.runTimeTicks ?? 0;
      if (runtime > 0 && duration == 0) duration = ticksToSeconds(runtime);
      final media = _party?.room.media;
      final roomDuration = media?['durationMs'];
      if (duration == 0 &&
          roomDuration is int &&
          roomDuration > 0 &&
          media?['itemId'] == itemId &&
          media?['mediaSourceId'] == chosen.id) {
        duration = roomDuration / 1000;
      }
      var method = PlayMethod.directPlay;
      if (local != null) {
        _url = local.movie.path;
      } else if (live) {
        final stream = _client.liveStream(
          itemId,
          chosen,
          direct: liveDirect,
          playSessionId: info.playSessionId,
        );
        _url = stream.url;
        method = stream.method;
        position = 0;
        _retryFrom = 0;
      } else {
        final stream = _videoUrls(itemId, chosen, info.playSessionId);
        _url = stream.url;
        _fallbackUrl = stream.fallback;
      }
      if (!offline) {
        _reporter = PlaybackReporter(
          _client,
          itemId: itemId,
          mediaSourceId: chosen.id,
          playSessionId: info.playSessionId ?? '',
          playMethod: method,
          runTimeTicks: runtime > 0 ? runtime : null,
          liveStreamId: live ? chosen.liveStreamId : null,
          read: () => (
            position: position,
            paused: paused,
            muted: muted,
            volume: volume,
            speed: speed,
            audioIndex: audioIndex,
            subtitleIndex: subtitleIndex,
          ),
        );
      }
      if (!offline &&
          (live || loaded.seriesId != null) &&
          !episodes.any((e) => e.id == itemId)) {
        unawaited(_loadEpisodes(live ? null : loaded.seriesId, generation));
      }
      await _ensurePlayer();
      if (stale()) return;
      _load();
    } on Object catch (e, stack) {
      if (stale()) return;
      AppLog.error('could not start playback', e, stack);
      loading = false;
      error = e;
      notifyListeners();
    }
  }

  /// The episodes of [seriesId], or the channel list when it is null.
  Future<void> _loadEpisodes(String? seriesId, int generation) async {
    try {
      final loaded = seriesId == null
          ? await _client.getLiveChannels()
          : (await _client.getEpisodes(seriesId)).items;
      if (_disposed || generation != _generation) return;
      episodes = loaded;
      notifyListeners();
    } on Object catch (e) {
      // Playback goes on without next and previous.
      AppLog.error('could not load the episode list', e);
    }
  }

  Future<void>? _creating;
  Future<void> _ensurePlayer() =>
      _creating ??= _createPlayer().whenComplete(() => _creating = null);

  Future<void> _createPlayer() async {
    if (_player != null) return;
    final previous = _hostTail;
    _hostTail = _hostLease = Completer<void>();
    var hostCreated = false;
    var ready = false;
    try {
      if (previous != null) await previous.future;
      if (_disposed) return;
      final adapter = await adapterOptions(prefAdapter.read(_state));
      if (_disposed) return;
      final hwnd = await _host.invokeMethod<int>('create');
      hostCreated = true;
      if (_disposed) return;
      final player = MpvPlayer(
        {...mpvOptions(hwnd!), ...options},
        lenient: {...userOptions, ...adapter},
        onLog: prefPlayerLogging.read(_state) ? AppLog.player : null,
      );
      if (player.rejected.isNotEmpty) {
        AppLog.info(
          'mpv rejected optional settings: ${player.rejected.join(', ')}',
        );
      }
      _player = player;
      _events = player.events.listen(_onEvent);
      for (final name in [
        'time-pos',
        'duration',
        'pause',
        'paused-for-cache',
        'eof-reached',
        'demuxer-cache-time',
        'demuxer-cache-duration',
        'demuxer-cache-state',
        'hwdec-current',
      ]) {
        player.observe(name);
      }
      player.setProperty('volume', '$volume');
      if (prefFullscreen.read(_state) && !_disposed) await setFullscreen(true);
      ready = true;
    } finally {
      if (!ready) await _releasePlayer(hostCreated: hostCreated);
    }
  }

  Future<void> _releasePlayer({required bool hostCreated}) async {
    final lease = _hostLease;
    if (lease == null) return;
    try {
      try {
        await _events?.cancel();
        if (fullscreen) await _host.invokeMethod<void>('setFullscreen', false);
      } finally {
        try {
          await _player?.dispose();
        } finally {
          if (hostCreated) await _host.invokeMethod<void>('destroy');
        }
      }
    } finally {
      _events = null;
      _player = null;
      _hostLease = null;
      if (identical(_hostTail, lease)) _hostTail = null;
      lease.complete();
    }
  }

  String? get diskDirectory => options['demuxer-cache-dir'];
  DiskBudget? _diskBudget;

  Future<void> _configureDiskCache(MediaRelay relay, MpvPlayer player) async {
    final directory = diskDirectory;
    if (directory == null) return;
    var available = 0;
    try {
      final usage = await diskUsage(directory);
      available =
          (prefDiskGB.read(_state).round().clamp(0, 128) << 30) - usage.bytes;
    } on FileSystemException {
      // Fall back to memory on an inaccessible drive.
    }
    if (_relay != relay) return;
    final budget = available * 98 ~/ 100;
    player.setProperty('cache-on-disk', budget > 0 ? 'yes' : 'no');
    if (budget > 0) {
      final disk = _diskBudget = DiskBudget(budget, () {
        if (_relay == relay) player.setProperty('cache-on-disk', 'no');
      });
      relay.onMediaBytes = disk.consume;
    }
  }

  /// (Re)loads the current item with new capabilities. No upstream URL reaches mpv.
  Future<void> _load() async {
    final player = _player, url = _url;
    if (_disposed || player == null || url == null) return;
    if (_fileLoaded) {
      _resumePaused = paused;
      _party?.beginLoad();
      player.commandAsync(['stop']);
    }
    _revoke();
    final load = _loadId;
    _fileLoaded = false;
    loading = true;
    buffering = false;
    _armSlowTimer();
    notifyListeners();
    // A restart publishes null before its new endpoint. Revoke immediately,
    // then let the next core change open the new relay with the same URL.
    if (!offline && !coreReady) return;
    try {
      final startPaused = _resumePaused || _party?.startPaused == true;
      if (offline) {
        player.setProperty('start', position > 0 ? '+$position' : 'none');
        player.setProperty('pause', startPaused ? 'yes' : 'no');
        player.setProperty('sub-delay', '$subDelay');
        await player.commandReply(['loadfile', url, 'replace']);
        return;
      }
      final relay = await MediaRelay.bind(
        currentCoreAuthority,
        Uri.parse(_client.serverUrl),
        _client.credentials,
        allowBadCert: _client.ignoreCertificateErrors,
        proxyPrivate: _client.proxyPrivate,
        routeOverride: _client.routeOverride,
      );
      if (load != _loadId) {
        await relay.close();
        return;
      }
      _relay = relay;
      await relay.prepare(url);
      if (load != _loadId) return;
      await _configureDiskCache(relay, player);
      if (load != _loadId) return;
      player.setProperty('sub-delay', '$subDelay');
      player.setProperty(
        'start',
        position > 0 && !live ? '+$position' : 'none',
      );
      player.setProperty('pause', startPaused ? 'yes' : 'no');
      player.setProperty('http-proxy', relay.address);
      await player.commandReply(relay.loadCommand);
    } on Object {
      if (load == _loadId) _fail();
    }
  }

  void _armSlowTimer() {
    _slowTimer?.cancel();
    _slowTimer = Timer(const Duration(seconds: 15), () {
      slow = true;
      // mpv can keep waiting for an interrupted range without reporting EOF.
      _slowTimer = Timer(const Duration(seconds: 30), _fail);
      notifyListeners();
    });
  }

  void _clearSlow() {
    _slowTimer?.cancel();
    slow = false;
  }

  void _onEvent(MpvEvent event) {
    if (_disposed) return;
    switch (event) {
      case MpvFileLoaded():
        final relay = _relay;
        final opened = _player?.getProperty('path');
        if (offline
            ? opened == null ||
                  _url == null ||
                  !path.windows.equals(opened, _url!)
            : relay == null || opened != relay.root) {
          return;
        }
        // The primary demuxer is open. Do not force its format on sub-add.
        _player!.setProperty('demuxer-lavf-format', '');
        _pendingOpen = null;
        _fileLoaded = true;
        if (!offline && !live && prefSeekPreview.read(_state)) {
          preview = SeekPreview(_client, item!, source!.id);
        }
        _readDuration(_player!.getProperty('duration'));
        paused = _player!.getProperty('pause') == 'yes';
        buffering = _player!.getProperty('paused-for-cache') == 'yes';
        _readBuffer(_player!);
        _party?.fileLoaded();
        loading = false;
        retrying = 0;
        buffering ? _armSlowTimer() : _clearSlow();
        _applyTracks();
        setProperties(zoom.properties);
        unawaited(_reporter?.tick());
        notifyListeners();
      case MpvEndFile(:final reason):
        if (reason == 4 && (offline || _relay?.root.isNotEmpty == true)) {
          _fail();
        }
      case MpvPropertyChange(:final name, :final value):
        _onProperty(name, value);
    }
  }

  void _readDuration(String? value) {
    final seconds = double.tryParse(value ?? '');
    if (seconds != null && seconds.isFinite && seconds > 0) duration = seconds;
  }

  void _onProperty(String name, String? value) {
    if (!_fileLoaded || finished) return;
    switch (name) {
      case 'time-pos':
        // Null while idle between loads: keep the last position for reloads and reports.
        final seconds = double.tryParse(value ?? '');
        if (seeking || seconds == null || !seconds.isFinite || seconds < 0) {
          return;
        }
        position = seconds;
        final firstSample = _party?.measured() ?? false;
        if (!live && !paused && !buffering && (offline || _relay != null)) {
          history?.advance(item!, position, duration);
          _reportWatched();
          _saveProgress();
          final kind = _segment;
          if (!scrubbing &&
              kind != null &&
              _skipMode(kind) == 'auto' &&
              _autoSkip.take(kind)) {
            _skip(kind, automatic: true);
            return;
          }
        }
        if (_retries > 0 && seconds > _retryFrom + 5) _retries = 0;
        unawaited(_reporter?.tick());
        // The seek bar does not need every frame.
        if (!firstSample && (seconds - _notifiedPosition).abs() < 0.25) return;
        _notifiedPosition = seconds;
        // Duration-only demuxers may keep the same lead while playback advances.
        _updateBuffer();
        if (!offline && !paused && !buffering && !scrubbing) _maybePreload();
      case 'duration':
        _readDuration(value);
        _updateBuffer();
      case 'pause':
        paused = value == 'yes';
        if (paused) history?.suspend();
      case 'paused-for-cache':
        buffering = value == 'yes';
        if (buffering) history?.suspend();
        if (!seeking) {
          buffering ? _armSlowTimer() : _clearSlow();
        }
      case 'demuxer-cache-state':
      case 'demuxer-cache-time':
      case 'demuxer-cache-duration':
        if (seeking) return;
        if (name == 'demuxer-cache-state') {
          _cache = decodeCacheState(value);
          _diskBudget?.observe(_cache);
        } else if (name == 'demuxer-cache-time') {
          _cacheTime = double.tryParse(value ?? '');
        } else {
          _cacheDuration = double.tryParse(value ?? '');
        }
        final old = buffered;
        _updateBuffer();
        if (old != buffered) {
          // Cache advances independently of time-pos, especially while paused.
          _bufferTimer ??= Timer(const Duration(milliseconds: 100), () {
            _bufferTimer = null;
            notifyListeners();
          });
        }
        return;
      case 'hwdec-current':
        hwdecCurrent = value ?? '';
      case 'eof-reached':
        if (seeking || value != 'yes') return;
        live || endedEarly(position: position, duration: duration)
            ? _fail()
            : _finish();
        return;
      default:
        return;
    }
    notifyListeners();
  }

  /// Reloads where playback stopped, up to [maxRetries] times in a row, then gives up.
  void _fail() {
    if (_disposed ||
        finished ||
        _url == null ||
        (_retryTimer?.isActive ?? false)) {
      return;
    }
    if (_fileLoaded) {
      _resumePaused = paused && !live;
      _party?.beginLoad();
    }
    _player?.commandAsync(['stop']);
    _revoke();
    _fileLoaded = false;
    buffering = false;
    _clearSlow();
    if (_fallbackUrl != null) {
      _url = _fallbackUrl;
      _fallbackUrl = null;
      loading = true;
      _retryTimer = Timer(Duration.zero, _load);
      notifyListeners();
      return;
    }
    if (offline || _retries >= maxRetries) {
      loading = false;
      retrying = 0;
      error = EmbyApiException('playback stopped and could not be resumed');
      unawaited(_reporter?.stopped(failed: true));
      notifyListeners();
      return;
    }
    _retries++;
    _retryFrom = position;
    retrying = _retries;
    loading = true;
    AppLog.info(
      'playback interrupted at ${position.toStringAsFixed(1)}s, reload $_retries of $maxRetries',
    );
    _retryTimer = Timer(retryDelay(_retries), _load);
    notifyListeners();
  }

  void _finish() {
    if (finished) return;
    finished = true;
    _clearSlow();
    buffering = false;
    history?.finish();
    _revoke();
    if (duration > 0) position = duration;
    unawaited(_reporter?.stopped());
    _reportWatched(ended: true);
    endForward(cancel: true);
    if (next != null && canChangeMedia && prefAutoplay.read(_state)) {
      countdown = prefCountdown.read(_state).clamp(5, 15);
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        countdown = countdown! - 1;
        if (countdown! <= 0) {
          playNext();
        } else {
          notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  void cancelCountdown() {
    _countdownTimer?.cancel();
    countdown = null;
    notifyListeners();
  }

  void playNext() {
    if (!canChangeMedia) return;
    final episode = next;
    if (episode != null) playEpisode(episode);
  }

  void playEpisode(BaseItem episode) {
    unawaited(
      open(
        episode.id,
        startTicks: offline ? null : episode.userData?.playbackPositionTicks,
      ),
    );
  }

  void playPrevious() {
    if (!canChangeMedia) return;
    final episode = previous;
    if (episode != null) unawaited(open(episode.id));
  }

  /// Starts over after [error], from where playback stopped.
  void retry() {
    if (_pendingOpen == null && item == null) return;
    final target =
        _pendingOpen ??
        _OpenRequest(
          id: item!.id,
          copy: _local,
          startTicks: secondsToTicks(position),
          selection: currentSelection,
          localSubtitle: localSubtitle,
        );
    unawaited(_open(target));
  }

  /// The tracks in use, so reopening at another position keeps them.
  PlaybackSelection get currentSelection => PlaybackSelection(
    sourceId: source?.id,
    audioIndex: audioIndex,
    subtitleIndex: subtitleIndex ?? -1,
    secondaryIndex: secondaryIndex ?? -1,
  );

  // --- Teardown ---------------------------------------------------------------

  void _cancelTimers() {
    _retryTimer?.cancel();
    _slowTimer?.cancel();
    _countdownTimer?.cancel();
  }

  /// Stops playback and releases the video window. Completes once the server has the stop
  /// report, or after four seconds without an answer. Safe to call twice and without awaiting.
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _saveProgress(force: true);
    _forwardTimer?.cancel();
    _party?.detach();
    _disposed = true;
    _discardNext();
    _revoke();
    unawaited(_network.cancel());
    unawaited(_routes.cancel());
    _generation++;
    _cancelTimers();
    // Sent first and awaited last, so the report travels while the player is torn down.
    final reported = Future.wait<void>([
      _progressWrite,
      ?history?.pending,
      ..._pendingStops.values,
      ?_reporter?.stopped(),
    ]).timeout(const Duration(seconds: 4), onTimeout: () => []);
    try {
      try {
        await _creating;
      } on Object {
        // The opening call reports creation errors; the host lease is already released.
      }
      await _releasePlayer(hostCreated: _player != null);
    } finally {
      await reported;
      if (identical(active, this)) active = null;
    }
  }
}
