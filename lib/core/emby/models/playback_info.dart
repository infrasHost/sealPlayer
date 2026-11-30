/// POST /Items/{Id}/PlaybackInfo request and response.
library;

import 'device_profile.dart';
import 'media_source_info.dart';

/// Body for POST /Items/{Id}/PlaybackInfo.
///
/// For real playback set [isPlayback] and [autoOpenLiveStream] true and supply
/// a [deviceProfile] so the server can decide DirectPlay / DirectStream /
/// Transcode. Only non-null fields are serialized.
class PlaybackInfoRequest {
  const PlaybackInfoRequest({
    required this.userId,
    this.maxStreamingBitrate = 120000000,
    this.startTimeTicks,
    this.audioStreamIndex,
    this.subtitleStreamIndex,
    this.maxAudioChannels,
    this.mediaSourceId,
    this.liveStreamId,
    this.deviceProfile,
    this.enableDirectPlay = true,
    this.enableDirectStream = true,
    this.enableTranscoding = false,
    this.allowVideoStreamCopy = true,
    this.allowAudioStreamCopy = true,
    this.isPlayback = true,
    this.autoOpenLiveStream = true,
    this.currentPlaySessionId,
  });

  final String userId;
  final int? maxStreamingBitrate;
  final int? startTimeTicks;
  final int? audioStreamIndex;
  final int? subtitleStreamIndex;
  final int? maxAudioChannels;
  final String? mediaSourceId;
  final String? liveStreamId;
  final DeviceProfile? deviceProfile;
  final bool enableDirectPlay;
  final bool enableDirectStream;
  final bool enableTranscoding;
  final bool allowVideoStreamCopy;
  final bool allowAudioStreamCopy;
  final bool isPlayback;
  final bool autoOpenLiveStream;
  final String? currentPlaySessionId;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'UserId': userId,
      'EnableDirectPlay': enableDirectPlay,
      'EnableDirectStream': enableDirectStream,
      'EnableTranscoding': enableTranscoding,
      'AllowVideoStreamCopy': allowVideoStreamCopy,
      'AllowAudioStreamCopy': allowAudioStreamCopy,
      'IsPlayback': isPlayback,
      'AutoOpenLiveStream': autoOpenLiveStream,
    };
    if (maxStreamingBitrate != null) {
      map['MaxStreamingBitrate'] = maxStreamingBitrate;
    }
    if (startTimeTicks != null) map['StartTimeTicks'] = startTimeTicks;
    if (audioStreamIndex != null) map['AudioStreamIndex'] = audioStreamIndex;
    if (subtitleStreamIndex != null) {
      map['SubtitleStreamIndex'] = subtitleStreamIndex;
    }
    if (maxAudioChannels != null) map['MaxAudioChannels'] = maxAudioChannels;
    if (mediaSourceId != null) map['MediaSourceId'] = mediaSourceId;
    if (liveStreamId != null) map['LiveStreamId'] = liveStreamId;
    if (deviceProfile != null) map['DeviceProfile'] = deviceProfile!.toJson();
    if (currentPlaySessionId != null) {
      map['CurrentPlaySessionId'] = currentPlaySessionId;
    }
    return map;
  }
}

/// Response of POST /Items/{Id}/PlaybackInfo.
///
/// Exactly three fields: `MediaSources`, `PlaySessionId`, `ErrorCode`.
/// [playSessionId] must be threaded into every Sessions/Playing* report.
class PlaybackInfoResponse {
  const PlaybackInfoResponse({
    required this.mediaSources,
    this.playSessionId,
    this.errorCode,
  });

  final List<MediaSourceInfo> mediaSources;
  final String? playSessionId;
  final String? errorCode;

  bool get hasError => errorCode != null;

  factory PlaybackInfoResponse.fromJson(Map<String, dynamic> json) =>
      PlaybackInfoResponse(
        mediaSources: (json['MediaSources'] as List<dynamic>? ?? [])
            .map((e) => MediaSourceInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
        playSessionId: json['PlaySessionId'] as String?,
        errorCode: json['ErrorCode'] as String?,
      );
}
