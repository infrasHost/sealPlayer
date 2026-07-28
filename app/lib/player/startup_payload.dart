/// The plaintext startup payload the shell hands to the player process.
///
/// Serialized to JSON, encrypted (see [PayloadCipher]), and written to the
/// `--playbackData` file. Mirrors the C++ `StartupData` reader. See
/// docs/protocol.md §2.3.
///
/// - [playerConfig] uses camelCase (our own contract).
/// - [playbackData] keeps Emby's PascalCase verbatim (passed through from the
///   PlaybackInfo response) to avoid a round-trip conversion.
library;

import 'dart:convert';

import '../emby/models/media_source_info.dart';

/// playerConfig object: server + identity the player needs to pull streams.
class PlayerConfig {
  const PlayerConfig({
    required this.embyServerUrl,
    required this.embyUserId,
    required this.accessToken,
    required this.deviceId,
  });

  final String embyServerUrl;
  final String embyUserId;
  final String accessToken;
  final String deviceId;

  Map<String, dynamic> toJson() => {
        'embyServerUrl': embyServerUrl,
        'embyUserId': embyUserId,
        'accessToken': accessToken,
        'deviceId': deviceId,
      };
}

/// playbackData object: what to play. Emby PascalCase keys are preserved.
class PlaybackData {
  const PlaybackData({
    required this.itemId,
    required this.mediaSourceId,
    required this.mediaSources,
    this.playSessionId,
    this.startPositionTicks = 0,
    this.primaryImageItemId,
    this.parentBackdropItemId,
    this.title,
  });

  final String itemId;
  final String mediaSourceId;
  final List<MediaSourceInfo> mediaSources;
  final String? playSessionId;
  final int startPositionTicks;
  final String? primaryImageItemId;
  final String? parentBackdropItemId;

  /// Display title shown in the player's top bar (e.g. "Series · S01E02 Name").
  final String? title;

  Map<String, dynamic> toJson() => {
        'ItemId': itemId,
        'MediaSourceId': mediaSourceId,
        'MediaSources': mediaSources.map((e) => e.toJson()).toList(),
        if (playSessionId != null) 'PlaySessionId': playSessionId,
        'StartPositionTicks': startPositionTicks,
        if (primaryImageItemId != null)
          'PrimaryImageItemId': primaryImageItemId,
        if (parentBackdropItemId != null)
          'ParentBackdropItemId': parentBackdropItemId,
        if (title != null) 'Title': title,
      };
}

/// The complete startup payload.
class StartupPayload {
  const StartupPayload({
    required this.playerConfig,
    required this.playbackData,
    this.playbackOptions = const {},
  });

  final PlayerConfig playerConfig;
  final PlaybackData playbackData;
  final Map<String, dynamic> playbackOptions;

  Map<String, dynamic> toJson() => {
        'playerConfig': playerConfig.toJson(),
        'playbackData': playbackData.toJson(),
        'playbackOptions': playbackOptions,
      };

  String toJsonString() => jsonEncode(toJson());
}
