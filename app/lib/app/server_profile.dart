library;

import 'dart:math';

import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../player/playback_service.dart';

enum ServerSessionStatus {
  disconnected,
  connecting,
  online,
  offline,
  reauthRequired
}

/// An alternative base URL for the same Emby server (LAN address, relay,
/// reverse proxy…). The profile's own [ServerProfile.serverUrl] is the "main"
/// route with id `''`.
class ServerRoute {
  const ServerRoute({required this.id, required this.name, required this.url});

  /// Stable identifier for the main route.
  static const mainId = '';

  final String id;
  final String name;
  final String url;

  ServerRoute copyWith({String? name, String? url}) =>
      ServerRoute(id: id, name: name ?? this.name, url: url ?? this.url);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'url': url};

  factory ServerRoute.fromJson(Map<String, dynamic> json) => ServerRoute(
        id: json['id'] as String? ?? generateProfileId(),
        name: json['name'] as String? ?? '',
        url: json['url'] as String? ?? '',
      );

  static String generateId() => generateProfileId();
}

class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.displayName,
    required this.serverUrl,
    required this.username,
    this.userId = '',
    this.note = '',
    this.iconPath,
    this.enabledLibraryIds = const [],
    this.lastUsedAt,
    this.routes = const [],
    this.isPrivate = false,
    this.sortOrder,
  });

  final String id;
  final String displayName;
  final String serverUrl;
  final String username;
  final String userId;
  final String note;
  final String? iconPath;
  final List<String> enabledLibraryIds;
  final DateTime? lastUsedAt;

  /// Extra routes besides [serverUrl]; tried in order on startup.
  final List<ServerRoute> routes;

  /// Hidden from the sidebar, aggregate views and search while the app's
  /// "show private servers" switch is off.
  final bool isPrivate;

  /// Position chosen in the sidebar's reorder dialog. Null keeps the legacy
  /// "most recently used first" order for profiles saved before that feature.
  final int? sortOrder;

  String get tokenKey => 'sealplayer.profile.$id.token';

  /// Main route first, then [routes] — the order routes are probed in.
  List<ServerRoute> get allRoutes => [
        ServerRoute(id: ServerRoute.mainId, name: '', url: serverUrl),
        ...routes,
      ];

  ServerRoute? routeById(String id) {
    for (final route in allRoutes) {
      if (route.id == id) return route;
    }
    return null;
  }

  ServerProfile copyWith({
    String? displayName,
    String? serverUrl,
    String? username,
    String? userId,
    String? note,
    String? iconPath,
    bool clearIcon = false,
    List<String>? enabledLibraryIds,
    DateTime? lastUsedAt,
    List<ServerRoute>? routes,
    bool? isPrivate,
    int? sortOrder,
  }) =>
      ServerProfile(
        id: id,
        displayName: displayName ?? this.displayName,
        serverUrl: serverUrl ?? this.serverUrl,
        username: username ?? this.username,
        userId: userId ?? this.userId,
        note: note ?? this.note,
        iconPath: clearIcon ? null : (iconPath ?? this.iconPath),
        enabledLibraryIds: enabledLibraryIds ?? this.enabledLibraryIds,
        lastUsedAt: lastUsedAt ?? this.lastUsedAt,
        routes: routes ?? this.routes,
        isPrivate: isPrivate ?? this.isPrivate,
        sortOrder: sortOrder ?? this.sortOrder,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        'serverUrl': serverUrl,
        'username': username,
        'userId': userId,
        'note': note,
        'iconPath': iconPath,
        'enabledLibraryIds': enabledLibraryIds,
        'lastUsedAt': lastUsedAt?.toIso8601String(),
        'routes': [for (final route in routes) route.toJson()],
        'isPrivate': isPrivate,
        if (sortOrder != null) 'sortOrder': sortOrder,
      };

  factory ServerProfile.fromJson(Map<String, dynamic> json) => ServerProfile(
        id: json['id'] as String? ?? generateProfileId(),
        displayName: json['displayName'] as String? ?? 'Emby',
        serverUrl: json['serverUrl'] as String? ?? '',
        username: json['username'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        note: json['note'] as String? ?? '',
        iconPath: json['iconPath'] as String?,
        enabledLibraryIds: (json['enabledLibraryIds'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        lastUsedAt: json['lastUsedAt'] is String
            ? DateTime.tryParse(json['lastUsedAt'] as String)
            : null,
        routes: [
          for (final route in json['routes'] as List<dynamic>? ?? const [])
            if (route is Map<String, dynamic>) ServerRoute.fromJson(route),
        ],
        isPrivate: json['isPrivate'] as bool? ?? false,
        sortOrder: json['sortOrder'] as int?,
      );
}

class ServerSession {
  ServerSession({
    required this.profile,
    this.status = ServerSessionStatus.disconnected,
    this.client,
    this.playback,
    this.lastError,
  });

  ServerProfile profile;
  ServerSessionStatus status;
  EmbyClient? client;
  PlaybackService? playback;
  String? lastError;

  /// Route the session is currently connected through (main by default).
  String activeRouteId = ServerRoute.mainId;

  ServerRoute get activeRoute =>
      profile.routeById(activeRouteId) ?? profile.allRoutes.first;

  bool get isOnline => status == ServerSessionStatus.online && client != null;
  bool get canBrowse => client != null;
}

class ScopedMediaItem {
  const ScopedMediaItem({required this.serverId, required this.item});

  final String serverId;
  final BaseItem item;

  String get key => '$serverId:${item.id}';
}

String generateProfileId() {
  final random = Random.secure();
  final bytes = List<int>.generate(8, (_) => random.nextInt(256));
  final suffix = bytes.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
  return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-$suffix';
}
