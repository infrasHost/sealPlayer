part of 'playback_session.dart';

extension WatchTogether on PlaybackSession {
  /// Start publishing the picture already on screen without reopening mpv.
  void shareCurrent(
    RoomLaunch launch,
    String itemId, {
    OfflineRecord? download,
  }) {
    final active = launch.room;
    if (_disposed ||
        _party != null ||
        loading ||
        live ||
        error != null ||
        item?.id != itemId ||
        !_validCopy(download, launch.serverId) ||
        source == null ||
        !_fileLoaded ||
        !active.ready ||
        !active.publishing ||
        !active.can('media.update') ||
        launch.shareEpoch != active.epoch ||
        launch.revision != active.revision) {
      throw const BeaconError('stale_media');
    }
    _party = _WatchParty(this, launch)..fileLoaded();
    _changed();
  }

  bool _validCopy(OfflineRecord? copy, String serverId) {
    final current = _local;
    if (current == null) return copy == null;
    final checked = copy ?? current;
    return checked.id == current.id &&
        checked.createdAt == current.createdAt &&
        checked.serverId == accountId &&
        checked.nativeId == serverId;
  }

  Future<void> openRoom(
    RoomLaunch launch,
    String itemId,
    PlaybackSelection selection,
    int startTicks, {
    OfflineRecord? download,
  }) async {
    final active = launch.room;
    final share = launch.shareEpoch != null;
    final valid = share
        ? launch.shareEpoch == active.epoch &&
              active.publishing &&
              active.can('media.update')
        : active.media?['itemId'] == itemId &&
              active.media?['serverId'] == launch.serverId;
    if (_disposed || _party != null) return;
    if (!active.ready ||
        active.revision != launch.revision ||
        !valid ||
        download != null &&
            (download.serverId != accountId ||
                download.nativeId != launch.serverId ||
                download.item.id != itemId ||
                download.source.id != selection.sourceId)) {
      loading = false;
      error = const BeaconError('stale_media');
      _changed();
      return;
    }
    _party = _WatchParty(this, launch);
    if (download != null &&
        _fileLoaded &&
        !finished &&
        error == null &&
        _validCopy(download, launch.serverId)) {
      _party!.fileLoaded();
      _changed();
      return;
    }
    if (!share) startTicks = _party!.startTicks;
    await _open(
      _OpenRequest(
        id: itemId,
        selection: selection,
        startTicks: startTicks,
        copy: download,
      ),
    );
  }

  void chooseAlternative(MediaSourceInfo? version) {
    final request = _pendingOpen;
    final party = _party;
    if (request == null ||
        party == null ||
        !party.room.ready ||
        party.revision != party.room.revision ||
        error is! VersionMissing) {
      return;
    }
    unawaited(
      _open(
        _OpenRequest(
          id: request.id,
          startTicks: party.sharing ? request.startTicks : party.startTicks,
          selection: version == null
              ? request.selection
              : PlaybackSelection(sourceId: version.id),
          copy: (error as VersionMissing).downloads
              .where((copy) => copy.source.id == version?.id)
              .firstOrNull,
        ),
      ),
    );
  }

  bool get canAcceptRequest => _party?.canAccept ?? false;

  bool get requestSent => _party?._requestNotice?.isActive ?? false;

  void acceptRequest() => _party?.accept();

  bool get canAlign => _party?.canAlign ?? false;

  void alignProgress() => _party?.align();
}

/// Bound only to a playback explicitly opened from the room. Local controls and
/// remote corrections take separate paths, so a correction cannot send a request.
class _WatchParty {
  _WatchParty(this.player, RoomLaunch launch)
    : room = launch.room,
      serverId = launch.serverId,
      revision = launch.revision,
      shareEpoch = launch.shareEpoch,
      _syncPolicy = WatchSync(player.speed),
      _epoch = launch.room.epoch {
    _readPreferences();
    _changes = player._state.watch().listen((event) {
      if (event.key == prefSyncMode.key || event.key == prefSyncTolerance.key) {
        _readPreferences();
        _restoreSpeed();
        player._changed();
      }
    });
    player.addListener(_schedule);
    room.addListener(_roomChanged);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _sync());
  }

  final PlaybackSession player;
  final BeaconRoom room;
  final String serverId;
  final WatchSync _syncPolicy;
  final _clock = Stopwatch()..start();
  late final StreamSubscription<BoxEvent> _changes;
  late final Timer _timer;
  Timer? _requestNotice;
  int revision, _epoch;
  int? shareEpoch;
  bool get sharing => shareEpoch != null;
  bool waiting = false;
  ({int revision, int generation})? _sentMedia;
  bool _scheduled = false, _busy = false, _dirty = false;
  bool _sampled = false, _seek = false;
  bool _initialSync = false;
  String? _mismatch;
  int _lastSent = 0, _lastSeek = -10000, _stateNo = 0;
  (bool, bool, double)? _last;
  String? _status, _error;
  String? get problem => _mismatch ?? _error;
  bool get publishing => room.ready && room.publishing;
  bool get canAccept =>
      publishing &&
      player._fileLoaded &&
      player.error == null &&
      _sampled &&
      !sharing &&
      _mismatch == null &&
      revision == room.revision &&
      room.request != null;
  bool get canChangeMedia =>
      publishing && _mismatch == null && room.can('media.update');
  bool allowed(String action) =>
      room.ready &&
      _mismatch == null &&
      (publishing ||
          (room.sourceOnline && room.can('playback.request.$action')));
  bool get startPaused => !publishing || _mismatch != null;
  int get startTicks {
    if (!publishing && _syncPolicy.mode == SyncMode.playPause) return 0;
    final state = room.playback;
    if (state == null) return 0;
    final ms = room.sourceOnline && room.snapshot['awaitingPlayback'] != true
        ? positionMs(state, room.now)
        : state['positionMs'] as int;
    return ms.clamp(0, 900719925474099) * 10000;
  }

  void _readPreferences() => _syncPolicy.configure(
    player._state.get(prefSyncMode.key),
    player._state.get(prefSyncTolerance.key),
  );

  void _restoreSpeed() {
    _syncPolicy.suspend();
    if (player.speed != _syncPolicy.normalSpeed) {
      player._speedTo(_syncPolicy.normalSpeed);
    }
  }

  bool get canAlign =>
      room.ready &&
      room.source != room.id &&
      _syncPolicy.mode == SyncMode.playPause &&
      room.sourceOnline &&
      room.playback != null &&
      room.snapshot['awaitingPlayback'] != true &&
      revision == room.revision &&
      _mismatch == null &&
      player._fileLoaded &&
      !player.seeking &&
      !player.buffering &&
      player.error == null;

  void manualSeek() {
    _syncPolicy.manualSeek(_clock.elapsedMilliseconds);
    _restoreSpeed();
  }

  void align() {
    if (!canAlign) return;
    manualSeek();
    player._seekTo(positionMs(room.playback!, room.now) / 1000);
  }

  void beginLoad() {
    _restoreSpeed();
    _sampled = false;
    _last = null;
    _seek = false;
    _error = null;
  }

  void fileLoaded() {
    _sampled = false;
    _initialSync = !room.publishing;
    if (!player.seeking) _samplePosition();
  }

  void _samplePosition() {
    final value = double.tryParse(
      player._player?.getProperty('time-pos') ?? '',
    );
    if (value != null && value.isFinite && value >= 0) {
      player.position = value;
      _sampled = true;
    }
  }

  void seeking() {
    _sampled = false;
    _seek = publishing;
    _lastSeek = room.now;
  }

  bool measured() {
    if (_sampled) return false;
    _sampled = true;
    return true;
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    scheduleMicrotask(() {
      _scheduled = false;
      _sync();
    });
  }

  void _roomChanged() {
    if (room.closed) {
      detach();
      player._changed();
      return;
    }
    if (_epoch != room.epoch || !room.ready) {
      _requestNotice?.cancel();
      if (!room.ready &&
          !room.publishing &&
          player._fileLoaded &&
          !player.finished) {
        player._pauseTo(true);
      }
      _restoreSpeed();
      if (_epoch != room.epoch) _seek = false;
      _epoch = room.epoch;
      _last = null;
      _status = null;
      if (!room.publishing) waiting = false;
    }
    if (!canChangeMedia && player.countdown != null) player.cancelCountdown();
    player._changed();
  }

  void request(Json data) {
    if (room.media == null || revision != room.revision || !room.ready) return;
    final epoch = room.epoch;
    final version = revision;
    _send('playback.request', data).then((_) {
      if (!_timer.isActive ||
          !room.ready ||
          epoch != room.epoch ||
          version != room.revision) {
        return;
      }
      _requestNotice?.cancel();
      _requestNotice = Timer(const Duration(seconds: 3), player._changed);
      player._changed();
    }).ignore();
  }

  void hold() {
    waiting = false;
    player._changed();
  }

  void accept() {
    final request = room.request;
    if (!canAccept || request == null) return;
    room.dismissRequest();
    if (request['paused'] case final bool paused) {
      waiting = false;
      player._pauseTo(paused);
    } else if (request['positionMs'] case final int position) {
      player._seekTo(position / 1000);
    }
    player._changed();
  }

  Future<void> _send(String type, Json data) async {
    try {
      await room.write(type, data);
      _error = null;
    } on Object catch (e) {
      _error = e is BeaconError ? e.code : 'network';
      if (_timer.isActive && type == 'playback.request') player._changed();
      rethrow;
    }
  }

  void _newMedia() {
    _requestNotice?.cancel();
    revision = room.revision;
    _last = null;
    _status = null;
    _stateNo = 0;
    waiting = false;
    // A newer local selection can be loading when the last write echoes back.
    if (sharing && _sentMedia?.revision == revision) {
      if (_sentMedia!.generation == player._generation) shareEpoch = null;
      return;
    }
    shareEpoch = null;
    try {
      final media = room.media;
      if (media == null) throw const BeaconError('stale_source');
      final item = roomItem(media, serverId);
      _mismatch = null;
      // A reconnect can deliver the source's own media update after an
      // acknowledgement was lost. Never restart it at a stale room position.
      final pending = player._pendingOpen;
      if (publishing &&
          (pending?.id ?? player.item?.id) == item &&
          (pending?.selection?.sourceId ?? player.source?.id) ==
              media['mediaSourceId'] &&
          player.error == null) {
        return;
      }
      unawaited(
        player._open(
          _OpenRequest(
            id: item,
            startTicks: startTicks,
            selection: PlaybackSelection(sourceId: media['mediaSourceId']),
            matchRoom: true,
          ),
        ),
      );
    } on BeaconError catch (e) {
      _mismatch = e.code;
      player._changed();
    }
  }

  Future<void> _sync() async {
    if (!_timer.isActive || !room.ready) return;
    if (_busy) {
      _dirty = true;
      return;
    }
    _busy = true;
    try {
      if (sharing && (shareEpoch != room.epoch || !canChangeMedia)) {
        shareEpoch = null;
        _newMedia();
      } else if (revision != room.revision) {
        _newMedia();
      }
      // A paused seek to the same frame may not emit a time-pos change.
      if (!_sampled &&
          player._fileLoaded &&
          !player.seeking &&
          !player.finished &&
          room.now - _lastSeek >= 250 &&
          player._player?.getProperty('seeking') != 'yes') {
        _samplePosition();
      }
      final ready =
          player._fileLoaded &&
          !player.seeking &&
          !player.loading &&
          player.error == null &&
          (_sampled || player.finished);
      if (sharing && ready) {
        final local = player._local;
        if (local != null &&
            player.downloads != null &&
            !player.downloads!
                .roomCopies(local.serverId)
                .any(
                  (copy) =>
                      copy.id == local.id &&
                      copy.createdAt == local.createdAt &&
                      copy.nativeId == serverId,
                )) {
          _mismatch = 'offline_identity';
          shareEpoch = null;
          player._changed();
          return;
        }
        final generation = player._generation;
        final media = embyMedia(
          serverId,
          player.item!.id,
          player.source!.id,
          duration: player.duration,
        );
        await _send('media.update', {'media': media});
        _sentMedia = (revision: revision + 1, generation: generation);
        if (_timer.isActive && revision == room.revision && room.ready) {
          await room.refresh();
        }
        return;
      }
      if (_mismatch != null && player._fileLoaded) player._pauseTo(true);
      if (room.media == null) return;
      final unmatched = player.error != null || _mismatch != null;
      final status = unmatched
          ? 'unmatched'
          : player.buffering || player.retrying > 0
          ? 'buffering'
          : player.loading
          ? 'loading'
          : 'ready';
      if (_status != status) {
        await _send('member.status', {'status': status});
        if (!_timer.isActive || revision != room.revision) return;
        _status = status;
        _dirty = true;
        return;
      }
      if (!ready || unmatched || sharing) return;
      if (publishing) {
        await _publish();
      } else if (room.source != room.id) {
        _follow();
      }
    } on Object catch (e) {
      _error = e is BeaconError ? e.code : 'network';
      _dirty = false;
    } finally {
      _busy = false;
      if (_dirty) {
        _dirty = false;
        _schedule();
      }
    }
  }

  Future<void> _publish() async {
    final blocked =
        room.policy == 'wait_all' &&
        room.devices.any(
          (d) =>
              d['sessionId'] != room.id &&
              d['online'] == true &&
              d['client'] == 'player' &&
              d['status'] == 'buffering',
        );
    if (!player.finished && blocked && !player.paused && !waiting) {
      waiting = true;
      player._pauseTo(true);
      return;
    }
    if (!blocked && waiting) {
      waiting = false;
      player._pauseTo(false);
      return;
    }
    final paused = player.paused || player.finished;
    final flags = (paused, player.buffering, player.speed);
    final time = room.now;
    if (!_seek && _last == flags && (paused || time - _lastSent < 3000)) return;
    final previous = room.playback?['stateNo'] as int? ?? 0;
    if (_stateNo < previous) _stateNo = previous;
    final type = _seek
        ? 'seek'
        : _last == null
        ? 'state'
        : _last!.$1 != paused
        ? (paused ? 'pause' : 'play')
        : _last!.$3 != player.speed
        ? 'rate'
        : 'state';
    final generation = player._generation, lastSeek = _lastSeek;
    final epoch = room.epoch;
    await _send('playback.$type', {
      'stateNo': ++_stateNo,
      'sampledAtMs': time,
      'positionMs': (player.position * 1000).round().clamp(0, 9007199254740991),
      'rate': player.speed,
      'paused': paused,
      'buffering': player.buffering,
    });
    if (player._generation == generation &&
        room.epoch == epoch &&
        revision == room.revision) {
      if (_lastSeek == lastSeek) _seek = false;
      _last = flags;
      _lastSent = time;
    }
  }

  void _follow() {
    if (player.buffering || player.scrubbing) {
      _restoreSpeed();
      return;
    }
    final playback = room.playback;
    if (playback == null ||
        !room.sourceOnline ||
        playback['buffering'] == true ||
        room.snapshot['awaitingPlayback'] == true) {
      _restoreSpeed();
      if (!player.finished) player._pauseTo(true);
      return;
    }
    final paused = playback['paused'] == true;
    final target = (positionMs(playback, room.now) / 1000).clamp(
      0.0,
      player.duration > 0 ? player.duration : double.maxFinite,
    );
    if (_initialSync) {
      _initialSync = false;
      // The room may have sought again while mpv was still opening the file.
      if (_syncPolicy.mode != SyncMode.playPause &&
          (target - player.position).abs() > .25) {
        room.corrections++;
        player._seekTo(target);
        return;
      }
    }
    final action = _syncPolicy.follow(
      now: _clock.elapsedMilliseconds,
      difference: target - player.position,
      paused: paused,
      explicitSeek: room.explicitSeek || player.finished,
    );
    if (action.speed != player.speed) {
      if (action.speed != _syncPolicy.normalSpeed) room.corrections++;
      player._speedTo(action.speed);
    }
    if (action.seek) {
      room.corrections++;
      player._seekTo(target);
      if (!player._fileLoaded) return;
    }
    if (!player.finished) player._pauseTo(paused);
  }

  void detach() {
    _timer.cancel();
    unawaited(_changes.cancel());
    _requestNotice?.cancel();
    room.removeListener(_roomChanged);
    player.removeListener(_schedule);
    player._party = null;
    if (!room.closed &&
        room.ready &&
        revision == room.revision &&
        room.media != null) {
      if (room.publishing && _sampled && !sharing && _mismatch == null) {
        final previous = room.playback?['stateNo'] as int? ?? 0;
        if (_stateNo < previous) _stateNo = previous;
        room.write('playback.pause', {
          'stateNo': ++_stateNo,
          'positionMs': (player.position * 1000).round(),
          'sampledAtMs': room.now,
          'paused': true,
          'buffering': false,
          'rate': player.speed,
        }).ignore();
      }
      room.write('member.status', {'status': 'unmatched'}).ignore();
    }
    _restoreSpeed();
    if (waiting) player._pauseTo(false);
  }
}
