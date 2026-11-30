// What the page can ask of a playback session: transport, tracks, skipping, settings.
part of 'playback_session.dart';

extension PlaybackControls on PlaybackSession {
  void togglePause() {
    if (finished) return seek(0);
    _player?.setProperty('pause', paused ? 'no' : 'yes');
    unawaited(_reporter?.event(paused ? ProgressEvent.unpause : ProgressEvent.pause));
  }

  void seek(double seconds) {
    final player = _player;
    if (player == null || !_fileLoaded || live) return;
    final target = seconds.clamp(0.0, duration > 0 ? duration : double.maxFinite);
    if (finished) {
      // Leaving the end: this play was already reported as stopped, so it starts again.
      unawaited(open(item!.id, startTicks: secondsToTicks(target), selection: currentSelection));
      return;
    }
    position = target;
    _notifiedPosition = target;
    player.commandAsync(['seek', '$target', 'absolute']);
    unawaited(_reporter?.event(ProgressEvent.timeUpdate));
    _changed();
  }

  void seekBy(double seconds) => seek(position + seconds);

  void previousChapter() {
    final target = previousChapterStart(chapterStarts, position);
    if (target != null) seek(target);
  }

  void nextChapter() {
    final target = nextChapterStart(chapterStarts, position);
    if (target != null) seek(target);
  }

  void setVolume(int value) {
    final clamped = value.clamp(0, 100);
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
    if (live) return;
    speed = value;
    _player?.setProperty('speed', '$value');
    unawaited(_reporter?.event(ProgressEvent.playbackRateChange));
    _changed();
  }

  /// Switches between hardware and software decoding; stays in force for later items.
  void toggleSoftwareDecoding() {
    softwareDecoding = !softwareDecoding;
    _player?.setProperty('hwdec', softwareDecoding ? 'no' : 'auto-safe');
    _changed();
  }

  Future<void> setFullscreen(bool on) async {
    if (fullscreen == on) return;
    fullscreen = on;
    _changed();
    await _host.invokeMethod<void>('setFullscreen', on);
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
    final current = item;
    if (current == null || chosen.id == source?.id) return;
    _state.put('version.${current.id}', chosen.id);
    unawaited(open(
      current.id,
      startTicks: secondsToTicks(position),
      selection: PlaybackSelection(
        sourceId: chosen.id,
        audioIndex: audioIndex,
        subtitleIndex: subtitleIndex ?? -1,
        secondaryIndex: secondaryIndex ?? -1,
      ),
    ));
  }

  /// Saves the current frame into [directory] and returns the file path.
  String screenshot({required String directory, required String format, required bool subtitles}) {
    Directory(directory).createSync(recursive: true);
    final path = '$directory${Platform.pathSeparator}${screenshotName(item?.name ?? '', position, format)}';
    _player!.command(['screenshot-to-file', path, subtitles ? 'subtitles' : 'video']);
    return path;
  }

  void _applyTracks() {
    _applyAudio();
    _applySubtitles();
  }

  MediaStream? _stream(int? index) =>
      index == null ? null : source?.mediaStreams.where((s) => s.index == index).firstOrNull;

  void _applyAudio() {
    final stream = _stream(audioIndex);
    final id = stream == null ? null : embeddedTrackId(source!, stream);
    _player?.setProperty('aid', id == null ? 'auto' : '$id');
  }

  void _applySubtitles() {
    final player = _player;
    if (player == null || !_fileLoaded) return;
    try {
      final local = localSubtitle;
      player.setProperty(
        'sid',
        local != null
            ? _added(local, local, local.split(Platform.pathSeparator).last)
            : _subtitleId(_stream(subtitleIndex)) ?? 'no',
      );
      player.setProperty('secondary-sid', _subtitleId(_stream(secondaryIndex)) ?? 'no');
    } on MpvException catch (e) {
      // A subtitle the server could not deliver must not stop the film.
      AppLog.error('could not select subtitle', e);
    }
  }

  /// The mpv id of [stream], adding it to the player first when it is an external file.
  String? _subtitleId(MediaStream? stream) {
    if (stream == null) return null;
    final embedded = embeddedTrackId(source!, stream);
    if (embedded != null) return '$embedded';
    return _added(stream.index, _client.buildSubtitleUrl(item!.id, source!.id, stream), stream.label);
  }

  /// Adds a subtitle file or URL to the player once per load and returns its mpv id.
  String _added(Object key, String location, String title) => _addedSids.putIfAbsent(key, () {
        final player = _player!;
        player.command(['sub-add', location, 'auto', title]);
        final count = int.parse(player.getProperty('track-list/count')!);
        return player.getProperty('track-list/${count - 1}/id')!;
      });

  /// Jumps over the intro, or past the credits: to the next episode when there is one.
  void skip() {
    final kind = skippable;
    if (kind == SkipKind.intro) return seek(skipSegments(item!.chapters).introEnd!);
    if (kind != SkipKind.credits) return;
    final episode = next;
    if (episode == null) return seek(duration);
    // Leaving at the credits counts as having watched the episode.
    final reporter = _reporter, id = item!.id, client = _client;
    onWatched?.call(item!);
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
    final directory = Directory('$subtitleDir${Platform.pathSeparator}${item?.id}');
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
    _client = client;
    retry();
  }
}
