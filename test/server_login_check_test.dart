import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/watch_history.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/features/backup/backup.dart';

void main() {
  test('startup distinguishes absent servers from malformed local records', () {
    expect(decodeSavedServers(null), isEmpty);
    expect(decodeSavedServers('[]'), isEmpty);
    for (final invalid in [42, '{', '[{"id":"s","routes":[]}]']) {
      expect(() => decodeSavedServers(invalid), throwsFormatException);
    }
  });

  test(
    'testing a login checks the selected identity without saving it',
    () async {
      const saved = Server(
        id: 'home:user',
        name: 'Home',
        username: 'alex',
        userId: 'user',
        routes: [ServerRoute(name: '', url: 'http://home.test/emby')],
      );
      FlutterSecureStorage.setMockInitialValues({});
      final box = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
      addTearDown(box.close);
      await box.putAll({
        'currentServer': saved.id,
        '${watchHistoryPrefix(saved.id)}movie': 'local-history',
      });
      final root = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          deviceIdProvider.overrideWithValue('fixture'),
        ],
      );
      addTearDown(root.dispose);
      final store = root.read(serversProvider.notifier);
      await store.put(saved);
      await root.read(tokensProvider.notifier).put(saved.id, 'stored-fixture');
      final before = box.toMap();
      final storage = root.read(secureStorageProvider);
      final secrets = Map.of(await storage.readAll());

      final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => listener.close(force: true));
      publishCore('seal:fixture@127.0.0.1:${listener.port}');
      addTearDown(() => publishCore(null));
      final attempts = <Object?>[];
      final validated = <String>[];
      final oldTokenRequests = <String>[];
      listener.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        final response = request.response;
        response.headers.contentType = ContentType.json;
        if (request.headers.toString().contains('stored-fixture')) {
          oldTokenRequests.add('${request.method} ${request.uri}');
        }
        if (request.uri.path.endsWith('/Users/AuthenticateByName')) {
          final data = jsonDecode(body);
          attempts.add([request.method, request.uri.toString(), data]);
          if (data['Pw'] == 'wrong') response.statusCode = 401;
          response.write(
            jsonEncode({
              'User': {'Id': 'user', 'Name': data['Username']},
              'ServerId': request.uri.host.split('.').first,
              'AccessToken': 'temporary-fixture',
            }),
          );
        } else if (request.uri.path.endsWith('/Users/user')) {
          validated.add(request.headers.value('X-Emby-Token') ?? '');
          response.write(jsonEncode({'Id': 'user', 'Name': saved.username}));
        } else {
          response.write(jsonEncode({'Id': request.uri.host.split('.').first}));
        }
        await response.close();
      });

      Future<Server> checkEdit(String url, String password) => store.login(
        url,
        saved.username,
        password,
        editing: saved,
        testOnly: true,
      );
      await store.login('http://new.test', 'guest', 'supplied', testOnly: true);
      await checkEdit(saved.url, '');
      expect(await checkEdit('${saved.url}///', ''), same(saved));
      await checkEdit(saved.url, 'updated');
      await checkEdit('http://home.test/other', '');
      await expectLater(
        checkEdit('http://new.test', 'wrong'),
        throwsA(
          isA<EmbyApiException>().having(
            (error) => error.statusCode,
            'status',
            401,
          ),
        ),
      );
      expect(validated, ['stored-fixture', 'stored-fixture']);
      expect(oldTokenRequests, [
        'GET ${saved.url}/Users/user',
        'GET ${saved.url}/Users/user',
      ]);
      List<Object> post(String url, String user, String password) => [
        'POST',
        '$url/Users/AuthenticateByName',
        {'Username': user, 'Pw': password},
      ];
      expect(attempts, [
        post('http://new.test', 'guest', 'supplied'),
        post(saved.url, saved.username, 'updated'),
        post('http://home.test/other', saved.username, ''),
        post('http://new.test', saved.username, 'wrong'),
      ]);
      expect(root.read(currentServerProvider), same(saved));
      expect(root.read(serversProvider), [saved]);
      expect(root.read(tokensProvider), {saved.id: 'stored-fixture'});
      expect(box.toMap(), before);
      expect(await storage.readAll(), secrets);
    },
  );

  test(
    'reauthentication updates only the verified account credentials',
    () async {
      const saved = Server(
        id: 'home:user',
        name: 'Home',
        alias: 'Library',
        note: 'Personal',
        username: 'alex',
        userId: 'user',
        route: 1,
        routes: [
          ServerRoute(name: 'local', url: 'http://local.test'),
          ServerRoute(name: 'public', url: 'http://home.test/emby'),
        ],
      );
      const other = Server(
        id: 'home:other',
        name: 'Home',
        username: 'other',
        userId: 'other',
        routes: [ServerRoute(name: '', url: 'http://home.test/emby')],
      );
      FlutterSecureStorage.setMockInitialValues({});
      final box = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
      addTearDown(box.close);
      await box.putAll({
        'currentServer': other.id,
        '${watchHistoryPrefix(saved.id)}movie': 'local-history',
      });
      final root = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          deviceIdProvider.overrideWithValue('fixture'),
        ],
      );
      addTearDown(root.dispose);
      final store = root.read(serversProvider.notifier);
      await store.put(other);
      await store.put(saved);
      await root.read(tokensProvider.notifier).put(other.id, 'other-fixture');
      await root.read(tokensProvider.notifier).put(saved.id, 'expired-fixture');
      final before = box.toMap();
      final storage = root.read(secureStorageProvider);
      final secrets = Map.of(await storage.readAll());

      final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => listener.close(force: true));
      publishCore('seal:fixture@127.0.0.1:${listener.port}');
      addTearDown(() => publishCore(null));
      final waiting = Completer<void>();
      final release = Completer<void>();
      final requests = <String>[];
      listener.listen((request) async {
        requests.add('${request.method} ${request.uri}');
        final response = request.response;
        response.headers.contentType = ContentType.json;
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        expect(body['Username'], saved.username);
        expect(request.headers.value('X-Emby-Token'), isNull);
        expect(request.headers.toString(), isNot(contains('expired-fixture')));
        final password = body['Pw'];
        if (password == 'wait') {
          waiting.complete();
          await release.future;
        }
        if (password == 'wrong') response.statusCode = 401;
        response.write(
          jsonEncode({
            'User': {'Id': password == 'changed-user' ? 'new' : 'user'},
            'ServerId': password == 'changed-server' ? 'different' : 'home',
            'AccessToken': password == 'empty-token' ? '' : 'fresh-fixture',
          }),
        );
        await response.close();
      });

      for (final password in ['wrong', 'empty-token']) {
        await expectLater(
          store.reauthenticate(saved, password),
          throwsA(isA<EmbyApiException>()),
        );
      }
      for (final password in ['changed-user', 'changed-server']) {
        await expectLater(
          store.reauthenticate(saved, password),
          throwsA(isA<ServerEditConflict>()),
        );
      }
      expect(box.toMap(), before);
      expect(await storage.readAll(), secrets);
      expect(root.read(tokensProvider)[saved.id], 'expired-fixture');

      await store.reauthenticate(saved, '');
      expect(root.read(serversProvider), [other, saved]);
      expect(root.read(currentServerProvider), same(other));
      expect(box.toMap(), before);
      expect(root.read(tokensProvider), {
        other.id: 'other-fixture',
        saved.id: 'fresh-fixture',
      });
      expect(await storage.readAll(), {
        ...secrets,
        'token.${saved.id}': 'fresh-fixture',
        'password.${saved.id}': '',
      });

      final client = root.listen(accountClientProvider(saved.id), (_, _) {});
      final defaultClient = root.listen(
        accountClientProvider(other.id),
        (_, _) {},
      );
      final previous = client.read();
      final unaffected = defaultClient.read();
      await store.reauthenticate(saved, '');
      expect(client.read(), isNot(same(previous)));
      expect(defaultClient.read(), same(unaffected));

      await root.read(tokensProvider.notifier).remove(saved.id);
      final pending = store.reauthenticate(saved, 'wait');
      await waiting.future;
      await store.put(saved.copyWith(isPrivate: true));
      release.complete();
      await expectLater(pending, throwsA(isA<ServerEditConflict>()));
      await expectLater(
        store.reauthenticate(saved, ''),
        throwsA(isA<ServerEditConflict>()),
      );
      expect(root.read(tokensProvider), {other.id: 'other-fixture'});
      expect(await storage.read(key: 'token.${saved.id}'), isNull);
      expect(
        requests,
        List.filled(7, 'POST ${saved.url}/Users/AuthenticateByName'),
      );
    },
  );

  group('account routes', () {
    const saved = Server(
      id: 'home:user',
      name: 'Home',
      username: 'alex',
      userId: 'user',
      route: 1,
      routeOverride: NetworkRoute.subscription,
      proxyPrivate: true,
      routes: [
        ServerRoute(name: 'A', url: 'http://alternate.test/emby'),
        ServerRoute(name: 'B', url: 'http://home.test'),
      ],
    );
    const added = ServerRoute(name: 'C', url: 'http://new.test:8096/media');
    const passwordKey = 'password.home:user';
    const storage = FlutterSecureStorage();
    late ProviderContainer root;
    late ServersNotifier store;
    late List<HttpRequest> requests;
    late List<Object?> logins;
    late String publicId, loginId, userId;
    late int tokenStatus;
    Future<void> Function()? onProbe;

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues({});
      final state = await Hive.openBox<Object?>('routes', bytes: Uint8List(0));
      addTearDown(state.close);
      root = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          deviceIdProvider.overrideWithValue('fixture'),
        ],
      );
      addTearDown(root.dispose);
      store = root.read(serversProvider.notifier);
      await store.put(saved);
      await root.read(tokensProvider.notifier).put(saved.id, 'fixture-token');
      requests = [];
      logins = [];
      publicId = loginId = 'home';
      userId = 'user';
      tokenStatus = 200;
      onProbe = null;
      final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => listener.close(force: true));
      publishCore('seal:fixture@127.0.0.1:${listener.port}');
      addTearDown(() => publishCore(null));
      listener.listen((request) async {
        requests.add(request);
        final body = await utf8.decoder.bind(request).join();
        final response = request.response;
        response.headers.contentType = ContentType.json;
        final path = request.uri.path;
        if (path == '/redirect/System/Info/Public') {
          response.statusCode = HttpStatus.found;
          response.headers.set(
            HttpHeaders.locationHeader,
            '/System/Info/Public',
          );
        } else if (path.endsWith('/System/Info/Public')) {
          await onProbe?.call();
          response.write(jsonEncode({'Id': publicId, 'ServerName': 'Home'}));
        } else if (path.endsWith('/Users/user')) {
          response.statusCode = tokenStatus;
          response.write(jsonEncode({'Id': userId, 'ServerId': loginId}));
        } else if (path.endsWith('/Users/AuthenticateByName')) {
          logins.add(jsonDecode(body));
          response.write(
            jsonEncode({
              'User': {'Id': userId, 'Name': 'alex'},
              'ServerId': loginId,
              'AccessToken': 'updated-token',
            }),
          );
        } else {
          response.statusCode = 404;
        }
        await response.close();
      });
    });

    test(
      'rename is local, testing a saved slot uses its token, edits keep the selection',
      () async {
        const rename = ServerRoute(
          name: 'LAN',
          url: 'http://ALTERNATE.test/emby/',
        );
        final renamed = await store.saveRoute(
          saved,
          rename,
          routeIndex: 0,
          originalRoute: saved.routes.first,
        );
        expect(requests, isEmpty);
        expect(renamed.route, 1);
        expect(renamed.routes.first.name, 'LAN');
        await store.saveRoute(
          renamed,
          rename,
          routeIndex: 0,
          originalRoute: renamed.routes.first,
          testOnly: true,
        );
        expect(
          requests.single.uri.toString(),
          'http://alternate.test/emby/Users/user',
        );
        expect(requests.single.headers.value('X-Emby-Token'), 'fixture-token');
        for (final invalid in [
          () => store.saveRoute(
            renamed,
            saved.currentRoute,
            routeIndex: 0,
            originalRoute: renamed.routes.first,
          ),
          () => store.saveRoute(
            renamed,
            added,
            routeIndex: 0,
            originalRoute: saved.routes.first,
          ),
          () => store.saveRoute(
            renamed,
            added,
            routeIndex: 2,
            originalRoute: renamed.routes.first,
          ),
          () => store.saveRoute(saved, added),
        ]) {
          await expectLater(invalid(), throwsA(isA<ServerEditConflict>()));
        }
        expect(requests, hasLength(1));
        final changed = await store.saveRoute(
          renamed,
          added,
          routeIndex: 0,
          originalRoute: renamed.routes.first,
        );
        expect(changed.routes.map((r) => r.url), [added.url, saved.url]);
        expect(changed.currentRoute, same(saved.currentRoute));
        expect(requests.last.headers.value('X-Emby-Token'), 'fixture-token');
        expect(logins, isEmpty);
        expect(await storage.read(key: passwordKey), isNull);
      },
    );

    test(
      'probe and identity checks use the account exit with no credentials',
      () async {
        await storage.write(key: passwordKey, value: 'cached');
        expect(await store.probeRoute(saved, added), isNonNegative);
        for (final wrong in ['', 'other']) {
          publicId = wrong;
          await expectLater(
            store.saveRoute(saved, added),
            throwsA(isA<ServerEditConflict>()),
          );
        }
        expect(requests, hasLength(3));
        final exit = base64Encode(
          utf8.encode('${embyUser(saved.routeOverride, true)}:fixture'),
        );
        for (final request in requests) {
          expect(request.uri.toString(), '${added.url}/System/Info/Public');
          expect(request.headers.value('proxy-authorization'), 'Basic $exit');
          expect(request.headers.value('X-Emby-Token'), isNull);
          expect(request.headers.value('X-Emby-Authorization'), isNull);
        }
        publicId = 'home';
        userId = 'wrong';
        await expectLater(
          store.saveRoute(saved, added),
          throwsA(isA<ServerEditConflict>()),
        );
        expect(logins, isEmpty);
        tokenStatus = 401;
        await expectLater(
          store.saveRoute(saved, added),
          throwsA(isA<ServerEditConflict>()),
        );
        userId = 'user';
        loginId = 'other';
        await expectLater(
          store.saveRoute(saved, added),
          throwsA(isA<ServerEditConflict>()),
        );
        expect(root.read(serversProvider).single, same(saved));
        expect(root.read(tokensProvider)[saved.id], 'fixture-token');
      },
    );

    test('a redirect cannot establish the identity of a new route', () async {
      const redirect = ServerRoute(name: '', url: 'http://new.test/redirect');
      await expectLater(
        store.saveRoute(saved, redirect),
        throwsA(isA<EmbyApiException>()),
      );
      expect(requests.single.uri.path, '/redirect/System/Info/Public');
      expect(requests.single.headers.value('X-Emby-Token'), isNull);
      expect(root.read(serversProvider).single, same(saved));
    });

    test(
      'legacy accounts ask once, including for an explicit empty password',
      () async {
        tokenStatus = 503;
        await expectLater(
          store.saveRoute(saved, added),
          throwsA(isA<EmbyApiException>()),
        );
        tokenStatus = 401;
        await expectLater(
          store.saveRoute(saved, added),
          throwsA(isA<RoutePasswordRequired>()),
        );
        expect(logins, isEmpty);
        await store.saveRoute(saved, added, password: '', testOnly: true);
        expect(root.read(serversProvider).single, same(saved));
        expect(root.read(tokensProvider)[saved.id], 'fixture-token');
        expect(await storage.read(key: passwordKey), isNull);
        final updated = await store.saveRoute(saved, added, password: '');
        expect(updated.route, 1);
        expect(await storage.read(key: passwordKey), '');
        expect(root.read(tokensProvider)[saved.id], 'updated-token');
        await store.saveRoute(
          updated,
          const ServerRoute(name: '', url: 'http://home.test/extra'),
        );
        expect(logins, List.filled(3, {'Username': 'alex', 'Pw': ''}));
        expect(requests.last.headers.value('X-Emby-Token'), isNull);
      },
    );

    test(
      'Emby-only sign-ins cache passwords locally and remove them with the account',
      () async {
        final first = await store.login(saved.url, saved.username, 'first');
        expect(await storage.read(key: passwordKey), 'first');
        final edited = await store.login(
          first.url,
          first.username,
          'edited-password',
          editing: first,
        );
        expect(await storage.read(key: passwordKey), 'edited-password');
        final offline = edited.copyWith(alias: 'Studio', note: 'offline');
        await store.saveSettings(edited, offline);
        tokenStatus = 401;
        await store.saveRoute(offline, added);
        expect(logins.last, {'Username': 'alex', 'Pw': 'edited-password'});
        final state = root.read(stateBoxProvider);
        expect(state.get('servers'), isNot(contains('edited-password')));
        final backup = collectBackup(state, await storage.readAll());
        expect(jsonEncode(backup), isNot(contains('edited-password')));
        expect(jsonEncode(backup), isNot(contains(passwordKey)));
        await store.remove(saved.id);
        expect(await storage.read(key: passwordKey), isNull);
      },
    );

    test(
      'profile changes during the public probe cancel credential reuse',
      () async {
        final moved = saved.copyWith(route: 0);
        onProbe = () => store.put(moved);
        await expectLater(
          store.saveRoute(saved, added),
          throwsA(isA<ServerEditConflict>()),
        );
        expect(requests.single.uri.path, endsWith('/System/Info/Public'));
        expect(root.read(serversProvider).single, same(moved));
      },
    );
  });

  test('cache-only artwork still permits public downloads', () async {
    final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => listener.close(force: true));
    publishCore('seal:fixture@127.0.0.1:${listener.port}');
    addTearDown(() => publishCore(null));
    final requests = <String>[];
    listener.listen((request) async {
      requests.add(request.uri.path);
      request.response.write('public');
      await request.response.close();
    });
    const origin = 'http://home.test';
    final images = EmbyImageService();
    final private = await images.get(
      '$origin/private',
      headers: {imageServerOrigin: origin, imageCacheOnly: '1'},
    );
    expect(private.statusCode, HttpStatus.unauthorized);
    expect(await private.content.isEmpty, isTrue);
    final public = await images.get(
      '$origin/public',
      headers: {imageServerOrigin: origin},
    );
    expect(await public.content.transform(utf8.decoder).join(), 'public');
    expect(requests, ['/public']);
  });
}
