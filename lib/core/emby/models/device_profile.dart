/// DeviceProfile and its sub-profiles for PlaybackInfo requests.
///
/// We never transcode. The profile only advertises what libmpv can play
/// directly; when the server will not hand out a direct stream the client
/// forces `Static=true` and pulls the original file for mpv to decode. The
/// server still sets the `SupportsDirectPlay` / `SupportsDirectStream` /
/// `SupportsTranscoding` flags (plus `TranscodingUrl`) on each returned
/// [MediaSourceInfo], but we no longer act on the transcode side.
///
/// We do not compute compatibility ourselves — we advertise what libmpv can
/// handle and let the server decide.
library;

/// A single direct-play capability entry.
class DirectPlayProfile {
  const DirectPlayProfile({
    required this.type,
    this.container,
    this.videoCodec,
    this.audioCodec,
  });

  /// DlnaProfileType: `Audio` / `Video` / `Photo` / `Subtitle`.
  final String type;
  final String? container;
  final String? videoCodec;
  final String? audioCodec;

  Map<String, dynamic> toJson() => {
        'Type': type,
        if (container != null) 'Container': container,
        if (videoCodec != null) 'VideoCodec': videoCodec,
        if (audioCodec != null) 'AudioCodec': audioCodec,
      };
}

/// A single transcoding capability entry.
class TranscodingProfile {
  const TranscodingProfile({
    required this.type,
    required this.container,
    required this.protocol,
    this.videoCodec,
    this.audioCodec,
    this.context = 'Streaming',
    this.maxAudioChannels,
    this.minSegments,
    this.breakOnNonKeyFrames,
  });

  final String type;
  final String container;

  /// `hls` or `http`.
  final String protocol;
  final String? videoCodec;
  final String? audioCodec;
  final String context;
  final String? maxAudioChannels;
  final int? minSegments;
  final bool? breakOnNonKeyFrames;

  Map<String, dynamic> toJson() => {
        'Type': type,
        'Container': container,
        'Protocol': protocol,
        if (videoCodec != null) 'VideoCodec': videoCodec,
        if (audioCodec != null) 'AudioCodec': audioCodec,
        'Context': context,
        if (maxAudioChannels != null) 'MaxAudioChannels': maxAudioChannels,
        if (minSegments != null) 'MinSegments': minSegments,
        if (breakOnNonKeyFrames != null)
          'BreakOnNonKeyFrames': breakOnNonKeyFrames,
      };
}

/// A single subtitle capability entry.
class SubtitleProfile {
  const SubtitleProfile({required this.format, required this.method});

  final String format;

  /// SubtitleDeliveryMethod: `External` / `Embed` / `Encode` / `Hls`.
  final String method;

  Map<String, dynamic> toJson() => {'Format': format, 'Method': method};
}

class DeviceProfile {
  const DeviceProfile({
    this.name = 'Seal Player',
    this.maxStreamingBitrate = 120000000,
    this.maxStaticMusicBitrate = 14000000,
    required this.directPlayProfiles,
    required this.transcodingProfiles,
    required this.subtitleProfiles,
  });

  final String name;
  final int maxStreamingBitrate;
  final int maxStaticMusicBitrate;
  final List<DirectPlayProfile> directPlayProfiles;
  final List<TranscodingProfile> transcodingProfiles;
  final List<SubtitleProfile> subtitleProfiles;

  Map<String, dynamic> toJson() => {
        'Name': name,
        'MaxStreamingBitrate': maxStreamingBitrate,
        'MaxStaticMusicBitrate': maxStaticMusicBitrate,
        'DirectPlayProfiles':
            directPlayProfiles.map((p) => p.toJson()).toList(),
        'TranscodingProfiles':
            transcodingProfiles.map((p) => p.toJson()).toList(),
        'SubtitleProfiles': subtitleProfiles.map((p) => p.toJson()).toList(),
        'CodecProfiles': const [],
        'ContainerProfiles': const [],
      };

  /// Never transcode; when the server will not grant a direct stream the
  /// client forces `Static=true` and pulls the original file for mpv to play.
  ///
  /// Emby semantics: a DirectPlayProfile that omits `Container` / `VideoCodec`
  /// / `AudioCodec` has no restriction on them (a full wildcard). Omitting the
  /// keys is safer than sending empty strings: some server versions treat an
  /// explicitly empty value as "matches nothing" rather than "anything".
  /// libmpv (via ffmpeg) decodes essentially every modern container and codec,
  /// so we advertise no whitelist at all. This maximally widens the direct-play
  /// surface so the server has no reason to pick a transcode path.
  factory DeviceProfile.libmpvDefault() => const DeviceProfile(
        directPlayProfiles: [
          DirectPlayProfile(type: 'Video'),
          DirectPlayProfile(type: 'Audio'),
        ],
        // Keep the (empty) 'TranscodingProfiles' key and the TranscodingProfile
        // class: some Emby versions return 400 when the field is missing.
        // We never transcode, so no transcode capability is advertised.
        transcodingProfiles: [],
        subtitleProfiles: [
          SubtitleProfile(format: 'vtt', method: 'External'),
          SubtitleProfile(format: 'srt', method: 'External'),
          SubtitleProfile(format: 'ass', method: 'External'),
          SubtitleProfile(format: 'ssa', method: 'External'),
          SubtitleProfile(format: 'sub', method: 'External'),
          // mpv renders bitmap subtitles itself; never ask the server to burn
          // them in (Encode).
          SubtitleProfile(format: 'pgssub', method: 'External'),
          SubtitleProfile(format: 'dvdsub', method: 'External'),
        ],
      );
}
