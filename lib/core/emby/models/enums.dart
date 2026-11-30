/// Emby enums, values are verbatim from openapi_v3.json (PascalCase).
///
/// Emby uses PascalCase string enums everywhere in JSON. We keep the wire
/// string explicit so serialization is unambiguous.
library;

/// How the server delivers the media to the client.
///
/// Order of preference when picking a [MediaSourceInfo]:
/// DirectPlay > DirectStream > Transcode.
enum PlayMethod {
  transcode('Transcode'),
  directStream('DirectStream'),
  directPlay('DirectPlay');

  const PlayMethod(this.wire);

  /// The exact string Emby expects on the wire.
  final String wire;

  static PlayMethod fromWire(String value) =>
      PlayMethod.values.firstWhere((e) => e.wire == value);
}

/// Progress event kind, sent as `EventName` on Progress reports.
enum ProgressEvent {
  timeUpdate('TimeUpdate'),
  pause('Pause'),
  unpause('Unpause'),
  volumeChange('VolumeChange'),
  repeatModeChange('RepeatModeChange'),
  audioTrackChange('AudioTrackChange'),
  subtitleTrackChange('SubtitleTrackChange'),
  playlistItemMove('PlaylistItemMove'),
  playlistItemRemove('PlaylistItemRemove'),
  playlistItemAdd('PlaylistItemAdd'),
  qualityChange('QualityChange'),
  stateChange('StateChange'),
  subtitleOffsetChange('SubtitleOffsetChange'),
  playbackRateChange('PlaybackRateChange'),
  shuffleChange('ShuffleChange'),
  sleepTimerChange('SleepTimerChange');

  const ProgressEvent(this.wire);

  final String wire;
}

/// How a subtitle stream is delivered.
enum SubtitleDeliveryMethod {
  encode('Encode'),
  embed('Embed'),
  external('External'),
  hls('Hls'),
  videoSideData('VideoSideData');

  const SubtitleDeliveryMethod(this.wire);

  final String wire;

  static SubtitleDeliveryMethod? fromWire(String? value) {
    if (value == null) return null;
    for (final e in SubtitleDeliveryMethod.values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Media stream kind on [MediaStream.type].
enum MediaStreamType {
  unknown('Unknown'),
  audio('Audio'),
  video('Video'),
  subtitle('Subtitle'),
  embeddedImage('EmbeddedImage'),
  attachment('Attachment'),
  data('Data');

  const MediaStreamType(this.wire);

  final String wire;

  static MediaStreamType fromWire(String? value) {
    for (final e in MediaStreamType.values) {
      if (e.wire == value) return e;
    }
    return MediaStreamType.unknown;
  }
}

/// Transport protocol of a media source.
enum MediaProtocol {
  file('File'),
  http('Http'),
  rtmp('Rtmp'),
  rtsp('Rtsp'),
  udp('Udp'),
  rtp('Rtp'),
  ftp('Ftp'),
  mms('Mms');

  const MediaProtocol(this.wire);

  final String wire;

  static MediaProtocol? fromWire(String? value) {
    if (value == null) return null;
    for (final e in MediaProtocol.values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}
