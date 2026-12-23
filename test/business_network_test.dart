@TestOn('windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;
import 'package:sealplayer2/core/emby/emby_auth.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/secret.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/features/trakt/trakt.dart';
import 'package:sealplayer2/player/danmaku/dandanplay.dart';
import 'package:sealplayer2/player/subtitles/online_subtitles.dart';

import 'support/fixture_tunnels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'private Emby, same-host other service and loopback use distinct core exits',
    privateRoutes,
    timeout: const Timeout(Duration(seconds: 60)),
  );
  test(
    'production non-media clients traverse the pinned core and fixture upstream; no replay or cross-origin credentials',
    () async {
      final tmp = await Directory.systemTemp.createTemp('seal-business-');
      addTearDown(() => tmp.delete(recursive: true));
      final exe = p.join(tmp.path, 'certs.exe');
      final cs = p.join(
        Platform.environment['SystemRoot']!,
        'Microsoft.NET',
        'Framework64',
        'v4.0.30319',
        'csc.exe',
      );
      expect(
        (await Process.run(cs, [
          '/nologo',
          '/out:$exe',
          p.join(Directory.current.path, 'tool', 'GuestFixtureCerts.cs'),
        ])).exitCode,
        0,
      );
      expect(
        (await Process.run(exe, [tmp.path, 'business-fixture'])).exitCode,
        0,
      );
      // Trust only the good origin's CA, only in this test isolate.
      SecurityContext.defaultContext.setTrustedCertificates(
        p.join(tmp.path, 'trusted-ca.pem'),
      );
      Future<HttpServer> origin(String id) => HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        SecurityContext()
          ..useCertificateChain(p.join(tmp.path, '$id.crt'))
          ..usePrivateKey(p.join(tmp.path, '$id.key')),
      );
      final own = await origin('bad'),
          good = await origin('good'),
          refused = await origin('bad');
      final clear = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      const ip = '192.0.2.81';
      String base(HttpServer s) => 'https://$ip:${s.port}';
      final up = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(up.close);
      for (final s in [own, good, refused, clear]) {
        addTearDown(() => s.close(force: true));
      }
      final rng = Random.secure();
      String secret() =>
          base64Url.encode(List<int>.generate(24, (_) => rng.nextInt(256)));
      final token = secret(),
          password = secret(),
          key = secret(),
          dav = base64Encode(utf8.encode('user:$password'));
      final upstreamHits = <String, int>{}, hits = <String, int>{};
      var refusedGets = 0, leaks = 0, invalidAuth = 0;
      var issuedLogin = 0, history = 0, redirectLogin = false, holdPut = false;
      final blocked = Completer<void>(),
          loginBlocked = Completer<void>(),
          historyBlocked = Completer<void>(),
          release = Completer<void>();
      addTearDown(() {
        if (!release.isCompleted) release.complete();
      });
      var redirect = '${base(good)}/cdn/api';
      var artwork = '${base(good)}/cdn/image?sig=a%2Fb&sig=2';
      final refreshed = secret(), refresh = secret();
      final payload = Uint8List.fromList([3, 1, 4, 1, 5]);
      final tunnels = {
        for (final s in [own, good, refused]) '$ip:${s.port}': s.port,
      };
      serveFixtureTunnels(up,tunnels,upstreamHits);
      Future<void> answer(HttpRequest r, bool emby) async {
        final path = r.uri.path;
        final label = '${r.method} $path';
        hits.update(label, (v) => v + 1, ifAbsent: () => 1);
        String? header(String k) => r.headers.value(k);
        final foreign = path.startsWith('/cdn/');
        for (final k in [
          'proxy-authorization',
          imageAllowBadCert,
          imageServerOrigin,
          imageProxyPrivate,
          imageRouteOverride,
        ]) {
          if (header(k) != null) leaks++;
        }
        if (!emby &&
            (header('x-emby-token') != null ||
                header('x-emby-authorization') != null)) {
          leaks++;
        }
        if (foreign &&
            [
              'authorization',
              'api-key',
              'x-appid',
              'x-signature',
              'trakt-api-key',
            ].any((k) => header(k) != null)) {
          leaks++;
        }
        final out = r.response;
        void json(Object obj) {
          out.headers.contentType = ContentType.json;
          out.write(jsonEncode(obj));
        }

        void move(String loc, int status) {
          out.statusCode = status;
          out.headers.set('location', loc);
        }

        try {
          final bytes = await r.fold<List<int>>([], (a, b) => a..addAll(b));
          if (emby) {
            if (header('x-emby-authorization') == null) invalidAuth++;
            if (path.endsWith('/AuthenticateByName')) {
              issuedLogin++;
              if (holdPut) {
                loginBlocked.complete();
                await release.future;
              }
              if (jsonDecode(utf8.decode(bytes))['Pw'] != password) {
                invalidAuth++;
              }
              if (redirectLogin) {
                move('${base(good)}/cdn/no-write', 307);
              } else {
                json({
                  'User': {'Id': 'u', 'Name': 'Fixture'},
                  'AccessToken': token,
                });
              }
            } else {
              if (header('x-emby-token') != token) invalidAuth++;
              if (path == '/same') {
                json({'ServerName': 'same'});
              } else if (path.contains('/Images/') &&
                  header('if-none-match') == 'fixture-tag') {
                out.statusCode = 304;
                out.headers.set('etag', 'fixture-tag');
              } else {
                move(path.contains('/Images/') ? artwork : redirect, 302);
              }
            }
          } else if (path == '/cdn/api') {
            json({'ServerName': 'fixture'});
          } else if (path == '/cdn/image') {
            if (r.uri.query != 'sig=a%2Fb&sig=2') invalidAuth++;
            out.headers.contentType = ContentType('image', 'png');
            out.headers.set('etag', 'fixture-tag');
            out.add(payload);
          } else if (path == '/api/v2/search/anime') {
            if (header('x-appid') != key ||
                header('x-signature') !=
                    dandanplaySignature(
                      key,
                      int.parse(header('x-timestamp')!),
                      path,
                      password,
                    )) {
              invalidAuth++;
            }
            move('${base(good).replaceFirst(ip, '127.0.0.1')}/cdn/dan', 302);
          } else if (path == '/cdn/dan') {
            json({
              'animes': [
                {'animeId': 7, 'animeTitle': 'fixture'},
              ],
            });
          } else if (path == '/os/subtitles') {
            if (header('api-key') != key) invalidAuth++;
            json({
              'data': [
                {
                  'id': '1',
                  'attributes': {
                    'files': [
                      {'file_name': 'x.srt', 'file_id': 7},
                    ],
                  },
                },
              ],
            });
          } else if (path == '/os/download') {
            if (header('api-key') != key) invalidAuth++;
            json({'link': '${base(good)}/cdn/file', 'file_name': 'x.srt'});
          } else if (path == '/cdn/file') {
            out.add(payload);
          } else if (path == '/assrt/sub/search') {
            if (header('authorization') != 'Bearer $key') invalidAuth++;
            json({
              'status': 0,
              'sub': {
                'subs': [
                  {'id': 1, 'title': 'fixture'},
                ],
              },
            });
          } else if (path == '/assrt/sub/detail') {
            if (header('authorization') != 'Bearer $key') invalidAuth++;
            json({
              'status': 0,
              'sub': {
                'subs': [
                  {
                    'filelist': [
                      {'f': 'x.srt', 'url': '${base(good)}/cdn/file'},
                    ],
                  },
                ],
              },
            });
          } else if (path.startsWith('/dav')) {
            if (header('authorization') != 'Basic $dav') invalidAuth++;
            if (r.method == 'PUT' && holdPut) {
              blocked.complete();
              await release.future;
            }
            if (path == '/dav/redirect') {
              move('${base(good)}/cdn/no-write', 307);
            } else if (r.method == 'PUT') {
              if (!listEquals(bytes, payload)) invalidAuth++;
              out.statusCode = hits[label] == 1 ? 409 : 201;
            } else if (r.method == 'MKCOL') {
              out.statusCode = 201;
            } else {
              out.add(payload);
            }
          } else if (path == '/oauth/device/code') {
            json({
              'device_code': 'd',
              'user_code': 'u',
              'verification_url': 'https://fixture.invalid',
              'interval': 0,
              'expires_in': 60,
            });
          } else if (path == '/oauth/device/token') {
            json({
              'access_token': token,
              'refresh_token': refresh,
              'expires_in': 60,
            });
          } else if (path == '/oauth/token') {
            final exchange = jsonDecode(utf8.decode(bytes));
            if (exchange['grant_type'] != 'refresh_token' ||
                exchange['refresh_token'] != refresh ||
                exchange['client_id'] != key) {
              invalidAuth++;
            }
            json({'access_token': refreshed, 'expires_in': 86400});
          } else if (path == '/users/me') {
            if (header('authorization') != 'Bearer $token') invalidAuth++;
            json({'username': 'fixture'});
          } else if (path == '/sync/history') {
            if (header('authorization') != 'Bearer $refreshed' ||
                header('trakt-api-key') != key) {
              invalidAuth++;
            }
            history++;
            if (holdPut) {
              historyBlocked.complete();
              await release.future;
            }
            json({});
          } else {
            out.statusCode = 404;
          }
        } finally {
          try {
            await out.close();
          } on Object {
            /* forced stop */
          }
        }
      }

      own.listen((r) => answer(r, true), onError: (Object _) {});
      good.listen((r) => answer(r, false), onError: (Object _) {});
      refused.listen((r) {
        refusedGets++;
        r.response.close();
      }, onError: (Object _) {});
      clear.listen((r) => answer(r, false));
      Future<CoreProcess> start() => CoreProcess.start(
            NetworkProfile(
              NetworkMode.manual,
              address: '127.0.0.1:${up.port}',
            ),
            tmp,
            null,
            executable: File('third_party/mihomo/mihomo.exe').absolute,
          );
      final core = await start();
      addTearDown(core.stop);
      publishCore(core.authority);
      addTearDown(() => publishCore(null));
      EmbyClient library(bool allow) => EmbyClient(
        serverUrl: base(own),
        credentials: const EmbyCredentials(
          deviceId: 'fixture',
          version: 'test',
        ),
        ignoreCertificateErrors: allow,
      );
      final strict = library(false), client = library(true);
      addTearDown(strict.close);
      addTearDown(client.close);
      await expectLater(
        strict.authenticateByName('user', password),
        throwsA(
          isA<EmbyApiException>().having(
            (e) => e.badCertificate,
            'certificate',
            true,
          ),
        ),
      );
      expect(issuedLogin, 0);
      await client.authenticateByName('user', password);
      expect((await client.getPublicSystemInfo())['ServerName'], 'fixture');
      redirect = '/same';
      expect((await client.getPublicSystemInfo())['ServerName'], 'same');
      redirect = '/System/Info/Public';
      final loopCount = hits['GET /System/Info/Public'] ?? 0;
      await expectLater(
        client.getPublicSystemInfo(),
        throwsA(isA<EmbyApiException>()),
      );
      expect((hits['GET /System/Info/Public'] ?? 0) - loopCount, 6);
      redirect = '${base(refused)}/cdn/api';
      await expectLater(
        client.getPublicSystemInfo(),
        throwsA(
          isA<EmbyApiException>().having(
            (e) => e.badCertificate,
            'certificate',
            true,
          ),
        ),
      );
      expect(refusedGets, 0);
      redirect = 'http://127.0.0.1:${clear.port}/cdn/api';
      expect((await client.getPublicSystemInfo())['ServerName'], 'fixture');
      redirect = '${base(good)}/cdn/api?api_key=$token';
      final before = hits['GET /cdn/api'];
      await expectLater(
        client.getPublicSystemInfo(),
        throwsA(isA<EmbyApiException>()),
      );
      expect(hits['GET /cdn/api'], before);
      redirectLogin = true;
      await expectLater(
        client.authenticateByName('user', password),
        throwsA(isA<EmbyApiException>()),
      );
      expect(issuedLogin, 2);
      final images = EmbyImageService();
      final imageUrl = client.imageUrl('x', 'Primary');
      final metadata = {
        ...client.imageHeaders,
        imageServerOrigin: base(own),
        imageAllowBadCert: '1',
        imageProxyPrivate: '1',
      };
      final image = await images.get(imageUrl, headers: metadata);
      expect(await image.content.expand((b) => b).toList(), payload);
      expect(image.eTag, 'fixture-tag');
      final cached = await images.get(
        imageUrl,
        headers: {...metadata, 'If-None-Match': image.eTag!},
      );
      expect(cached.statusCode, 304);
      expect(await cached.content.isEmpty, isTrue);
      expect(hits['GET /cdn/image'], 1);
      artwork = '${base(refused)}/cdn/image';
      await expectLater(
        images.get(imageUrl, headers: metadata),
        throwsA(isA<DioException>()),
      );
      expect(refusedGets, 0);
      final dan = DandanplayClient(
        appId: key,
        appSecret: password,
        baseUrl: base(good),
      );
      expect((await dan.searchAnime('fixture')).single.id, 7);
      final subs = OnlineSubtitles(
        openSubtitlesKey: key,
        assrtToken: key,
        openSubtitlesApi: '${base(good)}/os',
        assrtApi: '${base(good)}/assrt',
      );
      for (final provider in SubtitleProvider.values) {
        final result = (await subs.search(provider, 'fixture')).single;
        final file = (await subs.files(provider, result)).single;
        expect((await subs.download(provider, file)).single.bytes, payload);
      }
      final file = Uri.parse('${base(good)}/dav/backup');
      await webdavUpload(file, 'user', password, payload);
      expect(hits['MKCOL /dav/'], 1);
      expect(await webdavDownload(file, 'user', password), payload);
      await expectLater(
        webdavUpload(file.resolve('redirect'), 'user', password, payload),
        throwsA(isA<WebdavException>()),
      );
      expect(hits['GET /cdn/no-write'], isNull);
      expect(hits['PUT /cdn/no-write'], isNull);
      expect(hits['POST /cdn/no-write'], isNull);
      final box = await Hive.openBox<Object?>('business', bytes: Uint8List(0));
      addTearDown(box.close);
      FlutterSecureStorage.setMockInitialValues({});
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          initialSecretsProvider.overrideWithValue({
            'secret.trakt.clientId': key,
          }),
        ],
      );
      addTearDown(container.dispose);
      // Substitute only the two upstream Trakt origins, not the adapter, auth logic or payloads.
      container
          .read(traktDioProvider)
          .interceptors
          .add(
            InterceptorsWrapper(
              onRequest: (o, h) {
                if (!{'auth.trakt.tv', 'api.trakt.tv'}.contains(o.uri.host)) {
                  throw StateError('unexpected origin');
                }
                o.path = '${base(good)}${o.uri.path}';
                h.next(o);
              },
            ),
          );
      final trakt = container.read(traktProvider.notifier);
      final code = await trakt.requestCode();
      expect(
        await trakt.waitForApproval(code, cancelled: () => false),
        TraktSignIn.done,
      );
      expect(container.read(traktProvider).signedIn, isTrue);
      expect(container.read(secretTraktToken.provider).isNotEmpty, isTrue);
      await trakt.watched(
        BaseItem(
          id: '1',
          name: 'fixture',
          type: 'Movie',
          providerIds: {'Imdb': 'tt1'},
        ),
      );
      expect(
        history,
        1,
        reason:
            'pending=${container.read(traktProvider).pending}, user reads=${hits['GET /users/me']}, refreshes=${hits['POST /oauth/token']}',
      );
      expect(container.read(traktProvider).pending, 0);
      expect(leaks, 0);
      expect(invalidAuth, 0);
      expect(upstreamHits['$ip:${own.port}'], greaterThan(0));
      expect(upstreamHits['$ip:${good.port}'], greaterThan(0));
      // Hold three acknowledged writes at their origins, change owners while
      // the old core is still alive, then take both owners offline.
      holdPut = true;
      final interrupted = expectLater(
        webdavUpload(file.resolve('held'), 'user', password, payload),
        throwsA(isA<DioException>()),
      );
      final login = expectLater(
        client.authenticateByName('user', password),
        throwsA(isA<EmbyApiException>()),
      );
      final pendingHistory = trakt.watched(
        BaseItem(
          id: '2',
          name: 'fixture',
          type: 'Movie',
          providerIds: {'Imdb': 'tt2'},
        ),
      );
      await Future.wait([
        blocked.future,
        loginBlocked.future,
        historyBlocked.future,
      ]).timeout(const Duration(seconds: 5));
      final replacement = await start();
      addTearDown(replacement.stop);
      publishCore(replacement.authority);
      await Future.wait([
        interrupted,
        login,
        pendingHistory,
      ]).timeout(const Duration(seconds: 5));
      expect(container.read(traktProvider).pending, 1);
      await core.stop();
      await replacement.stop();
      publishCore(null);
      release.complete();
      final snapshot = Map.of(hits);
      await expectLater(
        dan.searchAnime('offline'),
        throwsA(isA<DioException>()),
      );
      expect(hits, snapshot);
      final next = await start();
      addTearDown(next.stop);
      publishCore(next.authority);
      expect((await dan.searchAnime('recovered')).single.id, 7);
      expect(hits['PUT /dav/held'], 1);
      expect(history, 2);
      expect(issuedLogin, 3);
      expect(invalidAuth, 0);
      expect(leaks, 0);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}

// Hold an outbound-only port on this PC's private address. A DIRECT request to
// it must fail; the upstream can serve the exact same destination. No private
// or LAN listener is opened. An independent loopback origin supplies the real
// DIRECT success and the stopped-core negative control.
Future<void> privateRoutes() async {
  final private = (await NetworkInterface.list(type: InternetAddressType.IPv4))
      .expand((n) => n.addresses)
      .where((a) {
        final b = a.rawAddress;
        return b[0] == 10 ||
            b[0] == 172 && b[1] >= 16 && b[1] <= 31 ||
            b[0] == 192 && b[1] == 168;
      })
      .firstOrNull;
  if (private == null) {
    markTestSkipped('No assigned RFC1918 address for local-only routing check');
    return;
  }
  final tmp = await Directory.systemTemp.createTemp('seal-routes-');
  addTearDown(() => tmp.delete(recursive: true));
  // Dart's ServerSocket.bind starts listening; reserve two TCP ports without
  // listen() using Windows' built-in .NET sockets instead.
  final reserve = await Process.start(
    'powershell.exe',
    [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'''
$ErrorActionPreference = 'Stop'
$ip = [Net.IPAddress]::Parse($env:SEAL_FIXTURE_IP)
$sockets = @(1..2 | ForEach-Object {
  $s = [Net.Sockets.Socket]::new('InterNetwork','Stream','Tcp')
  $s.ExclusiveAddressUse = $true
  $s.Bind([Net.IPEndPoint]::new($ip,0)); $s
})
[Console]::WriteLine(($sockets | ForEach-Object { $_.LocalEndPoint.Port }) -join ',')
[Console]::ReadLine() | Out-Null
$sockets | ForEach-Object { $_.Dispose() }
''',
    ],
    environment: {'SEAL_FIXTURE_IP': private.address},
  );
  addTearDown(() async {
    reserve.kill();
    await reserve.exitCode.timeout(const Duration(seconds: 4));
  });
  final lines = reserve.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter());
  final ports = (await lines.first.timeout(
    const Duration(seconds: 5),
  )).split(',').map(int.parse).toList();
  Uri destination(int port) =>
      Uri(scheme: 'http', host: private.address, port: port);
  final a = destination(ports.first), b = destination(ports.last);
  final loop = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => loop.close(force: true));
  var local = 0, node = 0;
  loop.listen((r) {
    local++;
    r.response.headers.contentType = ContentType.json;
    r.response.write('{"route":"loopback"}');
    r.response.close();
  });
  final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(proxy.close);
  proxy.listen((s) async {
    var header = '', connected = false;
    try {
      await for (final bytes in s) {
        header += latin1.decode(bytes);
        if (header.length > 8192) break;
        if (!header.contains('\r\n\r\n')) continue;
        final line = header.split('\r\n').first;
        if (!connected &&
            [a, b].any((u) => line == 'CONNECT ${u.authority} HTTP/1.1')) {
          connected = true;
          s.write('HTTP/1.1 200 Connection Established\r\n\r\n');
          await s.flush();
          header = '';
          continue;
        }
        if (connected && line.startsWith('GET ')) {
          node++;
          const json = '{"route":"node"}';
          s.write(
            'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: ${json.length}\r\nConnection: close\r\n\r\n$json',
          );
          await s.flush();
        }
        break;
      }
    } on SocketException {
      /* Client stopped. */
    } finally {
      s.destroy();
    }
  });
  Future<CoreProcess> start(NetworkRoute others) async {
    final core = await CoreProcess.start(
      NetworkProfile(
        NetworkMode.manual,
        address: '127.0.0.1:${proxy.port}',
        others: others,
      ),
      tmp,
      null,
      executable: File('third_party/mihomo/mihomo.exe').absolute,
    );
    addTearDown(core.stop);
    publishCore(core.authority);
    return core;
  }

  addTearDown(() => publishCore(null));
  Future<String?> read(
    Uri u, {
    bool optIn = false,
    NetworkRoute routeOverride = NetworkRoute.inherit,
  }) async {
    final c = EmbyClient(
      serverUrl: u.toString(),
      credentials: const EmbyCredentials(deviceId: 'routing', version: 'test'),
      proxyPrivate: optIn,
      routeOverride: routeOverride,
    );
    try {
      return (await c.getPublicSystemInfo())['route'] as String?;
    } finally {
      c.close();
    }
  }

  final core = await start(NetworkRoute.inherit);
  final localUri = Uri(scheme: 'http', host: '127.0.0.1', port: loop.port);
  expect(await read(localUri, optIn: true), 'loopback');
  expect((local, node), (1, 0));
  printOnFailure('Loopback control passed; checking private default');
  await expectLater(
    read(a).timeout(const Duration(seconds: 12)),
    throwsA(isA<EmbyApiException>()),
  );
  expect(node, 0);
  expect(await read(a, optIn: true), 'node');
  expect(await read(b, optIn: true), 'node');
  await expectLater(
    read(a, optIn: true, routeOverride: NetworkRoute.direct)
        .timeout(const Duration(seconds: 12)),
    throwsA(isA<EmbyApiException>()),
  );
  expect(node, 2);
  // The same private endpoint is only proxied for an opted-in Emby server.
  await expectLater(
    webdavDownload(
      a.resolve('/other'),
      '',
      '',
    ).timeout(const Duration(seconds: 12)),
    throwsA(anyOf(isA<DioException>(), isA<WebdavException>())),
  );
  expect(node, 2);
  await core.stop();
  await expectLater(
    read(localUri, optIn: true),
    throwsA(isA<EmbyApiException>()),
  );
  expect(local, 1);
  await start(NetworkRoute.direct);
  printOnFailure(
    'Only opted-in Emby reached upstream. Checking explicit third-party DIRECT',
  );
  await expectLater(
    webdavDownload(
      a.resolve('/other'),
      '',
      '',
    ).timeout(const Duration(seconds: 12)),
    throwsA(anyOf(isA<DioException>(), isA<WebdavException>())),
  );
  expect(node, 2);
  expect(await read(a, optIn: true), 'node');
  expect((local, node), (1, 3));
}

bool listEquals(List<int> a, List<int> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
