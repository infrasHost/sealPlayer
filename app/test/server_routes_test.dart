import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/server_profile.dart';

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
}
