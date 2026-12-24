import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';
import 'package:sealplayer2/core/servers/account_scope.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/features/seerr/seerr_auth.dart';
import 'package:sealplayer2/features/seerr/seerr_client.dart';
import 'package:sealplayer2/features/seerr/seerr_providers.dart';
import 'package:sealplayer2/features/servers/server_address.dart';

import 'support/fixture_tunnels.dart';

const _url = 'http://media.test/reverse/seerr';
const _server = Server(
  id: 'home:1',
  name: 'Home',
  username: 'alex',
  userId: '1',
  routes: [ServerRoute(name: '', url: 'http://home.test')],
  seerrUrl: _url,
  routeOverride: NetworkRoute.subscription,
  proxyPrivate: true,
);
const _other = Server(
  id: 'home:2',
  name: 'Home',
  username: 'sam',
  userId: '2',
  routes: [ServerRoute(name: '', url: 'http://home.test')],
  seerrUrl: _url,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'canonical addresses preserve paths and reject ambiguous credentials and delimiters',
    () {
      for (final e in {
        ' HTTPS://House.Test:443/Seerr/TV/// ': 'https://house.test/Seerr/TV',
        'house.test:5055': 'http://house.test:5055',
        'http://[::1]:5055/requests///': 'http://[::1]:5055/requests',
        'https://site.test/sub%20dir': 'https://site.test/sub%20dir',
      }.entries) {
        expect(parseSeerrAddress(e.key).toString(), e.value);
      }
      for (final invalid in [
        '',
        'ftp://host',
        'http://user@host',
        'https://a:pwd@host',
        'https://host:65536',
        'host:0',
        'host?',
        'host#',
        'host/a/../b',
        'host/%2e%2e/',
        'host/a%2fb',
        'host/%5c',
        'host/%00',
        'host/%',
        r'http://host\other',
        'https://a b',
        'http://@host',
      ]) {
        expect(parseSeerrAddress(invalid), isNull, reason: invalid);
      }
      final saved = Server.fromJson({
        ..._server.toJson(),
        'seerrUrl': 'HTTPS://Host:443/path///',
        'seerrIgnoreCertificateErrors': true,
      });
      expect(saved.seerrUrl, 'https://host/path');
      expect(saved.copyWith(route: 0).seerrIgnoreCertificateErrors, isTrue);
      expect(
        saved
            .copyWith(seerrUrl: 'https://host:444')
            .seerrIgnoreCertificateErrors,
        isFalse,
      );
      expect(
        Server.fromJson(saved.copyWith(seerrUrl: '').toJson()).seerrUrl,
        isEmpty,
      );
      expect(
        Server.fromJson({
          ..._server.toJson(),
          'seerrIgnoreCertificateErrors': true,
        }).seerrIgnoreCertificateErrors,
        isFalse,
      );
    },
  );

  late Box<Object?> state;
  late ProviderContainer root;
  late ServersNotifier store;
  const storage = FlutterSecureStorage();
  late HttpServer proxy;
  late List<HttpRequest> calls;
  late List<Map<String, dynamic>> logins;
  late List<String> logouts;
  late int csrf;
  late FutureOr<void> Function(HttpRequest) respond;
  late bool rejectLogin;
  ProviderContainer open() => ProviderContainer(
    overrides: [
      stateBoxProvider.overrideWithValue(state),
      deviceIdProvider.overrideWithValue('fixture'),
    ],
    retry: (_, _) => null,
  );
  SeerrClient current() => root.read(seerrClientProvider);

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    state = await Hive.openBox<Object?>('auth', bytes: Uint8List(0));
    addTearDown(state.close);
    root = open();
    addTearDown(root.dispose);
    store = root.read(serversProvider.notifier);
    calls = [];
    logins = [];
    logouts = [];
    csrf = 0;
    rejectLogin = false;
    respond = (req) => req.response.write('{"id":1}');
    proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => proxy.close(force: true));
    publishCore('seal:fixture@127.0.0.1:${proxy.port}');
    addTearDown(() => publishCore(null));
    proxy.listen((req) async {
      calls.add(req);
      final body = await utf8.decoder.bind(req).join();
      final res = req.response;
      final path = req.uri.path;
      res.headers.contentType = ContentType.json;
      if (req.uri.host == 'home.test') {
        res.write(
          jsonEncode({
            'Id': 'home',
            'ServerName': 'Home',
            'ServerId': 'home',
            'User': {'Id': '1', 'Name': 'alex'},
            'AccessToken': 'emby-token',
          }),
        );
      } else if (path.endsWith('/settings/public')) {
        ++csrf;
        res.headers.add('set-cookie', '_csrf=secret$csrf; HttpOnly; Path=/');
        res.headers.add('set-cookie', 'XSRF-TOKEN=token%2B$csrf; Path=/');
        res.headers.add('set-cookie', 'ignore=never; Path=/');
        res.write('{"cacheImages":true}');
      } else if (path.endsWith('/auth/jellyfin')) {
        logins.add(jsonDecode(body) as Map<String, dynamic>);
        if (rejectLogin) {
          res.statusCode = 401;
        } else if (path.startsWith('/second/') &&
            logins.last['email'] != logins.last['username']) {
          // Simulate a first sign-in where another user owns the empty email.
          res.statusCode = 500;
        } else {
          res.headers.add(
            'set-cookie',
            'connect.sid=s%3A${logins.length}.signed; Path=/; HttpOnly',
          );
        }
        res.write(res.statusCode == 200 ? '{"id":1}' : '{"message":"Failed"}');
      } else if (path.endsWith('/auth/logout')) {
        logouts.add(req.headers.value('cookie') ?? '');
        res.statusCode = 204;
      } else {
        await respond(req);
      }
      await res.close();
    });
  });

  test(
    'save, reauthenticate and test use Emby credentials only for the chosen endpoint',
    () async {
      final saved = await store.loginConfigured(
        _server.url,
        'alex',
        'first',
        seerrUrl: '$_url///',
        proxyPrivate: true,
        routeOverride: _server.routeOverride,
      );
      expect(saved.seerrUrl, _url);
      expect(logins.single, {
        'username': 'alex',
        'password': 'first',
        'email': 'alex',
      });
      final login = calls.last;
      expect(login.uri.toString(), '$_url/api/v1/auth/jellyfin');
      expect(login.headers.value('x-emby-token'), isNull);
      expect(login.headers.value('x-emby-authorization'), isNull);
      expect(
        login.headers.value('cookie'),
        '_csrf=secret1; XSRF-TOKEN=token%2B1',
      );
      expect(login.headers.value('x-xsrf-token'), 'token+1');
      expect(
        login.headers.value('proxy-authorization'),
        'Basic ${base64Encode(utf8.encode('${embyUser(_server.routeOverride, true)}:fixture'))}',
      );
      expect(await storage.read(key: 'password.home:1'), 'first');
      expect(await storage.read(key: 'seerr.session.home:1'), 's%3A1.signed');
      await store.reauthenticate(saved, 'second');
      expect(logins.last['password'], 'second');
      final entries = Map.of(await storage.readAll());
      await root
          .read(seerrSessionsProvider)
          .test(saved.seerrTarget!, null, current: () => true);
      expect(logins.last['password'], 'second');
      expect(logouts.single, contains('connect.sid=s%3A3.signed'));
      expect(await storage.readAll(), entries);
      final different = saved.copyWith(seerrUrl: 'http://other.test');
      await expectLater(
        root
            .read(seerrSessionsProvider)
            .test(different.seerrTarget!, null, current: () => true),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(logins, hasLength(3));
      expect(calls.last.headers.value('cookie'), isNull);
      expect(await storage.readAll(), entries);
    },
  );

  test(
    'replacing the Emby account signs out only the previous session',
    () async {
      await store.put(_other);
      final old = current();
      await old.login('sam-password');
      await store.loginConfigured(
        _server.url,
        'alex',
        'new-password',
        editing: _other,
        seerrUrl: _url,
      );
      expect(logouts.single, contains('s%3A1.signed'));
      expect(logins.last, {
        'username': 'alex',
        'password': 'new-password',
        'email': 'alex',
      });
      expect(await storage.read(key: 'seerr.session.home:1'), 's%3A2.signed');
      expect(
        (await storage.readAll()).keys.where((key) => key.endsWith(_other.id)),
        isEmpty,
      );
      await expectLater(old.get('/auth/me'), throwsA(isA<SeerrException>()));
    },
  );

  for (final mode in ['global', 'rules', 'direct']) {
    test(
      'second Seerr site signs in and loads Discover via $mode',
      () async {
        await store.put(_server);
        await current().login('one');
        final firstCore = currentCoreAuthority;
        expect(calls.last.uri.toString(), '$_url/api/v1/auth/jellyfin');
        calls.clear();

        // A loopback origin is always direct. Use a documentation address for
        // proxied runs so both subscription modes must reach the fixture tunnel.
        final direct = mode == 'direct';
        final host = direct ? '127.0.0.1' : '192.0.2.81';
        final destination = '$host:${proxy.port}';
        final relay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(relay.close);
        final hits = <String, int>{};
        serveFixtureTunnels(relay, {destination: proxy.port}, hits);
        final policy = await readSubscriptionPolicy('''
proxies: [{name: Local, type: http, server: 127.0.0.1, port: ${relay.port}}]
rules: ['IP-CIDR,192.0.2.81/32,Local,no-resolve', 'MATCH,REJECT']
''', fetch: (_) => throw StateError('unexpected fetch'));
        const feed = 'local:fixture';
        final profile = NetworkProfile(
          direct ? NetworkMode.direct : NetworkMode.subscription,
          address: feed,
          selected: 'Local',
          nodes: policy.nodes,
          feeds: [
            NetworkFeed(
              feed,
              policy.nodes,
              policy: policy,
              useRules: mode == 'rules',
            ),
          ],
          others: NetworkRoute.direct,
        );
        final dir = await Directory.systemTemp.createTemp('seal-seerr-');
        addTearDown(() => dir.delete(recursive: true));
        final core = await CoreProcess.start(
          profile,
          dir,
          null,
          executable: File('third_party/mihomo/mihomo.exe').absolute,
        );
        addTearDown(core.stop);
        publishCore(core.authority);

        final second = Server(
          id: 'away:2',
          name: 'Away',
          username: 'sam',
          userId: '2',
          routes: const [ServerRoute(name: '', url: 'http://away.test')],
          seerrUrl: 'http://$destination/second',
        );
        await store.put(second);
        root.read(prefCurrentServer.provider.notifier).set(second.id);
        respond = (req) => req.response.write(
          req.uri.path.endsWith('/auth/me') ? '{"id":2}' : '{"results":[]}',
        );
        final session = root.listen(seerrSessionProvider.future, (_, _) {});
        await expectLater(
          session.read(),
          throwsA(isA<SeerrPasswordRequired>()),
        );
        await current().login('two');
        expect(logins.last, {
          'username': 'sam',
          'password': 'two',
          'email': 'sam',
        });
        root.invalidate(seerrSessionProvider);
        final signedIn = await session.read();
        expect(signedIn.user.id, 2);
        await signedIn.api!.trending();
        session.close();
        final base = '${second.seerrUrl}/api/v1';
        expect(calls.map((r) => '${r.requestedUri.origin}${r.uri.path}'), [
          '$base/settings/public',
          '$base/settings/public',
          '$base/auth/jellyfin',
          '$base/settings/public',
          '$base/auth/me',
          '$base/discover/trending',
        ]);
        expect(hits, direct ? isEmpty : contains(destination));
        for (final (i, req) in calls.indexed) {
          final sessions = req.cookies.where((c) => c.name == 'connect.sid');
          expect(sessions.map((c) => c.value), i < 3 ? [] : ['s%3A2.signed']);
        }

        // Reload both the saved server list and the secure sessions.
        final reopened = open();
        addTearDown(reopened.dispose);
        await reopened.read(seerrClientProvider).get('/auth/me');
        expect(calls.last.requestedUri.toString(), '$base/auth/me');
        expect(calls.last.headers.value('cookie'), 'connect.sid=s%3A2.signed');
        publishCore(firstCore);
        reopened.read(prefCurrentServer.provider.notifier).set(_server.id);
        await reopened.read(seerrClientProvider).get('/auth/me');
        expect(calls.last.uri.toString(), '$_url/api/v1/auth/me');
        expect(calls.last.headers.value('cookie'), 'connect.sid=s%3A1.signed');
        expect(logins, hasLength(2));
      },
      skip: !Platform.isWindows,
    );
  }

  test(
    'two scoped users of one site keep all three cookies isolated',
    () async {
      await store.put(_server);
      await store.put(_other);
      final scope = root.listen(accountContainerProvider(_other.id), (_, _) {});
      final second = scope.read().read(seerrClientProvider);
      final first = current();
      await first.login('one');
      await second.login('two');
      expect(logins.map((e) => e['username']), ['alex', 'sam']);
      await first.put(
        '/request/1',
        data: {
          'seasons': [1],
        },
      );
      final headers = calls.last.headers;
      expect(
        headers.value('cookie'),
        '_csrf=secret1; XSRF-TOKEN=token%2B1; connect.sid=s%3A1.signed',
      );
      expect(headers.value('x-xsrf-token'), 'token+1');
      await second.delete('/request/2');
      expect(
        calls.last.headers.value('cookie'),
        '_csrf=secret2; XSRF-TOKEN=token%2B2; connect.sid=s%3A2.signed',
      );
      expect(calls.last.headers.value('x-xsrf-token'), 'token+2');
      await first.get('/search', query: {'query': 'a & b'});
      expect(calls.last.uri.queryParameters['query'], 'a & b');
      expect(calls.last.headers.value('x-xsrf-token'), isNull);
      expect(calls.last.headers.value('cookie'), isNot(contains('ignore')));
      await store.remove(_other.id);
      expect(logouts.single, contains('s%3A2.signed'));
      expect(await storage.read(key: 'seerr.session.home:2'), isNull);
      expect(await storage.read(key: 'password.home:2'), isNull);
      expect(await storage.read(key: 'password.home:1'), 'one');
      await expectLater(second.get('/auth/me'), throwsA(isA<SeerrException>()));
    },
  );

  test(
    'CSRF failures refresh once per write, ordinary permission denials never sign in again',
    () async {
      await store.put(_server);
      final client = current();
      await client.login('p');
      var attempts = 0;
      respond = (req) {
        if (req.uri.path.endsWith('/auth/me')) {
          req.response.write('{"id":1}');
        } else if (++attempts == 1 || req.method == 'DELETE') {
          req.response.statusCode = 403;
          req.response.write('{"message":"invalid csrf token"}');
        } else if (req.method == 'PUT') {
          req.response.statusCode = 403;
          req.response.write('{"message":"Forbidden"}');
        } else {
          req.response.statusCode = 204;
        }
      };
      await client.post('/request');
      expect(attempts, 2);
      expect(csrf, 2);
      expect(calls.last.headers.value('x-xsrf-token'), 'token+2');
      expect(calls.last.headers.value('cookie'), contains('_csrf=secret2'));
      await expectLater(
        client.delete('/request/1'),
        throwsA(isA<SeerrException>()),
      );
      expect(attempts, 4);
      expect(csrf, 3);
      await expectLater(
        client.put('/request/1'),
        throwsA(isA<SeerrException>()),
      );
      expect(attempts, 5);
      expect(logins, hasLength(1));
      expect(root.read(seerrPasswordRequiredProvider), isFalse);
    },
  );

  for (final status in [401, 403]) {
    test('concurrent $status responses share one silent login', () async {
      await store.put(_server);
      final client = current();
      await client.login('p');
      await client.get('/auth/me');
      const count = 6;
      final pending = Completer<void>();
      var expired = 0;
      respond = (req) async {
        if (req.headers.value('cookie')!.contains('s%3A1.signed')) {
          if (++expired == count) pending.complete();
          await pending.future;
          req.response.statusCode = status;
          req.response.write('{"message":"You must sign in"}');
        } else {
          req.response.write('{"id":1}');
        }
      };
      await Future.wait([
        for (var i = 0; i < count; ++i) client.get('/movie/$i'),
      ]);
      expect(logins, hasLength(2));
      expect(logins.last['password'], 'p');
      expect(await storage.read(key: 'seerr.session.home:1'), 's%3A2.signed');
      expect(root.read(seerrPasswordRequiredProvider), isFalse);
    });
  }

  test(
    'a late 403 uses the refreshed session after checking the old one',
    () async {
      await store.put(_server);
      final client = current();
      await client.login('p');
      final started = Completer<void>();
      final release = Completer<void>();
      respond = (req) async {
        if (req.headers.value('cookie')!.contains('s%3A1.signed')) {
          if (req.uri.path.endsWith('/request/2')) {
            started.complete();
            await release.future;
          }
          req.response.statusCode = 403;
        } else {
          req.response.write('{"id":1}');
        }
      };
      final delayed = client.put('/request/2');
      await started.future;
      await client.get('/auth/me');
      release.complete();
      await delayed;
      expect(logins, hasLength(2));
      expect(calls.last.headers.value('cookie'), contains('s%3A2.signed'));
      expect(calls.last.method, 'PUT');
    },
  );

  test(
    'a missing password after /auth/me notifies only that account until login',
    () async {
      await store.put(_server);
      await store.put(_other);
      final client = current();
      final changes = <bool>[];
      final required = root.listen(
        seerrPasswordRequiredProvider,
        (_, value) => changes.add(value),
      );
      expect(required.read(), isFalse);
      await expectLater(
        client.get('/auth/me'),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(changes, isEmpty);
      await client.login('first');
      await client.get('/auth/me');
      await storage.delete(key: 'password.home:1');
      respond = (req) => req.response.statusCode = 401;
      await expectLater(
        client.get('/movie/2'),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(logins, hasLength(1));
      expect(required.read(), isTrue);
      root.read(prefCurrentServer.provider.notifier).set(_other.id);
      expect(required.read(), isFalse);
      root.read(prefCurrentServer.provider.notifier).set(_server.id);
      expect(required.read(), isTrue);
      await current().login('verified');
      expect(required.read(), isFalse);
      expect(changes, [true, false, true, false]);
    },
  );

  test(
    'a missing or rejected password prompts only the affected account until verified',
    () async {
      await store.put(_server);
      await store.put(_other);
      final client = current();
      await client.get('/settings/public');
      await expectLater(
        client.get('/auth/me'),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(root.read(seerrPasswordRequiredProvider), isFalse);
      expect(logins, isEmpty);
      await client.login('first');
      await client.get('/auth/me');
      rejectLogin = true;
      respond = (req) => req.response.statusCode = 401;
      await expectLater(
        client.get('/movie/2'),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(root.read(seerrPasswordRequiredProvider), isTrue);
      expect(await storage.read(key: 'password.home:1'), 'first');
      expect(await storage.read(key: 'seerr.bound.home:1'), isNull);
      expect(await storage.read(key: 'seerr.session.home:1'), isNull);
      root.read(prefCurrentServer.provider.notifier).set(_other.id);
      expect(root.read(seerrPasswordRequiredProvider), isFalse);
      root.read(prefCurrentServer.provider.notifier).set(_server.id);
      rejectLogin = false;
      await current().login('corrected');
      expect(root.read(seerrPasswordRequiredProvider), isFalse);
      expect(await storage.read(key: 'password.home:1'), 'corrected');
    },
  );

  test(
    'restored session reuses only the matching endpoint, never redirects or escapes its API path',
    () async {
      await store.put(_server);
      await current().login('first');
      final reopened = open();
      addTearDown(reopened.dispose);
      final client = reopened.read(seerrClientProvider);
      await client.get('/auth/me');
      expect(calls.last.headers.value('cookie'), 'connect.sid=s%3A1.signed');
      await client.post('/request');
      expect(calls.last.headers.value('x-xsrf-token'), 'token+2');
      final before = calls.length;
      for (final invalid in [
        '//foreign.test',
        'https://foreign.test',
        '/../secret',
        '/%2e%2e/secret',
      ]) {
        await expectLater(client.get(invalid), throwsA(isA<SeerrException>()));
      }
      expect(calls, hasLength(before));
      respond = (req) {
        req.response.statusCode = 302;
        req.response.headers.set('location', 'http://foreign.test/redirect');
      };
      await expectLater(client.get('/movie/1'), throwsA(isA<SeerrException>()));
      expect(calls, hasLength(before + 1));
      expect(calls.last.uri.host, 'media.test');
    },
  );

  test(
    'changing paths retires the session without granting the new service access to the Emby password',
    () async {
      await store.put(_server);
      final old = current();
      await old.login('p');
      final started = Completer<void>();
      final release = Completer<void>();
      respond = (req) async {
        started.complete();
        await release.future;
        req.response.headers.add('set-cookie', 'connect.sid=late');
        req.response.write('{"id":1}');
      };
      final stale = expectLater(
        old.get('/auth/me'),
        throwsA(isA<SeerrException>()),
      );
      await started.future;
      final changed = _server.copyWith(seerrUrl: 'http://media.test/other');
      await store.put(changed);
      release.complete();
      await stale;
      expect(logouts.single, contains('s%3A1.signed'));
      expect(calls.last.uri.toString(), '$_url/api/v1/auth/logout');
      expect(await storage.read(key: 'password.home:1'), 'p');
      expect(await storage.read(key: 'seerr.session.home:1'), isNull);
      await expectLater(
        current().get('/auth/me'),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      await expectLater(old.login('obsolete'), throwsA(isA<SeerrException>()));
      await current().login('approved');
      expect(logins.map((e) => e['password']), ['p', 'approved']);
      await store.put(changed.copyWith(seerrUrl: ''));
      expect(logouts, hasLength(2));
      expect(await storage.readAll(), {'password.home:1': 'approved'});
      await store.remove(changed.id);
      expect(await storage.readAll(), isEmpty);
    },
  );

  test(
    'backup keeps settings, rolls back safely and fences even matching imported IDs',
    () async {
      await store.put(_server);
      await current().login('local-secret');
      final secure = Map.of(await storage.readAll());
      final backup = decodeBackup(encodeBackup(collectBackup(state, secure)));
      expect(jsonEncode(backup), isNot(contains('local-secret')));
      expect(jsonEncode(backup), isNot(contains('s%3A1.signed')));
      expect(jsonEncode(backup), isNot(contains('seerr.bound.')));
      expect((backup['servers'] as List).single['seerrUrl'], _url);
      final incoming = _server.copyWith(
        seerrUrl: 'https://new.test/movies',
        seerrIgnoreCertificateErrors: true,
      );
      backup['servers'] = [incoming.toJson()];
      await expectLater(
        restoreBackup(
          backup,
          state,
          storage,
          commit: () async => throw StateError('rollback'),
        ),
        throwsStateError,
      );
      expect(await storage.readAll(), secure);
      expect(logouts, isEmpty);
      await current().get('/auth/me');
      final old = current();
      await restoreBackup(backup, state, storage);
      expect(logouts.single, contains('s%3A1.signed'));
      expect(await storage.readAll(), isEmpty);
      await expectLater(old.get('/auth/me'), throwsA(isA<SeerrException>()));
      final restarted = open();
      addTearDown(restarted.dispose);
      final saved = restarted.read(currentServerProvider)!;
      expect(saved.seerrUrl, incoming.seerrUrl);
      expect(saved.seerrIgnoreCertificateErrors, isTrue);
      await restarted
          .read(serversProvider.notifier)
          .reauthenticate(saved, 'new-emby-password');
      await expectLater(
        restarted.read(seerrClientProvider).get('/auth/me'),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(logins, hasLength(1));
      expect(await storage.read(key: 'password.home:1'), 'new-emby-password');
      expect(calls.last.uri.host, 'home.test');
      final changed = saved.copyWith(seerrIgnoreCertificateErrors: false);
      await restarted.read(serversProvider.notifier).put(changed);
      expect(
        await restarted
            .read(seerrSessionsProvider)
            .isApproved(changed.seerrTarget!),
        isFalse,
      );
    },
  );

  test(
    'testing a restored address requires confirmation even with a fresh password',
    () async {
      await store.put(_server);
      await storage.delete(key: 'seerr.bound.home:1');
      final sessions = root.read(seerrSessionsProvider);
      final target = _server.seerrTarget!;
      expect(await sessions.isApproved(target), isFalse);
      await expectLater(
        sessions.test(target, 'fresh', current: () => true),
        throwsA(isA<SeerrPasswordRequired>()),
      );
      expect(logins, isEmpty);
      expect(calls.single.headers.value('cookie'), isNull);
      await sessions.test(
        target,
        'fresh',
        confirmed: true,
        current: () => true,
      );
      expect(logins.single['password'], 'fresh');
      expect(await storage.readAll(), isEmpty);
      await store.loginConfigured(
        _server.url,
        'alex',
        'confirmed',
        editing: _server,
        seerrUrl: _url,
        seerrConfirmed: true,
      );
      expect(logins.last['password'], 'confirmed');
      expect(await sessions.isApproved(target), isTrue);
    },
  );
}
