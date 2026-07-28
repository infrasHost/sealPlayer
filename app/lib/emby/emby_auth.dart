/// Builds the Emby structured authorization header.
///
/// Emby authenticates via a structured `X-Emby-Authorization` header (the
/// `embyauth` security scheme), NOT a plain `Bearer <jwt>`. The exact format
/// (verbatim from the C# reference `EmbyAuthInfo.cs`) is:
///
///   Emby UserId="{userId}", Client="{client}", Device="{device}",
///        DeviceId="{deviceId}", Version="{version}", Token="{token}"
///
/// On the very first AuthenticateByName call, `UserId` and `Token` are empty;
/// after auth we rebuild the header with the real values.
library;

/// Identity + session values that go into the auth header.
///
/// [userId] and [token] are empty strings before authentication.
class EmbyCredentials {
  const EmbyCredentials({
    required this.deviceId,
    this.client = 'sealPlayer',
    this.device = 'Windows',
    this.version = '1.0.0',
    this.userId = '',
    this.token = '',
  });

  /// Stable, persistent unique id for this installation/device.
  final String deviceId;
  final String client;
  final String device;
  final String version;
  final String userId;
  final String token;

  EmbyCredentials copyWith({String? userId, String? token}) => EmbyCredentials(
        deviceId: deviceId,
        client: client,
        device: device,
        version: version,
        userId: userId ?? this.userId,
        token: token ?? this.token,
      );

  /// The `X-Emby-Authorization` header value.
  String get authorizationHeader =>
      'Emby UserId="$userId", Client="$client", Device="$device", '
      'DeviceId="$deviceId", Version="$version", Token="$token"';

  /// Whether we hold an access token (i.e. authenticated).
  bool get isAuthenticated => token.isNotEmpty;
}
