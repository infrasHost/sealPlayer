import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/trakt/trakt_client.dart';
import 'package:sealplayer/trakt/trakt_service.dart';

/// Adapter that answers with a scripted status code and body.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final FutureOr<Object?> Function(RequestOptions request) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final result = await Future<Object?>.sync(() => handler(options));
    final (status, payload) = result is _Response
        ? (result.status, result.body)
        : (200, result);
    return ResponseBody.fromString(
      jsonEncode(payload),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Response {
  const _Response(this.status, this.body);
  final int status;
  final Object? body;
}

class _MemoryStorage implements TraktTokenStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<void> delete() async => value = null;
}

/// Trakt client with the network calls replaced.
class _FakeClient extends TraktClient {
  _FakeClient() : super(dio: Dio());

  TraktDeviceCode? deviceCode;
  TraktTokenPoll? poll;
  TraktHistoryResult historyResult = const TraktHistoryResult(added: 1);
  final List<TraktHistoryEntry> pushed = [];
  bool revoked = false;
  String? userName;

  // Refresh behaviour, driven by the tests.
  int refreshCalls = 0;
  String? lastRefreshToken;
  bool refreshFails = false;
  TraktTokens? refreshedTokens;

  // Scripted addHistory outcomes: a TraktHistoryResult to return or a
  // TraktException to throw, consumed in order.
  final List<Object?> historyResponses = [];

  @override
  Future<TraktDeviceCode> requestDeviceCode({required String clientId}) async =>
      deviceCode ??
      const TraktDeviceCode(
        deviceCode: 'device-code',
        userCode: 'ABCD1234',
        verificationUrl: 'https://trakt.tv/activate',
        expiresInSeconds: 600,
        intervalSeconds: 5,
      );

  @override
  Future<TraktTokenPoll> pollForToken({
    required String clientId,
    required String deviceCode,
  }) async =>
      poll ?? const TraktTokenPoll(TraktPollResult.pending);

  @override
  Future<TraktUser> getUser({
    required String clientId,
    required TraktTokens tokens,
  }) async =>
      TraktUser(username: userName ?? 'seal', name: 'Seal');

  @override
  Future<TraktTokens> refreshTokens({
    required String clientId,
    required String refreshToken,
  }) async {
    refreshCalls++;
    lastRefreshToken = refreshToken;
    if (refreshFails) {
      throw TraktException('invalid_grant', statusCode: 400);
    }
    return refreshedTokens ??
        TraktTokens(
          accessToken: 'refreshed-access',
          refreshToken: 'refreshed-refresh',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        );
  }

  @override
  Future<TraktHistoryResult> addHistory({
    required String clientId,
    required TraktTokens tokens,
    required TraktHistoryEntry entry,
  }) async {
    pushed.add(entry);
    if (historyResponses.isNotEmpty) {
      final response = historyResponses.removeAt(0);
      if (response is TraktException) throw response;
      if (response is TraktHistoryResult) return response;
    }
    return historyResult;
  }

  @override
  Future<void> revoke({
    required String clientId,
    required TraktTokens tokens,
  }) async {
    revoked = true;
  }
}

TraktPreferences _preferences({
  bool enabled = true,
  String clientId = 'client-id',
  int threshold = 90,
}) =>
    TraktPreferences(
      enabled: enabled,
      clientId: clientId,
      watchedThreshold: threshold,
    );

TraktTokens _expiredTokens() => TraktTokens(
      accessToken: 'stale-access',
      refreshToken: 'refresh',
      expiresAt: DateTime.now().subtract(const Duration(days: 1)),
    );

TraktTokens _validTokens() => TraktTokens(
      accessToken: 'access',
      refreshToken: 'refresh',
      expiresAt: DateTime.now().add(const Duration(days: 1)),
    );

BaseItem _watchedItem() => BaseItem(
      id: 'item-1',
      name: 'Movie',
      type: 'Movie',
      providerIds: const {'Imdb': 'tt0111161'},
    );

void main() {
  group('trakt preferences', () {
    test('round trip through the persisted json', () {
      const preferences = AppPreferences(
        trakt: TraktPreferences(
          enabled: true,
          clientId: 'abc',
          watchedThreshold: 75,
        ),
      );
      final restored = AppPreferences.fromJson(preferences.toJson());
      expect(restored.trakt.enabled, isTrue);
      expect(restored.trakt.clientId, 'abc');
      expect(restored.trakt.watchedThreshold, 75);
    });

    test('defaults keep the sync off', () {
      const preferences = AppPreferences();
      expect(preferences.trakt.enabled, isFalse);
      expect(preferences.trakt.clientId, '');
      expect(preferences.trakt.watchedThreshold, 90);
    });
  });

  group('watched threshold', () {
    test('the threshold decides what counts as watched', () {
      expect(AppState.countsAsWatched(0.95, 90), isTrue);
      expect(AppState.countsAsWatched(0.9, 90), isTrue);
      expect(AppState.countsAsWatched(0.89, 90), isFalse);
      expect(AppState.countsAsWatched(0.5, 50), isTrue);
    });
  });

  group('history mapping', () {
    BaseItem item({
      String type = 'Movie',
      Map<String, String> providerIds = const {},
    }) =>
        BaseItem(
          id: 'item-1',
          name: 'Item',
          type: type,
          providerIds: providerIds,
        );

    test('maps a movie onto the movies array', () {
      final entry = TraktService.buildHistoryEntry(item(
        providerIds: const {'Imdb': 'tt0111161', 'Tmdb': '278'},
      ));
      expect(entry, isNotNull);
      expect(entry!.kind, 'movies');
      expect(entry.ids, {'imdb': 'tt0111161', 'tmdb': '278'});
    });

    test('maps a series onto the shows array', () {
      final entry = TraktService.buildHistoryEntry(item(
        type: 'Series',
        providerIds: const {'Tvdb': '81189'},
      ));
      expect(entry!.kind, 'shows');
      expect(entry.ids, {'tvdb': '81189'});
    });

    test('maps an episode onto the episodes array', () {
      final entry = TraktService.buildHistoryEntry(item(
        type: 'Episode',
        providerIds: const {'Imdb': 'tt0959621'},
      ));
      expect(entry!.kind, 'episodes');
      expect(entry.ids, {'imdb': 'tt0959621'});
    });

    test('returns null without a usable id', () {
      expect(TraktService.buildHistoryEntry(item()), isNull);
      expect(
        TraktService.buildHistoryEntry(item(providerIds: const {'Zap': '1'})),
        isNull,
      );
    });

    test('returns null for item types Trakt does not know', () {
      expect(
        TraktService.buildHistoryEntry(item(
          type: 'BoxSet',
          providerIds: const {'Imdb': 'tt1'},
        )),
        isNull,
      );
    });

    test('accepts the provider id spellings Emby servers use', () {
      expect(
        TraktService.traktIds(const {'TheMovieDb': '278', 'IMDB': 'tt1'}),
        {'imdb': 'tt1', 'tmdb': '278'},
      );
    });
  });

  group('trakt client', () {
    test('asks for a device code', () async {
      final adapter = _StubAdapter((_) => {
            'device_code': 'device-code',
            'user_code': 'ABCD1234',
            'verification_url': 'https://trakt.tv/activate',
            'expires_in': 600,
            'interval': 5,
          });
      final client = TraktClient(dio: Dio()..httpClientAdapter = adapter);
      final code = await client.requestDeviceCode(clientId: 'client-id');
      expect(code.userCode, 'ABCD1234');
      expect(code.intervalSeconds, 5);
      expect(
        adapter.requests.single.path,
        'https://auth.trakt.tv/oauth/device/code',
      );
      expect(adapter.requests.single.data, {'client_id': 'client-id'});
    });

    test('maps the poll status codes onto the poll results', () async {
      Future<TraktPollResult> poll(int status) async {
        final adapter = _StubAdapter(
          (_) => status == 200
              ? {
                  'access_token': 'access',
                  'refresh_token': 'refresh',
                  'expires_in': 86400,
                }
              : _Response(status, {'error': 'x'}),
        );
        final client = TraktClient(dio: Dio()..httpClientAdapter = adapter);
        final result = await client.pollForToken(
          clientId: 'client-id',
          deviceCode: 'device-code',
        );
        return result.result;
      }

      expect(await poll(200), TraktPollResult.granted);
      expect(await poll(400), TraktPollResult.pending);
      expect(await poll(429), TraktPollResult.slowDown);
      expect(await poll(410), TraktPollResult.expired);
      expect(await poll(418), TraktPollResult.denied);
    });

    test('sends the tokens and the history body', () async {
      final adapter = _StubAdapter((_) => {
            'added': {'movies': 1, 'episodes': 0, 'shows': 0, 'seasons': 0},
            'not_found': {'movies': [], 'episodes': []},
          });
      final client = TraktClient(dio: Dio()..httpClientAdapter = adapter);
      final tokens = TraktTokens(
        accessToken: 'access',
        refreshToken: 'refresh',
        expiresAt: DateTime.now().add(const Duration(days: 1)),
      );
      final result = await client.addHistory(
        clientId: 'client-id',
        tokens: tokens,
        entry: TraktHistoryEntry(
          kind: 'movies',
          ids: const {'imdb': 'tt0111161'},
          watchedAt: DateTime.utc(2024, 1, 2, 3, 4, 5),
        ),
      );
      final request = adapter.requests.single;
      expect(request.path, 'https://api.trakt.tv/sync/history');
      expect(request.headers['trakt-api-key'], 'client-id');
      expect(request.headers['trakt-api-version'], '2');
      expect(request.headers['Authorization'], 'Bearer access');
      // dio encodes the json body before the adapter sees it.
      final encoded = request.data;
      final body = (encoded is String
              ? jsonDecode(encoded)
              : encoded as Map)
          .cast<String, Object?>();
      final movies = (body['movies'] as List).cast<Map<String, Object?>>();
      expect(movies.single['ids'], {'imdb': 'tt0111161'});
      expect(movies.single['watched_at'], '2024-01-02T03:04:05.000Z');
      expect(result.added, 1);
      expect(result.notFound, 0);
      expect(result.ok, isTrue);
    });

    test('reports ids Trakt could not resolve', () async {
      final adapter = _StubAdapter((_) => {
            'added': {'movies': 0},
            'not_found': {
              'movies': [
                {
                  'ids': {'imdb': 'tt0000111'}
                }
              ],
            },
          });
      final client = TraktClient(dio: Dio()..httpClientAdapter = adapter);
      final result = await client.addHistory(
        clientId: 'client-id',
        tokens: TraktTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        ),
        entry: const TraktHistoryEntry(
          kind: 'movies',
          ids: {'imdb': 'tt0000111'},
        ),
      );
      expect(result.added, 0);
      expect(result.notFound, 1);
      expect(result.ok, isFalse);
    });

    test('exchanges a refresh token for a fresh access token', () async {
      final adapter = _StubAdapter((request) {
        expect(request.path, 'https://auth.trakt.tv/oauth/token');
        expect(request.headers['trakt-api-key'], 'client-id');
        final encoded = request.data;
        final body = (encoded is String ? jsonDecode(encoded) : encoded as Map)
            .cast<String, Object?>();
        expect(body, {
          'grant_type': 'refresh_token',
          'client_id': 'client-id',
          'refresh_token': 'old-refresh',
        });
        return {
          'access_token': 'new-access',
          'refresh_token': 'new-refresh',
          'expires_in': 7200,
        };
      });
      final client = TraktClient(dio: Dio()..httpClientAdapter = adapter);
      final tokens = await client.refreshTokens(
        clientId: 'client-id',
        refreshToken: 'old-refresh',
      );
      expect(tokens.accessToken, 'new-access');
      expect(tokens.refreshToken, 'new-refresh');
      expect(tokens.expired, isFalse);
    });

    test('keeps the old refresh token when the response omits one', () async {
      final adapter = _StubAdapter((_) => {
            'access_token': 'new-access',
            'expires_in': 7200,
          });
      final client = TraktClient(dio: Dio()..httpClientAdapter = adapter);
      final tokens = await client.refreshTokens(
        clientId: 'client-id',
        refreshToken: 'old-refresh',
      );
      expect(tokens.refreshToken, 'old-refresh');
    });
  });

  group('trakt service', () {
    test('signs in and keeps the tokens in the secure storage', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = TraktService(
        storage: storage,
        preferences: () => _preferences(),
        clientFactory: (_, __) => client,
      );

      final code = await service.beginSignIn();
      expect(code.userCode, 'ABCD1234');

      client.poll = TraktTokenPoll(
        TraktPollResult.granted,
        TraktTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );
      expect(await service.pollSignIn(), TraktPollResult.granted);
      expect(service.status.connected, isTrue);
      expect(service.status.username, 'seal');
      expect(storage.value, isNotNull);
      expect(storage.value, contains('access'));
    });

    test('a pending poll keeps the user signed out', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = TraktService(
        storage: storage,
        preferences: () => _preferences(),
        clientFactory: (_, __) => client,
      );
      await service.beginSignIn();
      expect(await service.pollSignIn(), TraktPollResult.pending);
      expect(service.status.connected, isFalse);
      expect(storage.value, isNull);
    });

    test('restores the tokens of a previous run', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = TraktService(
        storage: storage,
        preferences: () => _preferences(),
        clientFactory: (_, __) => client,
      );
      await service.beginSignIn();
      client.poll = TraktTokenPoll(
        TraktPollResult.granted,
        TraktTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );
      await service.pollSignIn();

      final restored = TraktService(
        storage: storage,
        preferences: () => _preferences(),
        clientFactory: (_, __) => client,
      );
      await restored.load();
      expect(restored.status.connected, isTrue);
    });

    test('pushes a watched item into the history', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = TraktService(
        storage: storage,
        preferences: () => _preferences(),
        clientFactory: (_, __) => client,
      );
      await service.beginSignIn();
      client.poll = TraktTokenPoll(
        TraktPollResult.granted,
        TraktTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );
      await service.pollSignIn();

      final pushed = await service.pushWatched(
        BaseItem(
          id: 'item-1',
          name: 'Movie',
          type: 'Movie',
          providerIds: const {'Imdb': 'tt0111161'},
        ),
      );
      expect(pushed, isTrue);
      expect(client.pushed.single.kind, 'movies');
      expect(client.pushed.single.ids, {'imdb': 'tt0111161'});
    });

    test('does not push while the sync is off', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = TraktService(
        storage: storage,
        preferences: () => _preferences(enabled: false),
        clientFactory: (_, __) => client,
      );
      final pushed = await service.pushWatched(
        BaseItem(
          id: 'item-1',
          name: 'Movie',
          type: 'Movie',
          providerIds: const {'Imdb': 'tt0111161'},
        ),
      );
      expect(pushed, isFalse);
      expect(client.pushed, isEmpty);
    });

    test('signing out revokes the token and clears the storage', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = TraktService(
        storage: storage,
        preferences: () => _preferences(),
        clientFactory: (_, __) => client,
      );
      await service.beginSignIn();
      client.poll = TraktTokenPoll(
        TraktPollResult.granted,
        TraktTokens(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresAt: DateTime.now().add(const Duration(days: 1)),
        ),
      );
      await service.pollSignIn();

      await service.signOut();
      expect(client.revoked, isTrue);
      expect(service.status.connected, isFalse);
      expect(storage.value, isNull);
    });

    TraktService makeService(_MemoryStorage storage, _FakeClient client) =>
        TraktService(
          storage: storage,
          preferences: () => _preferences(),
          clientFactory: (_, __) => client,
        );

    Future<TraktService> signedIn(
      _MemoryStorage storage,
      _FakeClient client,
      TraktTokens tokens,
    ) async {
      final service = makeService(storage, client);
      await service.beginSignIn();
      client.poll = TraktTokenPoll(TraktPollResult.granted, tokens);
      await service.pollSignIn();
      return service;
    }

    test('load refreshes expired tokens and persists the new ones', () async {
      final storage = _MemoryStorage()
        ..value = jsonEncode(_expiredTokens().toJson());
      final client = _FakeClient();
      final service = makeService(storage, client);

      await service.load();

      expect(client.refreshCalls, 1);
      expect(client.lastRefreshToken, 'refresh');
      expect(service.status.connected, isTrue);
      expect(service.status.reauthRequired, isFalse);
      final persisted = TraktTokens.fromJson(
        Map<String, dynamic>.from(jsonDecode(storage.value!) as Map),
      );
      expect(persisted.accessToken, 'refreshed-access');
      expect(persisted.expired, isFalse);
    });

    test('load leaves valid tokens alone', () async {
      final storage =
          _MemoryStorage()..value = jsonEncode(_validTokens().toJson());
      final client = _FakeClient();
      final service = makeService(storage, client);

      await service.load();

      expect(client.refreshCalls, 0);
      expect(service.status.connected, isTrue);
    });

    test('load flags re-auth when refreshing expired tokens fails', () async {
      final storage = _MemoryStorage()
        ..value = jsonEncode(_expiredTokens().toJson());
      final client = _FakeClient()..refreshFails = true;
      final service = makeService(storage, client);

      await service.load();

      expect(service.status.connected, isFalse);
      expect(service.status.reauthRequired, isTrue);
      expect(storage.value, isNull);
    });

    test('push refreshes an expired token before sending', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = await signedIn(storage, client, _expiredTokens());

      final pushed = await service.pushWatched(_watchedItem());

      expect(pushed, isTrue);
      expect(client.refreshCalls, 1);
      expect(client.pushed, hasLength(1));
      expect(service.status.connected, isTrue);
    });

    test('a valid token is used without refreshing', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient();
      final service = await signedIn(storage, client, _validTokens());

      await service.pushWatched(_watchedItem());

      expect(client.refreshCalls, 0);
      expect(client.pushed, hasLength(1));
    });

    test('a 401 triggers one refresh and a retry', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient()
        ..historyResponses.addAll([
          TraktException('unauthorized', statusCode: 401),
          const TraktHistoryResult(added: 1),
        ]);
      final service = await signedIn(storage, client, _validTokens());

      final pushed = await service.pushWatched(_watchedItem());

      expect(pushed, isTrue);
      expect(client.refreshCalls, 1);
      expect(client.pushed, hasLength(2));
      expect(service.status.connected, isTrue);
    });

    test('a failed refresh after 401 signs the user out', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient()
        ..refreshFails = true
        ..historyResponses
            .add(TraktException('unauthorized', statusCode: 401));
      final service = await signedIn(storage, client, _validTokens());

      final pushed = await service.pushWatched(_watchedItem());

      expect(pushed, isFalse);
      expect(service.status.connected, isFalse);
      expect(service.status.reauthRequired, isTrue);
      expect(storage.value, isNull);
    });

    test('an expired token whose refresh fails signs the user out', () async {
      final storage = _MemoryStorage();
      final client = _FakeClient()..refreshFails = true;
      final service = await signedIn(storage, client, _expiredTokens());

      final pushed = await service.pushWatched(_watchedItem());

      expect(pushed, isFalse);
      expect(client.pushed, isEmpty);
      expect(service.status.connected, isFalse);
      expect(service.status.reauthRequired, isTrue);
      expect(storage.value, isNull);
    });
  });
}
