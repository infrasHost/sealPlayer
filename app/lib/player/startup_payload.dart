/// The plaintext startup payload the shell hands to the player process.
///
/// Serialized to UTF-8 JSON and written as a single length-prefixed frame to
/// the child's inherited stdin pipe (never to disk, never on the command
/// line). Mirrors the C++ `StartupData` reader. See docs/protocol.md §1-2.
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
    this.deviceProfile,
    this.serverRoutes = const [],
    this.selectedRouteId = '',
  });

  final String embyServerUrl;
  final String embyUserId;
  final String accessToken;
  final String deviceId;

  /// Emby DeviceProfile JSON the player sends when it issues its own
  /// PlaybackInfo requests (episode / version switching). Same object the shell
  /// used for the initial PlaybackInfo, so both processes negotiate identically.
  final Map<String, dynamic>? deviceProfile;

  /// `[{id, name, url}]` — every base URL of this server, main route first
  /// (id `''`). The player offers them in its context menu.
  final List<Map<String, dynamic>> serverRoutes;

  /// Id of the route [embyServerUrl] belongs to.
  final String selectedRouteId;

  Map<String, dynamic> toJson() => {
        'embyServerUrl': embyServerUrl,
        'embyUserId': embyUserId,
        'accessToken': accessToken,
        'deviceId': deviceId,
        if (deviceProfile != null) 'deviceProfile': deviceProfile,
        if (serverRoutes.length > 1) ...{
          'serverRoutes': serverRoutes,
          'selectedRouteId': selectedRouteId,
        },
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
    this.item,
    this.episodes = const [],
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

  /// The item being played (Emby BaseItemDto JSON, PascalCase): gives the
  /// player chapters, series context and user data without another request.
  final Map<String, dynamic>? item;

  /// Sibling episodes (Emby BaseItemDto JSON, PascalCase) for the in-player
  /// playlist / next-previous / auto-advance. The shell sends the current
  /// season; the player refreshes the full series list itself when it can.
  final List<Map<String, dynamic>> episodes;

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
        if (item != null) 'Item': item,
        if (episodes.isNotEmpty) 'Episodes': episodes,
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
