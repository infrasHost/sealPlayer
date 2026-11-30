/// Bodies for the Sessions/Playing* reporting endpoints.
library;

import 'enums.dart';

/// Shared payload for POST /Sessions/Playing (Start) and
/// POST /Sessions/Playing/Progress. Both endpoints accept the same shape;
/// [eventName] is only meaningful on Progress calls.
///
/// [positionTicks] is in Emby ticks (1 second = 10,000,000). Use
/// `Ticks.fromSeconds` to convert.
class PlaybackProgressInfo {
  const PlaybackProgressInfo({
    required this.itemId,
    required this.mediaSourceId,
    required this.playSessionId,
    required this.playMethod,
    this.positionTicks = 0,
    this.canSeek = true,
    this.isPaused = false,
    this.isMuted = false,
    this.volumeLevel = 100,
    this.audioStreamIndex,
    this.subtitleStreamIndex,
    this.runTimeTicks,
    this.playbackStartTimeTicks,
    this.liveStreamId,
    this.playbackRate = 1.0,
    this.eventName,
  });

  final String itemId;
  final String mediaSourceId;
  final String playSessionId;
  final PlayMethod playMethod;
  final int positionTicks;
  final bool canSeek;
  final bool isPaused;
  final bool isMuted;
  final int volumeLevel;
  final int? audioStreamIndex;
  final int? subtitleStreamIndex;
  final int? runTimeTicks;
  final int? playbackStartTimeTicks;
  final String? liveStreamId;
  final double playbackRate;

  /// Only set on Progress reports; leave null for the initial Start report.
  final ProgressEvent? eventName;

  PlaybackProgressInfo copyWith({
    int? positionTicks,
    bool? isPaused,
    bool? isMuted,
    int? volumeLevel,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    double? playbackRate,
    ProgressEvent? eventName,
  }) =>
      PlaybackProgressInfo(
        itemId: itemId,
        mediaSourceId: mediaSourceId,
        playSessionId: playSessionId,
        playMethod: playMethod,
        positionTicks: positionTicks ?? this.positionTicks,
        canSeek: canSeek,
        isPaused: isPaused ?? this.isPaused,
        isMuted: isMuted ?? this.isMuted,
        volumeLevel: volumeLevel ?? this.volumeLevel,
        audioStreamIndex: audioStreamIndex ?? this.audioStreamIndex,
        subtitleStreamIndex: subtitleStreamIndex ?? this.subtitleStreamIndex,
        runTimeTicks: runTimeTicks,
        playbackStartTimeTicks: playbackStartTimeTicks,
        liveStreamId: liveStreamId,
        playbackRate: playbackRate ?? this.playbackRate,
        eventName: eventName ?? this.eventName,
      );

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'ItemId': itemId,
      'MediaSourceId': mediaSourceId,
      'PlaySessionId': playSessionId,
      'PlayMethod': playMethod.wire,
      'PositionTicks': positionTicks,
      'CanSeek': canSeek,
      'IsPaused': isPaused,
      'IsMuted': isMuted,
      'VolumeLevel': volumeLevel,
      'PlaybackRate': playbackRate,
    };
    if (audioStreamIndex != null) map['AudioStreamIndex'] = audioStreamIndex;
    if (subtitleStreamIndex != null) {
      map['SubtitleStreamIndex'] = subtitleStreamIndex;
    }
    if (runTimeTicks != null) map['RunTimeTicks'] = runTimeTicks;
    if (playbackStartTimeTicks != null) {
      map['PlaybackStartTimeTicks'] = playbackStartTimeTicks;
    }
    if (liveStreamId != null) map['LiveStreamId'] = liveStreamId;
    if (eventName != null) map['EventName'] = eventName!.wire;
    return map;
  }
}

/// Body for POST /Sessions/Playing/Stopped. Narrower than progress.
/// [positionTicks] here is the final position and drives the resume point.
class PlaybackStopInfo {
  const PlaybackStopInfo({
    required this.itemId,
    required this.mediaSourceId,
    required this.playSessionId,
    this.positionTicks = 0,
    this.liveStreamId,
    this.failed = false,
  });

  final String itemId;
  final String mediaSourceId;
  final String playSessionId;
  final int positionTicks;
  final String? liveStreamId;
  final bool failed;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'ItemId': itemId,
      'MediaSourceId': mediaSourceId,
      'PlaySessionId': playSessionId,
      'PositionTicks': positionTicks,
      'Failed': failed,
    };
    if (liveStreamId != null) map['LiveStreamId'] = liveStreamId;
    return map;
  }
}
