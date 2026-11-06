/// Thin client for the Trakt REST API (api.trakt.tv) and its OAuth
/// endpoints (auth.trakt.tv).
///
/// Only the pieces sealPlayer needs are implemented: the OAuth device code
/// flow (login without a browser round trip), the account lookup, the
/// "add to history" push and the token revocation used when signing out.
///
/// Every request carries the `trakt-api-key` (the OAuth application's client
/// id) and `trakt-api-version: 2` headers; authenticated calls add the
/// `Authorization: Bearer <access token>` header.
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

const String kTraktApiBaseUrl = 'https://api.trakt.tv';
const String kTraktAuthBaseUrl = 'https://auth.trakt.tv';
const String kTraktApiVersion = '2';
const String kTraktUserAgent = 'sealPlayer/1.0';

/// Raised when Trakt answers with an error we cannot recover from.
class TraktException implements Exception {
  TraktException(this.message, {this.statusCode, this.error});

  final String message;
  final int? statusCode;

  /// Trakt's machine readable error code (`invalid_grant`, `invalid_api_key`…).
  final String? error;

  @override
  String toString() => 'TraktException($statusCode): $message';
}

/// The device code the user has to confirm in a browser.
class TraktDeviceCode {
  const TraktDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.expiresInSeconds,
    required this.intervalSeconds,
  });

  final String deviceCode;

  /// Short code the user types into the Trakt page.
  final String userCode;
  final String verificationUrl;
  final int expiresInSeconds;

  /// Seconds to wait between polls of the token endpoint.
  final int intervalSeconds;

  factory TraktDeviceCode.fromJson(Map<String, dynamic> json) =>
      TraktDeviceCode(
        deviceCode: json['device_code'] as String? ?? '',
        userCode: json['user_code'] as String? ?? '',
        verificationUrl: json['verification_url'] as String? ?? '',
        expiresInSeconds: (json['expires_in'] as num?)?.toInt() ?? 600,
        intervalSeconds: (json['interval'] as num?)?.toInt() ?? 5,
      );
}

/// OAuth tokens returned by the device flow.
class TraktTokens {
  const TraktTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool get expired => DateTime.now().isAfter(expiresAt);

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt.toIso8601String(),
      };

  factory TraktTokens.fromJson(Map<String, dynamic> json) => TraktTokens(
        accessToken: json['accessToken'] as String? ?? '',
        refreshToken: json['refreshToken'] as String? ?? '',
        expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
}

/// Outcome of one poll of the device token endpoint.
enum TraktPollResult { pending, slowDown, denied, expired, granted }

/// The outcome of a token poll; [tokens] is set when the user approved.
class TraktTokenPoll {
  const TraktTokenPoll(this.result, [this.tokens]);

  final TraktPollResult result;
  final TraktTokens? tokens;
}

/// The signed-in account.
class TraktUser {
  const TraktUser({required this.username, this.name = ''});

  final String username;
  final String name;

  factory TraktUser.fromJson(Map<String, dynamic> json) => TraktUser(
        username: json['username'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );
}

/// One entry of the `POST /sync/history` body.
class TraktHistoryEntry {
  const TraktHistoryEntry({
    required this.kind,
    required this.ids,
    this.watchedAt,
  });

  /// The `sync/history` array the entry belongs to: `movies`, `shows` or
  /// `episodes`.
  final String kind;

  /// Trakt id keys (`trakt`, `imdb`, `tmdb`, `tvdb`).
  final Map<String, String> ids;
  final DateTime? watchedAt;

  Map<String, dynamic> toJson() => {
        'ids': ids,
        if (watchedAt != null) 'watched_at': _isoUtc(watchedAt!),
      };

  static String _isoUtc(DateTime value) {
    final utc = value.toUtc();
    return '${utc.toIso8601String().split('.').first}.000Z';
  }
}

/// Result of a `sync/history` push.
///
/// Trakt answers with 2xx even when it could not resolve an id; the
/// unresolvable entries are listed in `notFound`.
class TraktHistoryResult {
  const TraktHistoryResult({this.added = 0, this.notFound = 0});

  /// How many items Trakt accepted.
  final int added;

  /// How many items Trakt could not match.
  final int notFound;

  bool get ok => notFound == 0;
}

/// Client for the Trakt API. Construct with the app's proxy / certificate
/// policy; a [Dio] can be injected in tests.
class TraktClient {
  TraktClient({
    Dio? dio,
    String baseUrl = kTraktApiBaseUrl,
    String authBaseUrl = kTraktAuthBaseUrl,
    bool ignoreCertificateErrors = false,
    String httpProxy = '',
  })  : _baseUrl = baseUrl,
        _authBaseUrl = authBaseUrl {
    _dio = dio ??
        Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          contentType: 'application/json',
          responseType: ResponseType.json,
        ));
    final adapter = _dio.httpClientAdapter;
    if (adapter is IOHttpClientAdapter &&
        (ignoreCertificateErrors || httpProxy.trim().isNotEmpty)) {
      adapter.createHttpClient = () {
        final client = HttpClient();
        if (ignoreCertificateErrors) {
          client.badCertificateCallback = (_, __, ___) => true;
        }
        final proxy = httpProxy.trim();
        if (proxy.isNotEmpty) {
          final uri = Uri.tryParse(proxy);
          if (uri != null && uri.host.isNotEmpty) {
            final port = uri.hasPort ? uri.port : 8080;
            client.findProxy = (_) => 'PROXY ${uri.host}:$port';
          }
        }
        return client;
      };
    }
    _dio.options.headers['User-Agent'] = kTraktUserAgent;
  }

  final String _baseUrl;
  final String _authBaseUrl;
  late final Dio _dio;

  /// Step 1 of the device flow: ask Trakt for a code the user confirms.
  ///
  /// The device flow only needs the client id; the client secret is
  /// deprecated for desktop apps.
  Future<TraktDeviceCode> requestDeviceCode({required String clientId}) async {
    final response = await _send(
      () => _dio.post(
        '$_authBaseUrl/oauth/device/code',
        data: {'client_id': clientId},
        options: Options(headers: _apiHeaders(clientId)),
      ),
    );
    return TraktDeviceCode.fromJson(_asMap(response.data));
  }

  /// Step 2 of the device flow: poll until the user approved (or gave up).
  ///
  /// Trakt signals the state with the HTTP status (400 pending, 418 denied,
  /// 410 expired, 429 too fast), so those are mapped to [TraktPollResult]
  /// instead of raising.
  Future<TraktTokenPoll> pollForToken({
    required String clientId,
    required String deviceCode,
  }) async {
    try {
      final response = await _send(
        () => _dio.post(
          '$_authBaseUrl/oauth/device/token',
          data: {'code': deviceCode, 'client_id': clientId},
          options: Options(headers: _apiHeaders(clientId)),
        ),
      );
      return TraktTokenPoll(TraktPollResult.granted, _tokensFrom(response.data));
    } on TraktException catch (error) {
      switch (error.statusCode) {
        case 400:
          return const TraktTokenPoll(TraktPollResult.pending);
        case 429:
          return const TraktTokenPoll(TraktPollResult.slowDown);
        case 410:
          return const TraktTokenPoll(TraktPollResult.expired);
        case 404:
        case 409:
        case 418:
          return const TraktTokenPoll(TraktPollResult.denied);
        default:
          rethrow;
      }
    }
  }

  /// The account the token belongs to.
  Future<TraktUser> getUser({
    required String clientId,
    required TraktTokens tokens,
  }) async {
    final response = await _send(
      () => _dio.get(
        '$_baseUrl/users/me',
        options: Options(headers: _authHeaders(clientId, tokens)),
      ),
    );
    return TraktUser.fromJson(_asMap(response.data));
  }

  /// Push a watched entry into the account's history.
  Future<TraktHistoryResult> addHistory({
    required String clientId,
    required TraktTokens tokens,
    required TraktHistoryEntry entry,
  }) async {
    final response = await _send(
      () => _dio.post(
        '$_baseUrl/sync/history',
        data: {entry.kind: [entry.toJson()]},
        options: Options(headers: _authHeaders(clientId, tokens)),
      ),
    );
    return _historyResult(response.data);
  }

  /// Invalidate the token (used when signing out).
  Future<void> revoke({
    required String clientId,
    required TraktTokens tokens,
  }) async {
    await _send(
      () => _dio.post(
        '$_authBaseUrl/oauth/revoke',
        data: {'token': tokens.accessToken, 'client_id': clientId},
        options: Options(headers: _apiHeaders(clientId)),
      ),
    );
  }

  /// Exchange a refresh token for a fresh access token
  /// (`grant_type=refresh_token`). Called when the stored access token has
  /// expired so the watched-state sync does not silently stop working.
  Future<TraktTokens> refreshTokens({
    required String clientId,
    required String refreshToken,
  }) async {
    final response = await _send(
      () => _dio.post(
        '$_authBaseUrl/oauth/token',
        data: {
          'grant_type': 'refresh_token',
          'client_id': clientId,
          'refresh_token': refreshToken,
        },
        options: Options(headers: _apiHeaders(clientId)),
      ),
    );
    final fresh = _tokensFrom(response.data);
    // Trakt rotates the refresh token, but guard against a response that
    // omits it so the next refresh is still possible.
    if (fresh.refreshToken.isEmpty) {
      return TraktTokens(
        accessToken: fresh.accessToken,
        refreshToken: refreshToken,
        expiresAt: fresh.expiresAt,
      );
    }
    return fresh;
  }

  /// Extract the tokens from a device-token response.
  static TraktTokens _tokensFrom(Object? data) {
    final json = _asMap(data);
    final accessToken = json['access_token'] as String? ?? '';
    final refreshToken = json['refresh_token'] as String? ?? '';
    if (accessToken.isEmpty) {
      throw TraktException('trakt returned no access token');
    }
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 0;
    return TraktTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }

  /// Read the `added` / `not_found` counters of a history response.
  static TraktHistoryResult _historyResult(Object? data) {
    if (data is! Map) return const TraktHistoryResult();
    final added = data['added'];
    final notFound = data['not_found'];
    int count(Object? value) {
      if (value is num) return value.toInt();
      if (value is Map) {
        var total = 0;
        for (final entry in value.values) {
          if (entry is List) {
            total += entry.length;
          } else if (entry is num) {
            total += entry.toInt();
          }
        }
        return total;
      }
      if (value is List) return value.length;
      return 0;
    }

    return TraktHistoryResult(
      added: count(added),
      notFound: count(notFound),
    );
  }

  static Map<String, String> _apiHeaders(String clientId) => {
        'trakt-api-key': clientId,
        'trakt-api-version': kTraktApiVersion,
      };

  static Map<String, String> _authHeaders(String clientId, TraktTokens tokens) =>
      {
        ..._apiHeaders(clientId),
        'Authorization': 'Bearer ${tokens.accessToken}',
      };

  Future<Response<dynamic>> _send(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      return await request();
    } on DioException catch (error) {
      final response = error.response;
      final data = response?.data;
      String? code;
      String? description;
      if (data is Map) {
        code = data['error'] as String?;
        description = data['error_description'] as String?;
      }
      throw TraktException(
        description ?? code ?? (error.message ?? 'trakt request failed'),
        statusCode: response?.statusCode,
        error: code,
      );
    }
  }

  static Map<String, dynamic> _asMap(Object? data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    throw TraktException('unexpected trakt response: $data');
  }
}
