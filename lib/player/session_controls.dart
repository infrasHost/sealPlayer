// What the page can ask of a playback session: transport, tracks, skipping, settings.
part of 'playback_session.dart';

extension PlaybackControls on PlaybackSession {
  void togglePause() {
    if (!canPause) return;
    if (_party case final party?) {
      if (party.waiting) return party.hold();
      if (!party.publishing) return party.request({'paused': !paused});
    }
    if (finished) return seek(0);
    _pauseTo(!paused);
  }

  void _pauseTo(bool target) {
    if (paused == target) return;
    _player?.setProperty('pause', target ? 'yes' : 'no');
    unawaited(
      _reporter?.event(target ? ProgressEvent.pause : ProgressEvent.unpause),
    );
  }

  void seek(double seconds) {
    if (!canSeek || !_fileLoaded || live || !seconds.isFinite) return;
    if (_party case final party? when !party.publishing) {
      party.manualSeek();
      return party.request({
        'positionMs': (seconds.clamp(0.0, duration) * 1000).round(),
      });
    }
    _autoSkip.manualSeek(_segments, position, seconds, duration);
    _seekTo(seconds);
  }

  void _seekTo(double seconds) {
    final player = _player;
    if (player == null || !_fileLoaded || live) return;
    final target = seconds.clamp(
      0.0,
      duration > 0 ? duration : double.maxFinite,
    );
    if (finished) {
      // Leaving the end: this play was already reported as stopped, so it starts again.
      unawaited(
        _open(
          _OpenRequest(
            id: item!.id,
            copy: _local,
            startTicks: secondsToTicks(target),
            selection: currentSelection,
            localSubtitle: localSubtitle,
          ),
        ),
      );
      return;
    }
    history?.suspend();
    _party?.seeking();
    position = target;
    _resetBuffer();
    _notifiedPosition = target;
    _seekTimer?.cancel();
    _seekTimer = Timer(const Duration(milliseconds: 80), () async {
      final pending = _seekTimer;
      _armSlowTimer();
      try {
        await player.commandReply(['seek', '$target', 'absolute+exact']);
        // A command reply only means mpv accepted the seek. Keep stale
        // time-pos and EOF notifications out until the demuxer settles.
        do {
          await Future<void>.delayed(const Duration(milliseconds: 40));
          if (_seekTimer != pending) return;
        } while (player.getProperty('seeking') == 'yes');
        _seekTimer = null;
        if (!buffering) _clearSlow();
        if (player.getProperty('eof-reached') == 'yes') {
          _onProperty('eof-reached', 'yes');
          return;
        }
        _onProperty('time-pos', player.getProperty('time-pos'));
        _readBuffer(player);
        unawaited(_reporter?.event(ProgressEvent.timeUpdate));
        _changed();
      } on Object {
        if (_seekTimer == pending) _fail();
      }
    });
    _changed();
  }

  void seekBy(double seconds) => seek(position + seconds);

  double seekStep({required bool ahead, bool large = false}) {
    final seconds = ahead ? forward : rewind;
    final step = large ? (seconds * 3).clamp(30.0, 180.0) : seconds;
    return ahead ? step : -step;
  }

  /// Delay the single jump until release, so holding never skips a frame first.
  void beginForward() {
    if (_forwardTimer != null || live || _disposed) return;
    _forwardTimer = Timer(const Duration(milliseconds: 350), () {
      if (loading || finished || !canSetSpeed || error != null) return;
      _normalSpeed = speed;
      setSpeed(holdRate);
    });
  }

  void endForward({bool cancel = false}) {
    if (_forwardTimer == null) return;
    _forwardTimer!.cancel();
    _forwardTimer = null;
    final previous = _normalSpeed;
    _normalSpeed = null;
    if (previous != null) {
      setSpeed(previous);
    } else if (!cancel) {
      seekBy(forward);
    }
  }

  void previousChapter() {
    final target = previousChapterStart(chapterStarts, position);
    if (target != null) seek(target);
  }

  void nextChapter() {
    final target = nextChapterStart(chapterStarts, position);
    if (target != null) seek(target);
  }

  void setVolume(int value) {
    final clamped = value.clamp(0, volumeMax);
    _state.put('volume', clamped);
    _player?.setProperty('volume', '$clamped');
    if (muted && clamped > 0) {
      muted = false;
      _player?.setProperty('mute', 'no');
    }
    unawaited(_reporter?.event(ProgressEvent.volumeChange));
    _changed();
  }

  void toggleMute() {
    muted = !muted;
    _player?.setProperty('mute', muted ? 'yes' : 'no');
    unawaited(_reporter?.event(ProgressEvent.volumeChange));
    _changed();
  }

  void setSpeed(double value) {
    if (!canSetSpeed) return;
    _party?._syncPolicy.normalSpeed = value;
    _speedTo(value);
  }

  void _speedTo(double value) {
    if (live) return;
    speed = value;
    _player?.setProperty('speed', '$value');
    unawaited(_reporter?.event(ProgressEvent.playbackRateChange));
    _changed();
  }

  /// Switches between hardware and software decoding; stays in force for later items.
  void toggleSoftwareDecoding() {
    softwareDecoding = !softwareDecoding;
    final configured = userOptions['hwdec'] ?? options['hwdec'];
    _player?.setProperty(
      'hwdec',
      softwareDecoding
          ? 'no'
          : configured == null || configured == 'no'
          ? 'auto-safe'
          : configured,
    );
    _changed();
  }

  Future<void> setFullscreen(bool on) async {
    if (fullscreen == on) return;
    fullscreen = on;
    _changed();
    await _host.invokeMethod<void>('setFullscreen', on);
  }

  /// Toggles mpv's built-in stats script. Its OSD content and styling belong
  /// entirely to mpv, so no Flutter overlay is drawn for it.
  void toggleStats() {
    statsVisible = !statsVisible;
    _player?.command(['script-binding', 'stats/display-stats-toggle']);
    _changed();
  }

  void setAudio(MediaStream stream) {
    audioIndex = stream.index;
    _applyAudio();
    unawaited(_reporter?.event(ProgressEvent.audioTrackChange));
    _changed();
  }

  /// Null turns subtitles off.
  void setSubtitle(MediaStream? stream) {
    localSubtitle = null;
    subtitleIndex = stream?.index;
    if (stream != null && stream.index == secondaryIndex) secondaryIndex = null;
    _applySubtitles();
    unawaited(_reporter?.event(ProgressEvent.subtitleTrackChange));
    _changed();
  }

  /// The second subtitle line, shown at the top of the picture. Null turns it off.
  void setSecondarySubtitle(MediaStream? stream) {
    secondaryIndex = stream?.index;
    _applySubtitles();
    _changed();
  }

  /// Plays another version of the same item from the current position, and remembers the choice.
  void setSource(MediaSourceInfo chosen) {
    if (!canChangeMedia) return;
    final current = item;
    if (current == null || chosen.id == source?.id) return;
    unawaited(
      open(
        current.id,
        startTicks: secondsToTicks(position),
        selection: PlaybackSelection(sourceId: chosen.id),
      ),
    );
  }

  /// Saves the current frame into [directory] and returns the file path.
  String screenshot({
    required String directory,
    required String format,
    required bool subtitles,
  }) {
    Directory(directory).createSync(recursive: true);
    final path =
        '$directory${Platform.pathSeparator}${screenshotName(item?.name ?? '', position, format)}';
    _player!.command([
      'screenshot-to-file',
      path,
      subtitles ? 'subtitles' : 'video',
    ]);
    return path;
  }

  void _applyTracks() {
    _applyAudio();
    _applySubtitles();
  }

  MediaStream? _stream(int? index) => index == null
      ? null
      : source?.mediaStreams.where((s) => s.index == index).firstOrNull;

  void _applyAudio() {
    final stream = _stream(audioIndex);
    final id = stream == null ? null : embeddedTrackId(source!, stream);
    _player?.setProperty('aid', id == null ? 'auto' : '$id');
  }

  Future<void> _applySubtitles() async {
    final player = _player, relay = _relay;
    if (player == null || (!offline && relay == null) || !_fileLoaded) return;
    final load = _loadId;
    final change = ++_trackChange;
    bool current() =>
        !_disposed && _fileLoaded && load == _loadId && change == _trackChange;
    Future<String> id(MediaStream? stream, String? local) async {
      if (local == null && stream == null) return 'no';
      final embedded = stream == null ? null : embeddedTrackId(source!, stream);
      if (embedded != null) return '$embedded';
      if (offline && stream != null) {
        if (!_local!.subtitles.containsKey(stream.index)) return 'no';
        local = _local!.subtitlePath(stream.index);
      }
      final key = local ?? stream!.index;
      final previous = _addedSids[key];
      if (previous != null) return previous;
      final location =
          local ??
          relay!.subtitle(
            _client.buildSubtitleUrl(item!.id, source!.id, stream!),
          );
      final result = _addedSids[key] = () async {
        await player.commandReply([
          'sub-add',
          location,
          'auto',
          stream?.label ?? File(location).uri.pathSegments.last,
        ]);
        if (load != _loadId) return 'no';
        final count = int.parse(player.getProperty('track-list/count')!);
        for (var i = 0; i < count; i++) {
          final name = player.getProperty('track-list/$i/external-filename');
          if (name == location ||
              (local != null &&
                  name != null &&
                  path.windows.equals(name, local))) {
            return player.getProperty('track-list/$i/id')!;
          }
        }
        throw StateError('subtitle unavailable');
      }();
      try {
        return await result;
      } catch (_) {
        if (identical(_addedSids[key], result)) _addedSids.remove(key);
        rethrow;
      }
    }

    if (offline) {
      for (final track in source!.subtitleStreams.where((s) => s.isExternal)) {
        if (!current()) return;
        try {
          await id(track, null);
        } catch (e) {
          AppLog.error('Offline subtitle unavailable', e);
        }
      }
    }
    for (final (property, stream, local) in [
      ('sid', _stream(subtitleIndex), localSubtitle),
      ('secondary-sid', _stream(secondaryIndex), null),
    ]) {
      try {
        final selected = await id(stream, local);
        if (!current()) return;
        player.setProperty(property, selected);
      } on Object catch (e) {
        if (!current()) return;
        player.setProperty(property, 'no');
        AppLog.info(
          'could not select subtitle (${e is MpvException ? e.code : e.runtimeType})',
        );
      }
    }
  }

  /// Jumps over the intro, or past the credits: to the next episode when there is one.
  void skip() {
    final kind = skippable;
    if (kind != null) _skip(kind, automatic: false);
  }

  void _skip(SkipKind kind, {required bool automatic}) {
    if (kind == SkipKind.intro) return _seekTo(_segments.introEnd!);
    _reportWatched(ended: true);
    final episode = next;
    if (episode == null || automatic && !prefAutoplay.read(_state)) {
      return _seekTo(duration);
    }
    // Leaving at the credits counts as having watched the episode.
    history?.finish();
    if (offline) return playNext();
    final reporter = _reporter, id = item!.id, client = _client;
    unawaited(() async {
      await reporter?.stopped();
      try {
        await client.setPlayed(id, true);
      } on Object catch (e) {
        AppLog.error('could not mark the episode as watched', e);
      }
    }());
    playNext();
  }

  /// Downloaded subtitles of the current item, newest first.
  List<String> get localSubtitles {
    if (offline) return const [];
    final directory = Directory(
      '$subtitleDir${Platform.pathSeparator}${item?.id}',
    );
    if (item == null || !directory.existsSync()) return const [];
    final files = directory.listSync().whereType<File>().toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return [for (final file in files) file.path];
  }

  /// Shows a downloaded subtitle file in place of the server's subtitles.
  void setLocalSubtitle(String path) {
    localSubtitle = path;
    subtitleIndex = null;
    _applySubtitles();
    _changed();
  }

  void setSubDelay(double seconds) {
    subDelay = (seconds * 10).round() / 10;
    _player?.setProperty('sub-delay', '$subDelay');
    _changed();
  }

  /// Applies settings changed while playing, such as the subtitle style.
  void setProperties(Map<String, String> properties) {
    for (final entry in properties.entries) {
      try {
        _player?.setProperty(entry.key, entry.value);
      } on MpvException catch (e) {
        AppLog.error('could not apply ${entry.key}', e);
      }
    }
  }

  /// Continues from the current position through another route of the same server.
  void switchClient(EmbyClient client) {
    if (offline || _online == null) {
      _online = client;
      return;
    }
    final previous = _client;
    final changed =
        previous.serverUrl != client.serverUrl ||
        previous.routeOverride != client.routeOverride ||
        previous.proxyPrivate != client.proxyPrivate ||
        previous.ignoreCertificateErrors != client.ignoreCertificateErrors ||
        previous.credentials.authorizationHeader !=
            client.credentials.authorizationHeader;
    _discardNext();
    _online = client;
    preview?.updateClient(client);
    _reporter?.switchClient(client);
    for (final reporter in _pendingStops.keys) {
      reporter.switchClient(client);
    }
    if (changed) retry();
  }
}
