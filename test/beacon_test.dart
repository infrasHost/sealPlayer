import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/home/home_page.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart'
    show publishCore, publishRouteChange;
import 'package:sealplayer2/core/router/panel_buttons.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/widgets/windows_ime.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/features/beacon/beacon.dart';
import 'package:sealplayer2/features/beacon/beacon_panel.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'package:sealplayer2/features/trakt/trakt.dart' show codeChallenge;
import 'package:sealplayer2/player/playback_logic.dart';
import 'package:sealplayer2/player/playback_session.dart';

import 'support/fake_emby.dart';

class _Loopback extends HttpOverrides {
  HttpClient browser() =>
      super.createHttpClient(null)..findProxy = (_) => 'DIRECT';
}

const origin = 'https://beacon.test';
const caps = {
  'version': 1,
  'publicUrl': origin,
  'roomPreferences': true,
  'oidc': {
    'flow': 'authorization_code_pkce',
    'issuer': 'https://login.test/oidc',
    'scope': 'rooms',
    'audience': 'https://beacon.test/api',
    'webClientId': 'web',
  },
  'mediaModes': ['emby'],
  'transports': ['http-long-polling'],
  'heartbeatMs': 15000,
  'maxWaitMs': 25000,
};
const media = {
  'serverId': 'native',
  'itemId': 'e1',
  'mediaSourceId': 'original',
};
const entry = {
  'roomId': 'shared',
  'code': 'K7M3-X9PA',
  'sessionId': 'local',
  'sessionToken': 'session',
  'expiresAtMs': 4000000000000,
  'snapshot': {
    'seq': 10,
    'sourceEpoch': 1,
    'mediaRevision': 2,
    'mode': 'emby',
    'media': media,
    'permissions': ['member.status', 'playback.request.pause'],
    'sourceSessionId': 'remote',
    'sessions': [
      {
        'sessionId': 'remote',
        'online': true,
        'client': 'player',
        'status': 'ready',
      },
    ],
  },
};
String saved() => jsonEncode({
  'origin': origin,
  'caps': caps,
  'clientId': 'native',
  'access': 'access',
  'expires': 4000000000000,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  String renewable({int? expires, Json? room}) => jsonEncode({
    ...jsonDecode(saved()) as Json,
    'refresh': 'original',
    'tokenEndpoint': 'https://login.test/token',
    'expires': expires ?? 4000000000000,
    'room': ?room,
  });
  const rotated = {
    'access_token': 'renewed',
    'token_type': 'Bearer',
    'refresh_token': 'replacement',
    'expires_in': 3600,
  };

  test(
    'startup and concurrent callers share one rotation and keep it after restart',
    () async {
      final gate = Completer<Object?>();
      final started = Completer<void>();
      final api = StubHttpAdapter((r) {
        expect(r.uri.toString(), 'https://login.test/token');
        expect(r.contentType, Headers.formUrlEncodedContentType);
        expect(r.data, {
          'grant_type': 'refresh_token',
          'refresh_token': 'original',
          'resource': '$origin/api',
          'client_id': 'native',
        });
        started.complete();
        return gate.future;
      });
      final beacon = Beacon(
        storage,
        renewable(expires: 1),
        dio: Dio()..httpClientAdapter = api,
      );
      addTearDown(beacon.dispose);
      expect(beacon.signedIn, isTrue);
      await started.future;
      final pending = [beacon.ensureAccess(), beacon.ensureAccess()];
      gate.complete(rotated);
      await Future.wait(pending);
      expect(api.requests, hasLength(1));
      final remembered = await storage.read(key: beaconKey);
      expect(jsonDecode(remembered!)['refresh'], 'replacement');
      final next = StubHttpAdapter((r) {
        expect(r.data['refresh_token'], 'replacement');
        return {...rotated}..remove('refresh_token');
      });
      final restarted = Beacon(
        storage,
        remembered,
        dio: Dio()..httpClientAdapter = next,
      );
      addTearDown(restarted.dispose);
      await restarted.ensureAccess(force: true);
      expect(
        jsonDecode((await storage.read(key: beaconKey))!)['refresh'],
        'replacement',
      );
    },
  );

  test(
    '401 replays a creation once with the same idempotency key and new access',
    () async {
      final api = StubHttpAdapter((r) {
        if (r.uri.path == '/token') return rotated;
        if (r.headers['Authorization'] == 'Bearer access') {
          return (401, {'code': 'invalid_access'});
        }
        expect(r.headers['Authorization'], 'Bearer renewed');
        return (403, {'code': 'forbidden'});
      });
      final beacon = Beacon(
        storage,
        renewable(),
        dio: Dio()..httpClientAdapter = api,
      );
      addTearDown(beacon.dispose);
      await expectLater(
        beacon.enter(),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'forbidden')),
      );
      expect(api.requests, hasLength(3));
      expect(
        api.requests.first.headers['Idempotency-Key'],
        api.requests.last.headers['Idempotency-Key'],
      );
      expect(beacon.signedIn, isTrue);
    },
  );

  testWidgets(
    'seven days offline: retry a failed write without rotating again',
    (t) async {
      final savedLogin = renewable(
        expires: DateTime.now()
            .subtract(const Duration(days: 7))
            .millisecondsSinceEpoch,
      );
      FlutterSecureStorage.setMockInitialValues(
        Map.unmodifiable({beaconKey: savedLogin}),
      );
      final api = StubHttpAdapter((_) => rotated);
      final beacon = Beacon(
        storage,
        savedLogin,
        dio: Dio()..httpClientAdapter = api,
      );
      await t.pump(const Duration(seconds: 1));
      expect(beacon.notice, 'storage');
      expect(beacon.signedIn, isTrue);
      FlutterSecureStorage.setMockInitialValues({beaconKey: savedLogin});
      await t.pump(const Duration(seconds: 31));
      expect(api.requests.map((r) => r.uri.path), ['/token', '/api/v1/time']);
      expect(
        jsonDecode((await storage.read(key: beaconKey))!)['refresh'],
        'replacement',
      );
      expect(beacon.notice, isNull);
      beacon.dispose();
    },
  );

  for (final offline in [true, false]) {
    test(
      'repeated API 401 only expires an unrefreshable login ($offline)',
      () async {
        final persisted = offline ? renewable() : saved();
        await storage.write(key: beaconKey, value: persisted);
        final api = StubHttpAdapter(
          (r) => r.uri.path == '/token'
              ? rotated
              : (401, {'code': 'invalid_access'}),
        );
        final beacon = Beacon(
          storage,
          persisted,
          dio: Dio()..httpClientAdapter = api,
        );
        addTearDown(beacon.dispose);
        await expectLater(
          beacon.enter(),
          throwsA(
            isA<BeaconError>().having(
              (e) => e.code,
              'code',
              offline ? 'invalid_response' : 'invalid_access',
            ),
          ),
        );
        expect(api.requests, hasLength(offline ? 3 : 1));
        expect(beacon.signedIn, offline);
        final stored = await storage.read(key: beaconKey);
        if (offline) {
          expect(jsonDecode(stored!)['refresh'], 'replacement');
        } else {
          expect(stored, isNull);
        }
      },
    );
  }

  test(
    'temporary errors preserve login, only invalid_grant discards refresh credentials',
    () async {
      final persisted = renewable();
      await storage.write(key: beaconKey, value: persisted);
      var status = 503;
      final api = StubHttpAdapter((r) {
        if (status == 0) {
          throw DioException.connectionTimeout(
            timeout: Duration.zero,
            requestOptions: r,
          );
        }
        return (status, {'error': 'invalid_grant'});
      });
      final beacon = Beacon(
        storage,
        persisted,
        dio: Dio()..httpClientAdapter = api,
      );
      addTearDown(beacon.dispose);
      for (final code in [503, 0, 400]) {
        status = code;
        await expectLater(
          beacon.ensureAccess(force: true),
          throwsA(isA<BeaconError>()),
        );
        expect(beacon.signedIn, code != 400);
        expect(
          await storage.read(key: beaconKey),
          code == 400 ? null : persisted,
        );
      }
    },
  );

  for (final expired in [false, true]) {
    test(
      'near expiry rotates before room renewal, invalid_session only drops the room ($expired)',
      () async {
        final now = DateTime.now().millisecondsSinceEpoch;
        final pending = Completer<Object?>();
        final renewed = Completer<void>();
        final api = StubHttpAdapter((r) async {
          if (r.uri.path == '/token') return rotated;
          if (r.uri.path.endsWith('/time')) return {'t1': now, 't2': now};
          if (!r.uri.path.endsWith('/renew')) return pending.future;
          expect(r.headers['Authorization'], 'Bearer renewed');
          expect(r.data, {'sessionToken': 'session'});
          expect(
            jsonDecode((await storage.read(key: beaconKey))!)['refresh'],
            'replacement',
          );
          renewed.complete();
          return expired
              ? (401, {'code': 'invalid_session'})
              : {'expiresAtMs': now + 3600000};
        });
        final beacon = Beacon(
          storage,
          renewable(
            expires: now + 290000,
            room: {...entry, 'expiresAtMs': now + 290000},
          ),
          dio: Dio()..httpClientAdapter = api,
        );
        addTearDown(() {
          beacon.dispose();
          pending.complete({'events': []});
        });
        await renewed.future;
        await pumpEventQueue();
        expect(beacon.signedIn, isTrue);
        expect(beacon.room?.expires, expired ? null : now + 3600000);
        expect(
          jsonDecode(
            (await storage.read(key: beaconKey))!,
          )['room']?['expiresAtMs'],
          expired ? null : now + 3600000,
        );
        expect(api.requests.where((r) => r.uri.path == '/token'), hasLength(1));
      },
    );
  }

  test(
    'legacy login keeps its service after logout and a reset is persistent',
    () async {
      final settings = await Hive.openBox<Object?>(
        'party.account',
        bytes: Uint8List(0),
      );
      addTearDown(settings.close);
      final legacy = Beacon(storage, saved(), settings: settings);
      addTearDown(legacy.dispose);
      expect(legacy.service, (origin: origin, appId: 'native'));
      await legacy.logout();
      final signedOut = Beacon(storage, null, settings: settings);
      addTearDown(signedOut.dispose);
      expect(signedOut.service, legacy.service);
      await signedOut.saveService('https://beacon.cat.us.com/', ' ');
      final restored = Beacon(storage, null, settings: settings);
      addTearDown(restored.dispose);
      expect(restored.service, defaultBeaconService);
      await expectLater(
        restored.saveService('https://test.com', 'bad id'),
        throwsA(isA<BeaconError>()),
      );
      expect(restored.service, defaultBeaconService);
    },
  );

  test(
    'an invitation targets only its own origin and keeps the secret in the request body',
    () async {
      final invite = parseInvitation(
        '$origin/join/k7m3x9pa#invite=one_use',
        'https://other.test',
      );
      expect(invite, (origin: origin, code: 'K7M3-X9PA', invite: 'one_use'));
      for (final input in [
        'http://outside.test',
        'https://user@host.test',
        'https://example.test/path',
        'http://127.0.0.1.test',
      ]) {
        expect(() => beaconOrigin(input), throwsA(isA<BeaconError>()));
      }
      final poll = Completer<Object?>();
      final api = StubHttpAdapter((r) {
        expect(r.uri.origin, origin);
        expect(r.uri.toString(), isNot(contains('one_use')));
        if (r.uri.path.endsWith('/capabilities')) {
          expect(r.headers.containsKey('Authorization'), false);
          return {
            ...caps,
            'oidc': {...caps['oidc'] as Json, 'audience': 'other-resource'},
          };
        }
        if (r.uri.path.endsWith('/join')) {
          expect(r.headers['Authorization'], 'Bearer access');
          expect(r.data['invite'], 'one_use');
          return (201, entry);
        }
        if (r.uri.path.endsWith('/time')) return {'t1': 1, 't2': 1};
        expect(r.headers['Authorization'], 'Bearer session');
        if (r.method == 'GET') return poll.future;
        return (204, null);
      });
      final beacon = Beacon(
        storage,
        saved(),
        dio: Dio()..httpClientAdapter = api,
      );
      addTearDown(beacon.dispose);
      await expectLater(
        beacon.enter(
          invitation: parseInvitation('K7M3-X9PA', 'https://other.test'),
        ),
        throwsA(isA<BeaconError>()),
      );
      expect(api.requests, isEmpty);
      await beacon.enter(invitation: invite);
      await expectLater(
        beacon.login(origin, 'native'),
        throwsA(
          isA<BeaconError>().having((e) => e.code, 'code', 'login_changed'),
        ),
      );
      await beacon.room!.write('member.status', {'status': 'ready'});
      expect(
        api.requests.any((r) => r.uri.queryParameters['after'] == '10'),
        true,
      );
      final box = await Hive.openBox<Object?>(
        'party-export',
        bytes: Uint8List(0),
      );
      addTearDown(box.close);
      final stored = await storage.readAll();
      expect(stored[beaconKey], isNot(contains('one_use')));
      expect(stored[beaconKey], isNot(contains('original')));
      expect(collectBackup(box, stored)['secrets'], isEmpty);
      await beacon.leave();
      poll.complete({'events': []});
      expect(beacon.room, isNull);
      await beacon.logout();
      expect(await storage.read(key: beaconKey), isNull);
    },
  );

  testWidgets('approval retries the same application after an interruption', (
    tester,
  ) async {
    var checks = 0;
    final api = StubHttpAdapter((r) {
      if (r.uri.path.endsWith('/join')) return (202, {'requestId': 'pending'});
      return ++checks == 1
          ? (503, {'code': 'unavailable'})
          : (403, {'code': 'forbidden'});
    });
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = api,
    );
    final result = expectLater(
      beacon.enter(invitation: parseInvitation('K7M3X9PA', origin)),
      throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'denied_join')),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(beacon.waiting, true);
    expect(beacon.approvalNumber, 'ending');
    expect(beacon.notice, 'retry_approval');
    await tester.pump(const Duration(seconds: 2));
    await result;
    expect(beacon.waiting, false);
    expect(beacon.notice, isNull);
    expect(api.requests.map((r) => r.uri.path), [
      '/api/v1/join',
      '/api/v1/join-requests/pending',
      '/api/v1/join-requests/pending',
    ]);
    beacon.dispose();
  });

  testWidgets(
    'reconnection keeps only technical diagnostics and reuses event IDs',
    (tester) async {
      final pending = Completer<Object?>();
      final keys = <String>[];
      final api = StubHttpAdapter((r) {
        final now = DateTime.now().millisecondsSinceEpoch;
        if (r.uri.path.endsWith('/time')) return {'t1': now, 't2': now};
        if (r.uri.path.endsWith('/snapshot')) return entry['snapshot'];
        if (r.method == 'GET') return pending.future;
        keys.add(r.data['requestId']);
        if (keys.length == 1) throw DioException(requestOptions: r);
        return {'seq': 11};
      });
      final room = BeaconRoom(
        Dio()..httpClientAdapter = api,
        origin,
        caps,
        entry,
      );
      room.connect();
      await tester.pump(const Duration(milliseconds: 5));
      room.reconnect(onlyHttp: true);
      expect(room.diagnostics['transport'], 'reconnecting');
      await tester.pump(const Duration(milliseconds: 5));
      expect(room.ready, true);
      final write = room.write('member.status', {'status': 'ready'});
      await tester.pump(const Duration(milliseconds: 5));
      await write;
      expect(keys, [keys.first, keys.first]);
      expect(room.diagnostics, {
        'transport': 'HTTP',
        'reconnects': 1,
        'retries': 1,
        'downgrades': 0,
        'upgradeFailures': 0,
        'applied': 0,
        'lastDelayMs': null,
        'clockSamples': 3,
        'clockRttMs': greaterThanOrEqualTo(0),
        'corrections': 0,
      });
      room.dispose();
      pending.complete({'events': []});
      await tester.pump();
    },
  );

  test(
    'refreshing a member snapshot preserves the next live request exactly once',
    () async {
      final pending = Completer<Object?>();
      final caughtUp = Completer<void>();
      final snapshot = {
        ...entry['snapshot'] as Json,
        'sourceSessionId': 'local',
        'permissions': ['playback.publish'],
      };
      final api = StubHttpAdapter((r) {
        final now = DateTime.now().millisecondsSinceEpoch;
        if (r.uri.path.endsWith('/time')) return {'t1': now, 't2': now};
        if (r.uri.path.endsWith('/snapshot')) {
          return {
            ...snapshot,
            'seq': 12,
            'settings': {'locked': true},
          };
        }
        if (r.uri.queryParameters['after'] == '12') {
          caughtUp.complete();
          return pending.future;
        }
        final request = {
          'type': 'playback.request',
          'seq': 12,
          'mediaRevision': 2,
          'sourceEpoch': 1,
          'receivedAtMs': now,
          'data': {'paused': true},
        };
        return {
          'events': [
            {'type': 'member.changed', 'seq': 11, 'sourceEpoch': 1},
            request,
            request,
          ],
        };
      });
      final room = BeaconRoom(Dio()..httpClientAdapter = api, origin, caps, {
        ...entry,
        'snapshot': snapshot,
      });
      addTearDown(room.dispose);
      var count = 0;
      room.addListener(() {
        if (room.request == null) return;
        count++;
        room.request = null;
      });
      room.connect();
      await caughtUp.future.timeout(const Duration(seconds: 2));
      expect(count, 1);
      expect(room.cursor, 12);
      expect(room.locked, isTrue);
      expect(room.diagnostics['applied'], 1);
      expect(room.diagnostics['lastDelayMs'], isA<int>());
      pending.complete({'events': []});
    },
  );

  test(
    'PKCE preserves issuer paths, releases the port and saves only authorized credentials',
    () async {
      var authorized = false;
      var advertised = <String, dynamic>{};
      var offline = true;
      final api = StubHttpAdapter(
        (r) => switch (r.uri.path) {
          '/api/v1/capabilities' => {
            ...caps,
            'oidc': {...caps['oidc'] as Json, ...advertised},
          },
          '/oidc/.well-known/openid-configuration' => {
            'issuer': 'https://login.test/oidc',
            'authorization_endpoint': 'https://login.test/auth',
            'token_endpoint': 'https://login.test/token',
            'scopes_supported': [
              'openid',
              'profile',
              if (offline) 'offline_access',
            ],
            'grant_types_supported': [
              'authorization_code',
              if (offline) 'refresh_token',
            ],
          },
          '/token' => {
            'access_token': 'api',
            if (offline) 'refresh_token': 'offline',
            'id_token':
                'identity.${base64Url.encode(utf8.encode(jsonEncode({'name': 'Sam'})))}.signature',
            'token_type': 'Bearer',
            'expires_in': 600,
          },
          '/api/v1/me/preferences' =>
            authorized ? {} : (403, {'code': 'forbidden'}),
          _ => (404, {}),
        },
      );
      final beacon = Beacon(storage, null, dio: Dio()..httpClientAdapter = api);
      addTearDown(beacon.dispose);
      await expectLater(
        beacon.login(origin, ''),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'native_id')),
      );
      await expectLater(
        beacon.login(origin, 'web'),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'native_id')),
      );
      final occupied = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final port = occupied.port;
      await expectLater(
        beacon.login(origin, 'native', port: port),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'port_busy')),
      );
      await occupied.close(force: true);
      await expectLater(
        beacon.login(
          origin,
          'native',
          port: port,
          open: (_) async => beacon.cancel(),
        ),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'cancelled')),
      );
      late String challenge;
      Future<void> signIn([String id = 'native']) => beacon.login(
        origin,
        id,
        port: port,
        open: (url) async {
          final query = url.queryParameters;
          expect(query['client_id'], id.isEmpty ? 'auto-player' : id);
          expect(
            query['scope'],
            offline
                ? 'openid profile offline_access rooms'
                : 'openid profile rooms',
          );
          expect(query['prompt'], offline ? 'consent' : null);
          expect(query['resource'], '$origin/api');
          expect(query['code_challenge_method'], 'S256');
          challenge = query['code_challenge']!;
          final browser = _Loopback().browser();
          final callback = Uri.parse(query['redirect_uri']!);
          for (final state in ['wrong', query['state']!]) {
            final request = await browser.getUrl(
              callback.replace(
                queryParameters: {'code': 'code', 'state': state},
              ),
            );
            final response = await request.close();
            expect(response.statusCode, state == 'wrong' ? 400 : 200);
            final page = await utf8.decoder.bind(response).join();
            expect(page, contains(state == 'wrong' ? '重新登录' : '查看登录结果'));
          }
          browser.close();
        },
      );
      await expectLater(
        signIn(),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'api_scope')),
      );
      expect(beacon.signedIn, false);
      expect(await storage.read(key: beaconKey), isNull);
      authorized = true;
      await signIn();
      expect(beacon.signedIn, true);
      expect(beacon.accountName, 'Sam');
      expect(beacon.link, BeaconLink.idle);
      expect(
        jsonDecode((await storage.read(key: beaconKey))!)['refresh'],
        'offline',
      );
      final exchange = api.requests.lastWhere((r) => r.uri.path == '/token');
      expect(codeChallenge(exchange.data['code_verifier']), challenge);
      expect(exchange.data.containsKey('client_secret'), false);
      expect(api.requests.last.headers['Authorization'], 'Bearer api');
      expect(await storage.read(key: beaconKey), isNot(contains('identity')));
      expect(beacon.customClientId, 'native');

      advertised = {
        'nativeClientId': 'auto-player',
        'nativeRedirectUris': ['http://127.0.0.1:$port/other'],
        'registrationUrl': 'https://beacon.test/developers',
      };
      await expectLater(
        signIn(''),
        throwsA(
          isA<BeaconError>().having(
            (e) => e.registrationUrl,
            'registration',
            'https://beacon.test/developers',
          ),
        ),
      );
      await signIn('my-own-player');
      expect(beacon.customClientId, 'my-own-player');
      advertised['nativeRedirectUris'] = ['http://127.0.0.1:$port/callback'];
      await signIn('');
      expect(beacon.clientId, 'auto-player');
      expect(beacon.customClientId, isEmpty);
      final restored = Beacon(storage, await storage.read(key: beaconKey));
      addTearDown(restored.dispose);
      expect(restored.customClientId, isEmpty);
      expect(restored.clientId, 'auto-player');
      expect(restored.accountName, 'Sam');
      expect(
        api.requests.lastWhere((r) => r.uri.path == '/token').data['client_id'],
        'auto-player',
      );
      offline = false;
      await signIn();
      expect(beacon.signedIn, isTrue);
      expect(beacon.canRefresh, isFalse);
      expect(
        jsonDecode((await storage.read(key: beaconKey))!)['refresh'],
        isNull,
      );
    },
  );

  test(
    'switching instances rediscovers the issuer and never forwards a stored credential',
    () async {
      const next = 'https://next.test';
      final api = StubHttpAdapter((r) {
        expect(r.uri.toString(), '$next/api/v1/capabilities');
        expect(r.headers.containsKey('Authorization'), false);
        return {
          ...caps,
          'publicUrl': next,
          'oidc': {
            ...caps['oidc'] as Json,
            'issuer': 'https://next-login.test/oidc',
            'audience': '$next/api',
            'nativeClientId': 'next-player',
            'nativeRedirectUris': ['http://127.0.0.1:18122/callback'],
          },
        };
      });
      final beacon = Beacon(
        storage,
        saved(),
        dio: Dio()..httpClientAdapter = api,
      );
      addTearDown(beacon.dispose);
      await expectLater(
        beacon.login(
          next,
          '',
          confirm: (instance, issuer, resource) async {
            expect(instance, next);
            expect(issuer, 'https://next-login.test/oidc');
            expect(resource, '$next/api');
            return false;
          },
        ),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'cancelled')),
      );
      expect(api.requests, hasLength(1));
      expect(beacon.origin, origin);
      expect(beacon.customClientId, 'native');
      expect(beacon.signedIn, true);
    },
  );

  testWidgets('browse link badge follows room readiness and preserves alerts', (
    t,
  ) async {
    final events = Completer<Object?>();
    var offline = true;
    final api = StubHttpAdapter((request) {
      if (offline) {
        throw DioException.connectionTimeout(
          timeout: Duration.zero,
          requestOptions: request,
        );
      }
      if (request.method == 'DELETE') return (204, null);
      if (request.uri.path.endsWith('/time')) return {'t1': 1, 't2': 1};
      if (request.uri.path.endsWith('/rooms')) return (201, entry);
      return events.future;
    });
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = api,
    );
    var taps = 0;
    await t.pumpWidget(
      ProviderScope(
        overrides: [beaconProvider.overrideWithValue(beacon)],
        child: FluentApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: Center(child: BeaconButton(onPressed: () => taps++)),
        ),
      ),
    );
    final button = find.byType(BeaconButton);
    final l = AppLocalizations.of(t.element(button));
    void checkLink(Color color, String description) {
      final label = '${l.watchTogether} · $description';
      expect(
        t
            .widget<Tooltip>(
              find.descendant(of: button, matching: find.byType(Tooltip)),
            )
            .message,
        label,
      );
      expect(find.bySemanticsLabel(label), findsOneWidget);
      final link = find.byIcon(
        color == SealColors.star ? Icons.link_off : Icons.link,
      );
      final icon = t.widget<Icon>(link);
      expect(icon.size, 12);
      expect(icon.color, color);
      final badge = find
          .ancestor(of: link, matching: find.byType(IgnorePointer))
          .first;
      expect(t.getSize(badge), const Size.square(16));
      expect(
        t.getBottomRight(badge),
        t.getBottomRight(button) + const Offset(2, 2),
      );
    }

    await t.pump(const Duration(milliseconds: 500));
    expect(beacon.signedIn, isTrue);
    checkLink(SealColors.star, l.beaconLinkDown);
    await t.tapAt(t.getCenter(find.byIcon(Icons.link_off)));
    await t.pumpAndSettle();
    expect(taps, 1);
    offline = false;
    beacon.refreshReachability();
    await t.pump(const Duration(milliseconds: 500));
    checkLink(SealColors.ratingStar, l.beaconLinkReady);
    final joining = beacon.enter();
    await t.pump(Duration.zero);
    await joining;
    final room = beacon.room!;
    checkLink(SealColors.success, l.beaconLinkRoom);
    final dots = find.descendant(
      of: button,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.constraints ==
                const BoxConstraints.tightFor(width: 9, height: 9),
      ),
    );
    expect(dots, findsNothing);
    room.error = 'network';
    room.dismissRequest();
    await t.pump();
    checkLink(SealColors.star, l.beaconLinkDown);
    expect(
      (t.widget<Container>(dots).decoration! as BoxDecoration).color,
      SealColors.ratingStar,
    );
    room.error = null;
    room.recovering = true;
    room.dismissRequest();
    await t.pump();
    checkLink(SealColors.star, l.beaconLinkDown);
    expect(find.byType(RepeatingAnimationBuilder<double>), findsOneWidget);
    room.recovering = false;
    room.dismissRequest();
    await t.pump();
    checkLink(SealColors.success, l.beaconLinkRoom);
    final leaving = beacon.leave();
    await t.pump(Duration.zero);
    await leaving;
    events.complete({'events': []});
    await t.pump();
    checkLink(SealColors.ratingStar, l.beaconLinkReady);
    await beacon.logout();
    await t.pump();
    checkLink(SealColors.star, l.beaconLinkDown);
    await t.pumpWidget(const SizedBox());
    beacon.dispose();
  });

  Widget panel(Beacon beacon, {bool compact = false}) => ProviderScope(
    overrides: [beaconProvider.overrideWithValue(beacon)],
    child: FluentApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      home: ScaffoldPage(
        content: SingleChildScrollView(child: BeaconPanel(compact: compact)),
      ),
    ),
  );

  testWidgets(
    'room waits for a ready core and follows only proxied route changes',
    (t) async {
      publishCore('seal:fixture@127.0.0.1:9123');
      addTearDown(() => publishCore(null));
      final api = StubHttpAdapter((r) {
        if (r.uri.path.endsWith('/time')) return {'t1': 1, 't2': 1};
        if (r.uri.path.endsWith('/snapshot')) return entry['snapshot'];
        return {'events': []};
      });
      final room = BeaconRoom(
        Dio()..httpClientAdapter = api,
        origin,
        caps,
        entry,
      );
      room.connect();
      await t.pump(const Duration(milliseconds: 20));
      expect(room.ready, isTrue);
      publishCore(null);
      await t.pump(const Duration(seconds: 16));
      expect(room.recovering, isTrue);
      expect(room.diagnostics['reconnects'], 0);
      publishCore('seal:fixture@127.0.0.1:9124');
      await t.pump(const Duration(milliseconds: 20));
      expect(room.diagnostics['reconnects'], 1);
      expect(room.ready, isTrue);
      publishRouteChange(
        const NetworkProfile(
          NetworkMode.subscription,
          others: NetworkRoute.direct,
        ),
      );
      await t.pump(const Duration(milliseconds: 20));
      expect(room.diagnostics['reconnects'], 1);
      publishRouteChange(
        const NetworkProfile(
          NetworkMode.direct,
          others: NetworkRoute.subscription,
        ),
      );
      await t.pump(const Duration(milliseconds: 20));
      expect(room.diagnostics['reconnects'], 2);
      expect(room.ready, isTrue);
      room.dispose();
      await t.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('idle checks debounce panel opens and follow network changes', (
    t,
  ) async {
    addTearDown(() => publishCore(null));
    final api = StubHttpAdapter((r) => {'t1': 1, 't2': 1});
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = api,
    );
    await t.pump(const Duration(milliseconds: 500));
    final probe = api.requests.single;
    expect(probe.method, 'GET');
    expect(probe.uri.toString(), '$origin/api/v1/time');
    expect(probe.headers, isNot(contains('Authorization')));
    expect(probe.connectTimeout, const Duration(seconds: 5));
    expect(probe.receiveTimeout, const Duration(seconds: 5));
    expect(beacon.link, BeaconLink.idle);
    await t.pump(const Duration(seconds: 74));
    expect(api.requests, hasLength(1));
    await t.pump(const Duration(seconds: 1));
    expect(api.requests, hasLength(2));
    for (var i = 0; i < 3; i++) {
      await t.pumpWidget(panel(beacon));
      await t.pump(const Duration(milliseconds: 200));
      await t.pumpWidget(const SizedBox());
    }
    expect(api.requests, hasLength(2));
    await t.pump(const Duration(milliseconds: 300));
    expect(api.requests, hasLength(3));
    publishCore('seal:fixture@127.0.0.1:9123');
    await t.pump(const Duration(milliseconds: 500));
    expect(api.requests, hasLength(4));
    beacon.dispose();
  });

  testWidgets(
    'transport errors preserve credentials and real traffic supersedes idle checks',
    (t) async {
      await storage.write(key: beaconKey, value: saved());
      final pending = Completer<Object?>();
      var status = 200;
      final api = StubHttpAdapter((r) {
        if (status == 0) {
          throw DioException.connectionTimeout(
            timeout: Duration.zero,
            requestOptions: r,
          );
        }
        if (status == 202 && r.uri.path.endsWith('/time')) {
          return pending.future;
        }
        return (status, {'code': 'forbidden'});
      });
      final http = Dio()..httpClientAdapter = api;
      final beacon = Beacon(storage, saved(), dio: http);
      await t.pump(const Duration(milliseconds: 500));
      expect(beacon.serverReachable, isTrue);
      for (final code in [403, 0]) {
        status = code;
        final failed = expectLater(beacon.enter(), throwsA(isA<BeaconError>()));
        await t.pump(Duration.zero);
        await failed;
        expect(beacon.serverReachable, code == 403);
      }
      expect(beacon.signedIn, isTrue);
      expect(beacon.notice, isNull);
      expect(await storage.read(key: beaconKey), saved());
      status = 202;
      beacon.refreshReachability();
      await t.pump(const Duration(milliseconds: 500));
      final token = api.requests.last.cancelToken!;
      final traffic = http.get<dynamic>('$origin/api/v1/me/preferences');
      await t.pump(Duration.zero);
      await traffic;
      expect(token.isCancelled, isTrue);
      expect(beacon.serverReachable, isTrue);
      pending.complete((503, {}));
      await t.pump();
      expect(beacon.serverReachable, isTrue);
      beacon.dispose();
    },
  );

  for (final logout in [false, true]) {
    testWidgets(
      'cancel an in-flight idle check on ${logout ? "logout" : "dispose"}',
      (t) async {
        final pending = Completer<Object?>();
        final api = StubHttpAdapter((r) => pending.future);
        final beacon = Beacon(
          storage,
          saved(),
          dio: Dio()..httpClientAdapter = api,
        );
        await t.pump(const Duration(milliseconds: 500));
        final cancel = api.requests.single.cancelToken!;
        if (logout) {
          await beacon.logout();
        } else {
          beacon.dispose();
        }
        expect(cancel.isCancelled, isTrue);
        pending.complete({'t1': 1, 't2': 1});
        await t.pump(const Duration(seconds: 80));
        expect(api.requests, hasLength(1));
        expect(beacon.serverReachable, isFalse);
        if (logout) beacon.dispose();
      },
    );
  }

  testWidgets(
    'hosts decide requests, lock the room and copy one-time invites',
    (tester) async {
      var policy = 'approval';
      var locked = false;
      var revision = 42;
      Json snapshot() => {
        ...entry['snapshot'] as Json,
        'media': null,
        'revision': revision,
        'settings': {'joinPolicy': policy, 'locked': locked},
        'permissions': [
          'room.settings',
          'join.approve',
          'member.invite',
          'member.remove',
        ],
        'memberId': 'me',
        'members': [
          {'memberId': 'me', 'role': 'owner'},
          {'memberId': 'other', 'role': 'admin'},
        ],
      };
      final decisions = <String, bool>{};
      final revisions = <int>[];
      final api = StubHttpAdapter((r) {
        expect(r.headers['Authorization'], 'Bearer session');
        final name = r.uri.pathSegments.last;
        if (name == 'join-requests') {
          return {
            'requests': [
              for (final id in ['first', 'second', 'expired'])
                if (!decisions.containsKey(id))
                  {
                    'requestId': id,
                    'client': 'player',
                    'expiresAtMs': id == 'expired' ? 0 : 4000000000000,
                  },
            ],
          };
        }
        if (name == 'settings') {
          expect(r.method, 'PATCH');
          revisions.add(r.data['revision']);
          revision++;
          locked = r.data['locked'] ?? locked;
          policy = r.data['joinPolicy'] ?? policy;
          return (204, null);
        }
        if (name == 'snapshot') return snapshot();
        if (name == 'invites') {
          expect(r.method, 'POST');
          return {'invite': 'single_use'};
        }

        expect(r.method, 'PUT');
        decisions[name] = r.data['approved'];
        return (204, null);
      });
      final http = Dio()..httpClientAdapter = api;
      final beacon = Beacon(storage, saved(), dio: http);
      addTearDown(beacon.dispose);
      final room = BeaconRoom(http, origin, caps, {
        ...entry,
        'snapshot': snapshot(),
      });
      beacon.room = room;
      await tester.pumpWidget(panel(beacon));
      await tester.pumpAndSettle();
      expect(find.text('Approve'), findsNWidgets(2));
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(decisions, {'first': true, 'second': false});
      expect(find.text('No pending requests.'), findsOneWidget);
      for (final next in [true, false]) {
        await tester.tap(find.byType(ToggleSwitch));
        await tester.pumpAndSettle();
        expect(room.locked, next);
        expect(
          find.text(next ? 'Room locked' : 'Room unlocked'),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Approval required'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('One-time invitation only').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm change'));
      await tester.pumpAndSettle();
      expect(revisions, [42, 43, 44]);
      expect(find.text('Join requests'), findsNothing);
      final messenger = tester.binding.defaultBinaryMessenger;
      String? copied;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.text('Create and copy invitation link'));
      await tester.pumpAndSettle();
      expect(copied, '$origin/join/K7M3-X9PA#invite=single_use');
      expect(find.text('Copied'), findsOneWidget);
      expect(find.textContaining('single_use'), findsNothing);
      expect(room.canRemove('me'), isFalse);
      expect(room.canRemove('other'), isTrue);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('a host can remove another member with the room session', () async {
    final snapshot = {
      ...entry['snapshot'] as Json,
      'memberId': 'me',
      'members': [
        {'memberId': 'me', 'role': 'owner'},
        {'memberId': 'other', 'role': 'admin'},
      ],
      'permissions': ['member.remove'],
    };
    final api = StubHttpAdapter(
      (r) => r.method == 'DELETE' ? (204, null) : snapshot,
    );
    final room = BeaconRoom(Dio()..httpClientAdapter = api, origin, caps, {
      ...entry,
      'snapshot': snapshot,
    });
    addTearDown(room.dispose);
    await room.removeMember('other');
    expect(api.requests.first.method, 'DELETE');
    expect(api.requests.first.uri.path, '/api/v1/rooms/shared/members/other');
    expect(api.requests.first.headers['Authorization'], 'Bearer session');
    expect(api.requests.last.uri.path, endsWith('/snapshot'));
  });

  testWidgets(
    'narrow room management keeps device actions and copy feedback usable with large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(308, 640);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.35;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final api = StubHttpAdapter((_) => {});
      final http = Dio()..httpClientAdapter = api;
      final beacon = Beacon(storage, saved(), dio: http);
      addTearDown(beacon.dispose);
      final room = BeaconRoom(http, origin, caps, {
        ...entry,
        'snapshot': {
          ...entry['snapshot'] as Json,
          'media': null,
          'settings': {'joinPolicy': 'invite'},
          'memberId': 'me',
          'sourceSessionId': 'local',
          'members': [
            {'memberId': 'me', 'role': 'owner'},
            {'memberId': 'another', 'role': 'member'},
          ],
          'sessions': [
            {
              'memberId': 'another',
              'sessionId': 'guest',
              'online': true,
              'client': 'player',
            },
          ],
          'permissions': [
            'member.remove',
            'room.settings',
            'member.invite',
            'source.assign',
            'room.close',
          ],
        },
      });
      beacon.room = room;
      await tester.pumpWidget(panel(beacon));
      await tester.pumpAndSettle();
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.byIcon(FluentIcons.copy).first);
      await tester.pumpAndSettle();
      expect(find.text('Copied'), findsOneWidget);
      expect(find.byType(ProgressRing), findsNothing);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.text('Copied'), findsNothing);
      await tester.ensureVisible(find.text('Make lead player'));
      expect(find.text('Make lead player').hitTestable(), findsOneWidget);
      expect(find.byIcon(FluentIcons.remove), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('ordinary members cannot manage the room', (tester) async {
    final api = StubHttpAdapter((_) => {});
    final http = Dio()..httpClientAdapter = api;
    final beacon = Beacon(storage, saved(), dio: http);
    addTearDown(beacon.dispose);
    final room = BeaconRoom(http, origin, caps, {
      ...entry,
      'snapshot': {
        ...entry['snapshot'] as Json,
        'media': null,
        'settings': {'joinPolicy': 'invite'},
      },
    });
    beacon.room = room;
    await tester.pumpWidget(panel(beacon));
    await tester.pumpAndSettle();
    expect(find.text('Create and copy invitation link'), findsNothing);
    expect(find.byType(ToggleSwitch), findsNothing);
    for (final action in [
      room.createInvite,
      room.joinRequests,
      () => room.updateSettings(locked: true),
      () => room.decideJoin('test', approved: true),
    ]) {
      await expectLater(
        action(),
        throwsA(isA<BeaconError>().having((e) => e.code, 'code', 'forbidden')),
      );
    }
    expect(api.requests, isEmpty);
  });

  test('room passwords respect the server limit in UTF-8 bytes', () async {
    final api = StubHttpAdapter((_) => {});
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = api,
    );
    addTearDown(beacon.dispose);
    await expectLater(
      beacon.enter(password: '密' * 25),
      throwsA(
        isA<BeaconError>().having((e) => e.code, 'code', 'password_too_long'),
      ),
    );
    expect(api.requests, isEmpty);
  });

  final labels = lookupAppLocalizations(const Locale('en'));
  final invitation = find.widgetWithText(InfoLabel, labels.roomInvitationHint);

  testWidgets('home join tabs from invitation to password', (tester) async {
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = StubHttpAdapter((_) => {}),
    );
    await tester.pumpWidget(panel(beacon, compact: true));
    await tester.pumpAndSettle();
    final password = find.widgetWithText(InfoLabel, labels.roomPassword);
    FocusNode focus(Finder field) => tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .focusNode;

    final code = tester.getRect(invitation);
    expect(tester.getRect(password).top, code.bottom + SealSpace.md);
    final codeFocus = focus(invitation);
    await tester.enterText(invitation, '$origin/join/k7m3x9pa#invite=one_use');
    await tester.pumpAndSettle();
    expect(find.text('K7M3-X9PA'), findsOneWidget);
    final hint = tester.getRect(
      find.text('${labels.roomSingleInvite} · $origin'),
    );
    expect(hint.top, code.bottom + SealSpace.md);
    expect(tester.getRect(password).top, hint.bottom + SealSpace.md);
    expect(codeFocus.hasPrimaryFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focus(password).hasPrimaryFocus, isTrue);
    expect(WindowsIme.instance.imeEnabled, isFalse);
    await tester.pumpWidget(const SizedBox());
    beacon.dispose();
  });

  testWidgets('closing and reopening the panel preserves a pending request', (
    tester,
  ) async {
    final api = StubHttpAdapter(
      (r) => r.uri.path.endsWith('/time')
          ? {'t1': 1, 't2': 1}
          : (202, {'requestId': 'pending'}),
    );
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = api,
    );
    await tester.pumpWidget(panel(beacon));
    await tester.pumpAndSettle();
    final join = find.widgetWithText(FilledButton, 'Join room');
    expect(tester.widget<FilledButton>(join).onPressed, isNull);
    await tester.enterText(invitation, 'K7M3-X9PA');
    await tester.pump();
    expect(tester.widget<FilledButton>(join).onPressed, isNotNull);
    await tester.tap(join);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 5));
    expect(beacon.waiting, isTrue);
    await tester.pumpWidget(panel(beacon));
    await tester.pump();
    expect(find.textContaining('request number ending'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(seconds: 3));
    expect(beacon.busy, isFalse);
    expect(api.requests.map((r) => r.uri.path), [
      '/api/v1/join',
      '/api/v1/time',
    ]);
    await tester.pumpWidget(const SizedBox());
    beacon.dispose();
  });

  testWidgets('home starts with an empty room and offers three recent videos', (
    tester,
  ) async {
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = StubHttpAdapter((_) => {}),
    );
    const server = Server(
      id: 'home',
      name: 'Home',
      username: 'me',
      userId: 'user',
      routes: [ServerRoute(name: '', url: 'http://example.test')],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          beaconProvider.overrideWithValue(beacon),
          currentServerProvider.overrideWithValue(server),
          resumeProvider.overrideWith(
            (ref) => Stream.value([
              for (final id in ['One', 'Two', 'Three', 'Four'])
                BaseItem.fromJson({'Id': id, 'Name': id, 'Type': 'Movie'}),
            ]),
          ),
        ],
        child: const FluentApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: ScaffoldPage(
            content: Center(
              child: SizedBox(
                width: 320,
                child: SingleChildScrollView(child: BeaconPanel(compact: true)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Create room'), findsOneWidget);
    expect(find.text('Three'), findsOneWidget);
    expect(find.text('Four'), findsNothing);
    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    expect(find.text('Create Emby room and play'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    beacon.dispose();
  });

  testWidgets('creating a room starts empty by default', (tester) async {
    final poll = Completer<Object?>();
    final api = StubHttpAdapter((r) {
      if (r.uri.path.endsWith('/rooms')) {
        expect(r.data, {
          'client': 'player',
          'mode': 'emby',
          'bufferPolicy': 'independent',
        });
        return (
          201,
          {
            ...entry,
            'snapshot': {...entry['snapshot'] as Json, 'media': null},
          },
        );
      }
      if (r.uri.path.endsWith('/time')) return {'t1': 1, 't2': 1};
      return poll.future;
    });
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = api,
    );
    await tester.pumpWidget(panel(beacon));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(find.text('Start with an empty room'), findsOneWidget);
    await tester.tap(find.byKey(const Key('createRoom')));
    await tester.pumpAndSettle();
    expect(beacon.room, isNotNull);
    expect(beacon.room!.media, isNull);
    await tester.pumpWidget(const SizedBox());
    beacon.dispose();
    poll.complete({'events': []});
  });

  testWidgets(
    'switching to an invited instance needs confirmation and hides the secret',
    (tester) async {
      final api = StubHttpAdapter((_) => {});
      final beacon = Beacon(
        storage,
        saved(),
        dio: Dio()..httpClientAdapter = api,
      );
      addTearDown(beacon.dispose);
      await tester.pumpWidget(panel(beacon));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(PasswordImeScope),
          matching: find.byType(PasswordBox),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(PasswordBox));
      await tester.pump();
      expect(WindowsIme.instance.imeEnabled, isFalse);
      await tester.enterText(
        invitation,
        'https://next.test/join/K7M3X9PA#invite=one_use',
      );
      await tester.pumpAndSettle();
      for (final choice in ['Cancel', 'Sign out and switch']) {
        expect(beacon.signedIn, true);
        expect(find.text('Join room'), findsNothing);
        await tester.tap(find.text('Switch to the invited site'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          find.textContaining('one_use', findRichText: true),
          findsNothing,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(ContentDialog),
            matching: find.text(choice),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(beacon.signedIn, false);
      expect(find.text('https://next.test'), findsOneWidget);
      expect(find.text('K7M3-X9PA'), findsOneWidget);
      expect(find.text('native'), findsNothing);
      expect(api.requests.map((r) => r.uri.toString()), [
        '$origin/api/v1/time',
      ]);
    },
  );

  testWidgets(
    'quick sign-in uses the saved server and isolates invited sites',
    (tester) async {
      final api = StubHttpAdapter((r) {
        if (r.uri.path.endsWith('/openid-configuration')) return (503, {});
        expect(r.uri.path, '/api/v1/capabilities');
        return {
          ...caps,
          'publicUrl': r.uri.origin,
          'oidc': {
            ...caps['oidc'] as Json,
            if (r.uri.origin == origin) ...{
              'nativeClientId': 'player',
              'nativeRedirectUris': ['http://127.0.0.1:18122/callback'],
            },
          },
        };
      });
      final beacon = Beacon(storage, null, dio: Dio()..httpClientAdapter = api);
      addTearDown(beacon.dispose);
      await tester.pumpWidget(panel(beacon));
      await tester.pumpAndSettle();
      final fields = find.byType(EditableText);
      expect(fields, findsOneWidget);
      expect(find.text('https://beacon.cat.us.com'), findsOneWidget);
      expect(find.text('App ID'), findsNothing);
      await tester.tap(find.text('Sign in with browser'));
      await tester.pumpAndSettle();
      expect(api.requests.first.uri.origin, defaultBeaconService.origin);
      expect(api.requests.last.uri.path, endsWith('/openid-configuration'));
      await beacon.saveService(' https://custom.test/ ', 'custom-player');
      await tester.pumpAndSettle();
      expect(find.text('https://custom.test'), findsOneWidget);
      await tester.enterText(fields, 'K7M3-X9PA');
      await tester.tap(find.text('Sign in with browser'));
      await tester.pumpAndSettle();
      expect(api.requests[2].uri.origin, 'https://custom.test');
      expect(api.requests.last.uri.path, endsWith('/openid-configuration'));
      await tester.enterText(fields, '$origin/join/K7M3-X9PA');
      await tester.pumpAndSettle();
      expect(find.text('custom-player'), findsNothing);
      await tester.tap(find.text('Sign in with browser'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Check the sign-in site'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(ContentDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(beacon.signedIn, isFalse);
      expect(beacon.service, (
        origin: 'https://custom.test',
        appId: 'custom-player',
      ));
      expect(api.requests.last.uri.origin, origin);
    },
  );

  test(
    'Emby identity and version are checked again when opening, even after a successful preview',
    () async {
      final adapter = StubHttpAdapter((r) {
        if (r.path.contains('/System/')) return {'Id': 'native'};
        if (r.path.endsWith('/PlaybackInfo')) {
          return {
            'MediaSources': [
              {'Id': r.data['IsPlayback'] ? 'other' : 'original'},
            ],
          };
        }
        if (r.path.contains('/denied/')) return (403, {});
        return {'Id': 'e1', 'Type': 'Episode', 'Name': 'One'};
      });
      final first = stubClient(adapter, userId: 'denied');
      final second = stubClient(adapter, userId: 'allowed');
      await expectLater(
        nativeServerId(stubClient(StubHttpAdapter((_) => {})), null),
        throwsA(
          isA<BeaconError>().having((e) => e.code, 'code', 'missing_server'),
        ),
      );
      expect(await nativeServerId(second, null), 'native');
      expect(embyMedia('native', 'e1', 'original'), media);
      expect(embyMedia('native', 'e1', 'original', duration: 4.25), {
        ...media,
        'durationMs': 4250,
      });
      expect(
        () => embyMedia('native:allowed', 'e1', 'original'),
        throwsA(isA<BeaconError>()),
      );
      expect(
        () => roomItem({...media, 'itemId': '../other'}, 'native'),
        throwsA(isA<BeaconError>()),
      );
      await expectLater(
        matchEmby(first, 'native', media),
        throwsA(
          isA<EmbyApiException>().having((e) => e.statusCode, 'status', 403),
        ),
      );
      expect((await matchEmby(second, 'native', media)).id, 'original');
      final box = await Hive.openBox<Object?>(
        'party-version',
        bytes: Uint8List(0),
      );
      addTearDown(box.close);
      final room = BeaconRoom(
        Dio()..httpClientAdapter = StubHttpAdapter((_) => {}),
        origin,
        caps,
        entry,
      );
      addTearDown(room.dispose);
      final player = PlaybackSession(second, box);
      addTearDown(player.close);
      await player.openRoom(
        (room: room, serverId: 'native', revision: 2, shareEpoch: 0),
        'e1',
        const PlaybackSelection(sourceId: 'original'),
        0,
      );
      expect(
        player.error,
        isA<BeaconError>().having((e) => e.code, 'code', 'stale_media'),
      );
      expect(player.room, isNull);
      await player.openRoom(
        (room: room, serverId: 'native', revision: 2, shareEpoch: null),
        'e1',
        const PlaybackSelection(sourceId: 'original'),
        0,
      );
      expect(player.source, isNull);
      expect((player.error as VersionMissing).versions.single.id, 'other');
      final previousLoads = adapter.requests.length;
      room.recovering = true;
      player.chooseAlternative(
        (player.error as VersionMissing).versions.single,
      );
      await Future<void>.delayed(Duration.zero);
      expect(adapter.requests, hasLength(previousLoads));
      room.recovering = false;
      expect(player.canChangeMedia, false);
      expect(player.canSeek, false);
      expect(player.canPause, true);
      expect(adapter.requests.any((r) => r.path.contains('Playing')), false);
    },
  );

  testWidgets('diagnostic export saves exactly the confirmed snapshot', (
    tester,
  ) async {
    const selector = MethodChannel('plugins.flutter.io/file_selector');
    final messenger = tester.binding.defaultBinaryMessenger;
    final folder = Directory.systemTemp.createTempSync('seal-diagnostics-');
    final file = File('${folder.path}/diagnostics.json');
    addTearDown(() => folder.deleteSync(recursive: true));
    var dialogs = 0;
    messenger.setMockMethodCallHandler(selector, (call) async {
      dialogs++;
      expect(call.method, 'getSavePath');
      expect(call.arguments['suggestedName'], 'sealbeacon-diagnostics.json');
      return file.path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(selector, null));
    final poll = Completer<Object?>();
    final api = StubHttpAdapter((r) {
      if (r.uri.path.endsWith('/time')) return {'t1': 1, 't2': 1};
      return poll.future;
    });
    final beacon = Beacon(
      storage,
      jsonEncode({
        ...jsonDecode(saved()) as Json,
        'room': {
          ...entry,
          'snapshot': {
            ...entry['snapshot'] as Json,
            'media': null,
            'sessions': [
              ...(entry['snapshot'] as Json)['sessions'] as List,
              {'sessionId': 'local', 'online': true, 'client': 'player'},
            ],
          },
        },
      }),
      dio: Dio()..httpClientAdapter = api,
    );
    await tester.pumpWidget(panel(beacon));
    await tester.pumpAndSettle();
    expect(find.textContaining('HTTP').hitTestable(), findsNothing);
    expect(find.textContaining('WebSocket').hitTestable(), findsNothing);
    expect(find.textContaining('This device #loca'), findsOneWidget);
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.byIcon(FluentIcons.copy));
    await tester.pumpAndSettle();
    expect(copied, beacon.room!.code);
    expect(find.text('Copied'), findsOneWidget);
    final context = tester.element(find.byType(BeaconPanel));
    expect(
      roomPlaybackMessage(
        context,
        EmbyApiException('internal', statusCode: 404),
      ),
      contains('Try another account'),
    );
    expect(
      roomPlaybackMessage(
        context,
        EmbyApiException('internal', statusCode: 502),
      ),
      contains('switch routes'),
    );
    await tester.ensureVisible(find.text('Connection diagnostics'));
    await tester.tap(find.text('Connection diagnostics'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Connection: Periodic updates'));
    expect(
      find.text('Connection: Periodic updates').hitTestable(),
      findsOneWidget,
    );
    for (final choice in ['Cancel', 'Save diagnostics']) {
      await tester.ensureVisible(find.text('Export diagnostics'));
      await tester.tap(find.text('Export diagnostics'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final preview = tester.widget<SelectableText>(
        find.descendant(
          of: find.byType(ContentDialog),
          matching: find.byType(SelectableText),
        ),
      );
      expect(jsonDecode(preview.data!), beacon.room!.diagnostics);
      expect(dialogs, 0);
      beacon.room!.corrections++;
      await tester.tap(find.text(choice));
      await tester.pump();
      if (choice == 'Save diagnostics') {
        for (
          var i = 0;
          i < 100 && find.text('Diagnostics saved').evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(dialogs, 1);
        expect(find.text('Diagnostics saved'), findsOneWidget);
        expect(file.readAsStringSync(), preview.data);
      }
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
    beacon.dispose();
    poll.complete({'events': []});
  });

  const downloadServer = Server(
    id: 'account',
    nativeId: 'native',
    name: 'Server',
    username: 'Alice',
    userId: 'alice',
    routes: [ServerRoute(name: '', url: 'http://library.test')],
  );
  Future<OfflineRecord> seedDownload(
    Directory root,
    Box<Object?> box,
    String version,
  ) async {
    await box.put('servers', jsonEncode([downloadServer.toJson()]));
    final copy = OfflineRecord.create(
      root: root.path,
      serverId: downloadServer.id,
      nativeId: downloadServer.nativeId,
      serverName: downloadServer.name,
      item: BaseItem(
        id: 'e1',
        name: 'One',
        type: 'Episode',
        seriesName: 'Rain',
        indexNumber: 1,
      ),
      source: MediaSourceInfo(
        id: version,
        name: version,
        runTimeTicks: 600000000,
      ),
    ).copyWith(status: DownloadStatus.completed);
    await copy.save();
    await copy.movie.writeAsBytes([1]);
    await box.put(copy.key, jsonEncode(copy.toJson(index: true)));
    return copy;
  }

  test(
    'a room change offers other downloads before opening a new stream',
    () async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>('room-change', path: root.path);
      final copy = await seedDownload(root, box, 'alternate');
      final container = ProviderContainer(
        overrides: [stateBoxProvider.overrideWithValue(box)],
      );
      final previous = Completer<Object?>();
      final started = Completer<void>();
      final api = StubHttpAdapter((r) {
        if (r.path.endsWith('/e0')) {
          started.complete();
          return previous.future;
        }
        return (403, {});
      });
      final room = BeaconRoom(
        Dio()
          ..httpClientAdapter = StubHttpAdapter(
            (r) => r.path.endsWith('/snapshot') ? entry['snapshot'] : {},
          ),
        origin,
        caps,
        {
          ...entry,
          'snapshot': {
            ...entry['snapshot'] as Json,
            'media': {...media, 'itemId': 'e0'},
            'mediaRevision': 1,
          },
        },
      );
      final player = PlaybackSession(
        stubClient(api, userId: downloadServer.userId),
        box,
        accountId: downloadServer.id,
        downloads: container.read(offlineProvider.notifier),
      );
      addTearDown(() async {
        await player.close();
        room.dispose();
        container.dispose();
        await box.close();
        await root.delete(recursive: true);
      });
      final opening = player.openRoom(
        (room: room, serverId: 'native', revision: 1, shareEpoch: null),
        'e0',
        const PlaybackSelection(sourceId: 'original'),
        0,
      );
      await started.future;
      final offered = Completer<void>();
      final denied = Completer<void>();
      player.addListener(() {
        if (player.error is VersionMissing && !offered.isCompleted) {
          offered.complete();
        }
        if (player.error is EmbyApiException && !denied.isCompleted) {
          denied.complete();
        }
      });
      await room.refresh();
      await offered.future.timeout(const Duration(seconds: 3));
      previous.complete({'Id': 'e0', 'Name': 'Zero'});
      await opening;
      expect((player.error as VersionMissing).downloads.single.id, copy.id);
      expect(api.requests, hasLength(1));
      player.chooseAlternative(null);
      await denied.future.timeout(const Duration(seconds: 3));
      expect(api.requests.last.path, '/Users/alice/Items/e1');
    },
  );

  testWidgets('download selection, keyboard focus and local match at 2x DPI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final beacon = Beacon(
      storage,
      saved(),
      dio: Dio()..httpClientAdapter = StubHttpAdapter((_) => caps),
    );
    final api = StubHttpAdapter(
      (r) => r.path.endsWith('/PlaybackInfo')
          ? {
              'MediaSources': [
                {'Id': 'original'},
              ],
            }
          : {'Id': 'e1', 'Name': 'One'},
    );
    late OfflineRecord copy;
    late ProviderContainer container;
    await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>(
        'room-downloads',
        path: root.path,
      );
      for (final version in ['other', 'original']) {
        copy = await seedDownload(root, box, version);
      }
      container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          beaconProvider.overrideWithValue(beacon),
          accountClientProvider.overrideWith(
            (_, _) => stubClient(api, userId: downloadServer.userId),
          ),
        ],
      );
      await container.read(offlineProvider.notifier).ready;
      addTearDown(() async {
        beacon.dispose();
        container.dispose();
        await box.close();
        await root.delete(recursive: true);
      });
    });
    String? opened;
    Uri? online;
    RoomLaunch? launch;
    late Completer<VoidCallback> navigate;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => ScaffoldPage(
            content: SingleChildScrollView(
              child: BeaconPanel(
                download: copy,
                onNavigate: (action) => navigate.complete(action),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/play/:id',
          builder: (_, state) {
            online = state.uri;
            return const Text('Streaming');
          },
        ),
        GoRoute(
          path: '/play/offline/:id',
          builder: (_, state) {
            opened = state.pathParameters['id'];
            launch = state.extra as RoomLaunch;
            return const Text('Playing');
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: FluentApp.router(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('createRoom')), findsOneWidget);
    expect(
      tester
          .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
          .groupValue,
      'e1',
    );
    final room = BeaconRoom(Dio(), origin, caps, {
      ...entry,
      'snapshot': {
        ...entry['snapshot'] as Json,
        'media': {...media, 'durationMs': 60000},
      },
    });
    beacon.room = room;
    await beacon.saveService(origin, 'native');
    await tester.pumpAndSettle();
    expect(find.text('Play in sync'), findsOneWidget);
    expect(
      find.text('Ask the host for permission to do this.'),
      findsOneWidget,
    );
    expect(find.textContaining('Downloaded · original'), findsOneWidget);
    await tester.tap(find.text('Other versions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Downloaded · other'), findsOneWidget);
    expect(find.text('Stream online'), findsOneWidget);
    expect(find.textContaining('Playback may drift'), findsOneWidget);
    expect(api.requests, isEmpty);
    navigate = Completer<VoidCallback>();
    await tester.ensureVisible(find.text('Stream online'));
    await tester.tap(find.text('Stream online'));
    await tester.pumpAndSettle();
    expect(navigate.isCompleted, isTrue);
    (await navigate.future)();
    await tester.pumpAndSettle();
    expect(online?.path, '/play/e1');
    expect(online?.queryParameters['source'], 'original');
    expect(api.requests.first.path, '/Users/alice/Items/e1');
    expect(api.requests.last.path, endsWith('/PlaybackInfo'));
    final requests = api.requests.length;
    router.pop();
    await tester.pumpAndSettle();
    final sync = find.widgetWithText(FilledButton, 'Play in sync');
    await tester.ensureVisible(sync);
    final button = tester.widget<FilledButton>(sync);
    bool focused() =>
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<FilledButton>() ==
        button;
    for (var i = 0; i < 16 && !focused(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(focused(), isTrue);
    final go = await tester.runAsync(() {
      navigate = Completer<VoidCallback>();
      button.onPressed!();
      return navigate.future.timeout(const Duration(seconds: 3));
    });
    go!();
    await tester.pumpAndSettle();
    expect(opened, copy.id);
    expect(launch?.room, same(room));
    expect(launch?.serverId, 'native');
    expect(launch?.revision, 2);
    expect(api.requests, hasLength(requests));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a missing version waits for an explicit choice on the selected Emby account',
    (tester) async {
      final poll = Completer<Object?>();
      final beacon = Beacon(
        storage,
        saved(),
        dio: Dio()
          ..httpClientAdapter = StubHttpAdapter((r) {
            if (r.uri.path.endsWith('/time')) return {'t1': 1, 't2': 1};
            if (r.uri.path.endsWith('/join')) return (201, entry);
            if (r.method == 'GET') return poll.future;
            return {'seq': 11};
          }),
      );
      final joining = beacon.enter(
        invitation: parseInvitation('K7M3X9PA', origin),
      );
      await tester.pump(const Duration(milliseconds: 5));
      await joining;
      final servers = [
        for (final id in ['legacy', 'a', 'b'])
          Server(
            id: id,
            name: 'Shared',
            username: id,
            userId: id,
            nativeId: id == 'legacy' ? null : 'native',
            routes: const [
              ServerRoute(name: 'Primary', url: 'https://library.test'),
              ServerRoute(name: 'Backup', url: 'https://backup.test'),
            ],
          ),
      ];
      final api = StubHttpAdapter(
        (r) => r.path.endsWith('/PlaybackInfo')
            ? {
                'MediaSources': [
                  {'Id': 'other', 'Name': 'Version B'},
                ],
              }
            : {'Id': 'e1', 'Name': 'Episode'},
      );
      Uri? opened;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const ScaffoldPage(
              content: SingleChildScrollView(child: BeaconPanel()),
            ),
          ),
          GoRoute(
            path: '/play/:id',
            builder: (_, state) {
              opened = state.uri;
              return const Text('OK');
            },
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            beaconProvider.overrideWithValue(beacon),
            visibleServersProvider.overrideWithValue(servers),
            roomDownloadsProvider.overrideWithValue(const []),
            accountClientProvider.overrideWith(
              (_, id) => stubClient(api, userId: id),
            ),
          ],
          child: FluentApp.router(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Route · Primary'), findsOneWidget);
      for (final label in [
        'Shared · a',
        'Shared · b',
        'Match and play',
        'Version B',
      ]) {
        expect(opened, isNull);
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }
      expect(opened?.queryParameters, {
        'account': 'b',
        'source': 'other',
        'start': '0',
      });
      expect(api.requests.first.path, '/Users/b/Items/e1');
      await tester.pumpWidget(const SizedBox());
      beacon.dispose();
      poll.complete({'events': []});
      router.dispose();
    },
  );
}
