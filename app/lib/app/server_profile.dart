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

  String get tokenKey => 'sealplayer.profile.$id.token';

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
