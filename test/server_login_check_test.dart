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

void main() {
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
}
