/// Response of POST /Users/AuthenticateByName.
///
/// Schema `Authentication.AuthenticationResult` — top-level fields are exactly
/// `User`, `SessionInfo`, `AccessToken`, `ServerId`.
library;

/// Minimal view of the authenticated user.
class UserDto {
  const UserDto({
    required this.id,
    required this.name,
    this.serverId,
    this.primaryImageTag,
  });

  final String id;
  final String name;
  final String? serverId;
  final String? primaryImageTag;

  factory UserDto.fromJson(Map<String, dynamic> json) => UserDto(
    id: json['Id'] as String,
    name: (json['Name'] as String?) ?? '',
    serverId: json['ServerId'] as String?,
    primaryImageTag: json['PrimaryImageTag'] as String?,
  );
}

/// Minimal view of the session created by authentication.
///
/// These values feed back into the [X-Emby-Authorization] header on
/// subsequent requests (Client / DeviceName / DeviceId).
class SessionInfo {
  const SessionInfo({this.id, this.deviceId, this.deviceName, this.client});

  final String? id;
  final String? deviceId;
  final String? deviceName;
  final String? client;

  factory SessionInfo.fromJson(Map<String, dynamic> json) => SessionInfo(
    id: json['Id'] as String?,
    deviceId: json['DeviceId'] as String?,
    deviceName: json['DeviceName'] as String?,
    client: json['Client'] as String?,
  );
}

class AuthenticationResult {
  const AuthenticationResult({
    required this.user,
    required this.accessToken,
    this.sessionInfo,
    this.serverId,
  });

  final UserDto user;
  final String accessToken;
  final SessionInfo? sessionInfo;
  final String? serverId;

  factory AuthenticationResult.fromJson(Map<String, dynamic> json) =>
      AuthenticationResult(
        user: UserDto.fromJson(json['User'] as Map<String, dynamic>),
        accessToken: json['AccessToken'] as String,
        sessionInfo: json['SessionInfo'] == null
            ? null
            : SessionInfo.fromJson(json['SessionInfo'] as Map<String, dynamic>),
        serverId: json['ServerId'] as String?,
      );
}
