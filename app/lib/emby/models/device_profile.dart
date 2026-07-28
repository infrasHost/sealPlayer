/// DeviceProfile and its sub-profiles for PlaybackInfo requests.
///
/// The profile tells the server which containers/codecs we can play directly
/// versus what must be transcoded. The server reads it and sets the
/// `SupportsDirectPlay` / `SupportsDirectStream` / `SupportsTranscoding` flags
/// (plus `TranscodingUrl`) on each returned [MediaSourceInfo] accordingly.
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
    this.name = 'sealPlayer',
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

  /// A broad profile that lets libmpv direct-play most modern containers and
  /// falls back to HLS/h264 transcode when the server decides it must.
  ///
  /// libmpv (via ffmpeg) plays essentially everything, so we advertise a wide
  /// direct-play surface; the server only transcodes when the container/codec
  /// truly is not directly streamable to us.
  factory DeviceProfile.libmpvDefault() => const DeviceProfile(
        directPlayProfiles: [
          DirectPlayProfile(
            type: 'Video',
            container:
                'mp4,m4v,mkv,webm,mov,avi,flv,ts,m2ts,mpegts,wmv,3gp,ogv',
            videoCodec: 'h264,hevc,hev1,vp8,vp9,av1,mpeg2video,mpeg4,vc1,wmv3',
            audioCodec:
                'aac,mp3,mp2,ac3,eac3,opus,flac,vorbis,dts,truehd,pcm,alac,wmav2',
          ),
          DirectPlayProfile(
            type: 'Audio',
            container: 'mp3,aac,ac3,eac3,flac,alac,wav,ogg,opus,m4a,wma',
          ),
        ],
        transcodingProfiles: [
          TranscodingProfile(
            type: 'Video',
            container: 'ts',
            protocol: 'hls',
            videoCodec: 'h264',
            audioCodec: 'aac,mp3',
            context: 'Streaming',
            maxAudioChannels: '2',
            minSegments: 1,
            breakOnNonKeyFrames: true,
          ),
          TranscodingProfile(
            type: 'Audio',
            container: 'mp3',
            protocol: 'http',
            audioCodec: 'mp3',
            context: 'Streaming',
          ),
        ],
        subtitleProfiles: [
          SubtitleProfile(format: 'vtt', method: 'External'),
          SubtitleProfile(format: 'srt', method: 'External'),
          SubtitleProfile(format: 'ass', method: 'External'),
          SubtitleProfile(format: 'ssa', method: 'External'),
          SubtitleProfile(format: 'sub', method: 'External'),
          SubtitleProfile(format: 'pgssub', method: 'Encode'),
          SubtitleProfile(format: 'dvdsub', method: 'Encode'),
        ],
      );
}
