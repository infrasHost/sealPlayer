import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/profile_store.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/emby/emby_auth.dart';
import 'package:sealplayer/emby/emby_client.dart';
import 'package:sealplayer/player/playback_service.dart';
import 'package:sealplayer/player/player_launcher.dart';

void main() {
  const profile = ServerProfile(
    id: 'srv',
    displayName: 'Home',
    serverUrl: 'http://main.example',
    username: 'me',
    userId: 'u',
    routes: [
      ServerRoute(id: 'lan', name: 'LAN', url: 'http://10.0.0.2:8096'),
      ServerRoute(id: 'relay', name: '', url: 'https://relay.example'),
    ],
  );

  test('routes survive the profile json round trip, main route first', () {
    final restored = ServerProfile.fromJson(profile.toJson());
    expect(restored.routes.map((r) => r.id), ['lan', 'relay']);
    expect(restored.allRoutes.first.id, ServerRoute.mainId);
    expect(restored.allRoutes.first.url, 'http://main.example');
    expect(restored.routeById('relay')?.url, 'https://relay.example');
    expect(restored.routeById('nope'), isNull);
    // Older profiles without routes still load.
    final legacy = ServerProfile.fromJson(profile.toJson()..remove('routes'));
    expect(legacy.routes, isEmpty);
    expect(legacy.allRoutes, hasLength(1));
  });

  test('startup picks the first reachable route in order', () async {
    final probed = <String>[];
    final state = AppState.test()
      ..routeProbe = (client) async {
        probed.add(client.serverUrl);
        if (client.serverUrl == 'http://main.example') {
          throw DioException(
            requestOptions: RequestOptions(),
            type: DioExceptionType.connectionError,
          );
        }
        return true;
      };
    final route = await state.selectRoute(profile);
    expect(route.id, 'lan');
    expect(probed, ['http://main.example', 'http://10.0.0.2:8096']);
  });

  test('all routes down keeps the main address', () async {
    final state = AppState.test()..routeProbe = (_) async => false;
    expect((await state.selectRoute(profile)).id, ServerRoute.mainId);
  });

  test('a profile without extra routes is not probed', () async {
    var probes = 0;
    final state = AppState.test()
      ..routeProbe = (_) async {
        probes++;
        return true;
      };
    final route = await state.selectRoute(profile.copyWith(routes: const []));
    expect(route.id, ServerRoute.mainId);
    expect(probes, 0);
  });

  group('route / network switches keep the running playback', () {
    late Directory directory;
    late Box<dynamic> stateBox;
    late Box<dynamic> cacheBox;
    late ProfileStore store;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('seal_routes_test_');
      Hive.init(directory.path);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      stateBox = await Hive.openBox<dynamic>('state_$suffix');
      cacheBox = await Hive.openBox<dynamic>('cache_$suffix');
      final tokens = _MemoryTokenStore();
      tokens.values[profile.tokenKey] = 'tok';
      store = ProfileStore.forTesting(
        state: stateBox,
        cache: cacheBox,
        tokenStore: tokens,
      );
    });

    tearDown(() async {
      await stateBox.close();
      await cacheBox.close();
      await directory.delete(recursive: true);
    });

    (AppState, ServerSession) makeState() {
      final existing = EmbyClient(
        serverUrl: 'http://main.example',
        credentials: const EmbyCredentials(deviceId: 'd')
            .copyWith(userId: 'u', token: 'tok'),
      );
      final playback = PlaybackService(
        client: existing,
        launcher: PlayerLauncher(executablePath: 'unused.exe'),
      );
      final session = ServerSession(
        profile: profile,
        status: ServerSessionStatus.online,
        client: existing,
        playback: playback,
      );
      return (AppState.test(store: store, sessions: [session]), session);
    }

    test('switchRoute retargets instead of rebuilding the playback', () async {
      final (state, session) = makeState();
      final oldClient = session.client;
      final playback = session.playback;

      await state.switchRoute(profile.id, 'lan');
      expect(session.client, isNot(same(oldClient)));
      expect(session.client!.serverUrl, 'http://10.0.0.2:8096');
      expect(session.playback, same(playback));

      await state.switchRoute(profile.id, 'relay');
      expect(session.playback, same(playback));
      expect(session.client!.serverUrl, 'https://relay.example');
    });

    test('network changes retarget instead of rebuilding the playback',
        () async {
      final (state, session) = makeState();
      final oldClient = session.client;
      final playback = session.playback;

      await state.updatePreferences(state.preferences.copyWith(
        network: const NetworkPreferences(httpProxy: 'http://127.0.0.1:8080'),
      ));
      expect(session.client, isNot(same(oldClient)));
      expect(session.playback, same(playback));
    });
  });
}

class _MemoryTokenStore implements TokenStore {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}
