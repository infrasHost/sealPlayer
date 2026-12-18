import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/watch_history.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';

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

  test('reauthentication changes only the verified account token', () async {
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
