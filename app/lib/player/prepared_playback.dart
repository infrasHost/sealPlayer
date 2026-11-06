library;

import '../app/app_preferences.dart';
import '../emby/models/base_item.dart';
import '../emby/models/media_source_info.dart';
import '../emby/models/media_stream.dart';

class PreparedPlayback {
  const PreparedPlayback({
    required this.item,
    required this.mediaSources,
    this.playSessionId,
  });

  final BaseItem item;
  final List<MediaSourceInfo> mediaSources;

  /// Play session the server opened for this item (live-TV channels open one
  /// when the live stream is created).
  final String? playSessionId;

  MediaSourceInfo source(String id) =>
      mediaSources.firstWhere((source) => source.id == id);

  PlaybackSelection defaultSelection(PlayerPreferences preferences) {
    final source = _preferredSource(preferences.preferredVersions);
    final audio = _preferredTrack(
      source.audioStreams,
      preferences.preferredAudioLanguage,
      fallbackIndex: source.defaultAudioStreamIndex,
    );
    final subtitle = _preferredTrack(
      source.subtitleStreams,
      preferences.preferredSubtitleLanguage,
      fallbackIndex: source.defaultSubtitleStreamIndex,
    );
    final secondary = preferences.secondarySubtitles
        ? _preferredTrack(
            source.subtitleStreams
                .where((track) => track.index != subtitle)
                .toList(),
            preferences.preferredSecondarySubtitleLanguage,
          )
        : null;
    return PlaybackSelection(
      mediaSourceId: source.id,
      audioStreamIndex: audio,
      subtitleStreamIndex: subtitle,
      secondarySubtitleStreamIndex: secondary,
    );
  }

  MediaSourceInfo _preferredSource(String rules) {
    final keywords = rules
        .split(',')
        .map((value) => value.trim().toLowerCase())
        .where((value) => value.isNotEmpty);
    for (final keyword in keywords) {
      for (final source in mediaSources) {
        final haystack =
            '${source.name ?? ''} ${source.path ?? ''}'.toLowerCase();
        if (haystack.contains(keyword)) return source;
      }
    }
    return mediaSources.first;
  }

  static int? _preferredTrack(
    List<MediaStream> streams,
    String language, {
    int? fallbackIndex,
  }) {
    final requested = language.trim().toLowerCase();
    if (requested.isNotEmpty) {
      for (final stream in streams) {
        final candidate = (stream.language ?? '').trim().toLowerCase();
        // An empty language must never match: startsWith('') is always true.
        if (candidate.isEmpty) continue;
        // Match exact tags and region variants in either direction
        // (requested "zh" <-> track "zh-cn", and vice versa).
        if (candidate == requested ||
            candidate.startsWith('$requested-') ||
            requested.startsWith('$candidate-')) {
          return stream.index;
        }
      }
    }
    if (fallbackIndex != null &&
        streams.any((stream) => stream.index == fallbackIndex)) {
      return fallbackIndex;
    }
    for (final stream in streams) {
      if (stream.isDefault) return stream.index;
    }
    return streams.isEmpty ? null : streams.first.index;
  }
}

class PlaybackSelection {
  const PlaybackSelection({
    required this.mediaSourceId,
    this.audioStreamIndex,
    this.subtitleStreamIndex,
    this.secondarySubtitleStreamIndex,
  });

  final String mediaSourceId;
  final int? audioStreamIndex;
  final int? subtitleStreamIndex;
  final int? secondarySubtitleStreamIndex;

  PlaybackSelection copyWith({
    String? mediaSourceId,
    int? audioStreamIndex,
    bool clearAudio = false,
    int? subtitleStreamIndex,
    bool clearSubtitle = false,
    int? secondarySubtitleStreamIndex,
    bool clearSecondarySubtitle = false,
  }) =>
      PlaybackSelection(
        mediaSourceId: mediaSourceId ?? this.mediaSourceId,
        audioStreamIndex:
            clearAudio ? null : (audioStreamIndex ?? this.audioStreamIndex),
        subtitleStreamIndex: clearSubtitle
            ? null
            : (subtitleStreamIndex ?? this.subtitleStreamIndex),
        secondarySubtitleStreamIndex: clearSecondarySubtitle
            ? null
            : (secondarySubtitleStreamIndex ??
                this.secondarySubtitleStreamIndex),
      );
}
