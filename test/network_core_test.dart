@TestOn('windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sealplayer2/core/net/setup_nodes.dart';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;
import 'package:sealplayer2/core/net/business_http.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'support/fixture_tunnels.dart';
import 'package:sealplayer2/core/net/proxy.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/windows_tls.dart';

class _Boot extends NetworkBoot {
  _Boot(super.box, super.readProfile, super.saveProfile, super.directory);
  late Uri target;
  Duration timeout = const Duration(seconds: 45);
  WindowsProxy? windows = (server: '', bypass: '');
  @override
  WindowsProxy? readSystem() => windows;
  @override
  Uri get probeTarget => target;
  @override
  Future<CoreProcess> launch(NetworkProfile profile) => CoreProcess.start(
    profile,
    Directory(path.join(directory.path, 'sessions')),
    windows,
    executable: File('third_party/mihomo/mihomo.exe').absolute,
    shutdown: shutdownSignal,
    timeout: timeout,
  );
}

final class _PausedProbe extends IOOverrides {
  final ports = <int>[];
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<ServerSocket> serverSocketBind(
    address,
    int port, {
    int backlog = 0,
    bool v6Only = false,
    bool shared = false,
  }) async {
    if (ports.length == 2) {
      started.complete();
      await release.future;
      throw StateError('late probe');
    }
    final socket = await super.serverSocketBind(
      address,
      port,
      backlog: backlog,
      v6Only: v6Only,
      shared: shared,
    );
    ports.add(socket.port);
    return socket;
  }
}

void main() {
  test('TLS refresh preserves the first WinHTTP error', () async {
    // An empty host fails in WinHttpConnect before any network I/O.
    final error = await refreshWindowsTls(
      Uri(scheme: 'https', host: ''),
      Uri.parse('http://seal:fixture@127.0.0.1:1'),
      const Duration(seconds: 5),
    );
    expect(error, 12005); // ERROR_WINHTTP_INVALID_URL
  });

  test('the displayed mihomo release and runtime digest match the lock', () {
    final lock = jsonDecode(
      File('tool/mihomo-phase1.lock.json').readAsStringSync(),
    );
    expect(coreVersion, lock['mihomo']['tag']);
    expect(coreDigest, lock['mihomo']['binarySha256']);
  });

  test(
    'startup timeout blocks publication and a trial timeout preserves the working core',
    () async {
      final directory = await Directory.systemTemp.createTemp('seal-timeout-');
      addTearDown(() => directory.delete(recursive: true));
      final box = await Hive.openBox<Object?>('timeout', bytes: Uint8List(0));
      addTearDown(box.close);
      final saves = <String>[];
      final boot = _Boot(
        box,
        () async => null,
        (data) async => saves.add(data),
        directory,
      );
      addTearDown(boot.shutdown);
      boot.timeout = Duration.zero;
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      expect(boot.phase, BootPhase.failed);
      expect(boot.issue, 'coreTimeout');
      expect(() => currentCoreAuthority, throwsStateError);
      expect(saves, isEmpty);
      boot.timeout = const Duration(seconds: 45);
      await boot.retry();
      expect(boot.phase, BootPhase.ready);
      expect(saves, hasLength(1));
      final authority = currentCoreAuthority;
      boot.timeout = Duration.zero;
      await expectLater(
        boot.restartCore(),
        throwsA(
          isA<SubscriptionFailure>().having(
            (error) => error.code,
            'code',
            'coreTimeout',
          ),
        ),
      );
      expect(boot.notice, 'coreTimeout');
      expect(saves, hasLength(1));
      expect(currentCoreAuthority, authority);
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        Uri.parse('http://$authority').port,
      );
      socket.destroy();
    },
  );

  test(
    'shutdown reaps the pending job even when its probe is blocked',
    () async {
      final directory = await Directory.systemTemp.createTemp('seal-cancel-');
      addTearDown(() => directory.delete(recursive: true));
      final box = await Hive.openBox<Object?>('cancel', bytes: Uint8List(0));
      addTearDown(box.close);
      final saves = <String>[];
      final boot = _Boot(
        box,
        () async => null,
        (data) async => saves.add(data),
        directory,
      );
      addTearDown(boot.shutdown);
      final probe = _PausedProbe();
      addTearDown(probe.release.complete);
      final pending = IOOverrides.runWithIOOverrides(
        () => boot.apply(const NetworkProfile(NetworkMode.direct)),
        probe,
      );
      await probe.started.future.timeout(const Duration(seconds: 20));
      expect(boot.phase, BootPhase.starting);
      final shutdown = boot.shutdown();
      expect(boot.shutdown(), same(shutdown));
      await Future.wait([
        shutdown,
        pending,
      ]).timeout(const Duration(seconds: 5));
      expect(() => currentCoreAuthority, throwsStateError);
      expect(saves, isEmpty);
      expect(boot.phase, isNot(BootPhase.ready));
      for (final port in probe.ports) {
        final socket = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          port,
        );
        await socket.close();
      }
      expect(
        await Directory(path.join(directory.path, 'sessions')).list().isEmpty,
        isTrue,
      );
    },
  );

  test('a direct business download survives a Windows proxy change', () async {
    final directory = await Directory.systemTemp.createTemp('seal-direct-');
    addTearDown(() => directory.delete(recursive: true));
    final box = await Hive.openBox<Object?>('direct', bytes: Uint8List(0));
    addTearDown(box.close);
    final boot = _Boot(box, () async => null, (_) async {}, directory);
    addTearDown(boot.shutdown);
    await boot.apply(const NetworkProfile(NetworkMode.direct));
    final authority = currentCoreAuthority;
    final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => origin.close(force: true));
    final release = Completer<void>();
    final first = 'A' * (128 * 1024);
    origin.listen((request) async {
      request.response.contentLength = first.length + 6;
      request.response.write(first);
      await request.response.flush();
      await release.future;
      request.response.write('second');
      await request.response.close();
    });
    final client = businessDio(BaseOptions(responseType: ResponseType.stream));
    addTearDown(() => client.close(force: true));
    final response = await client.get<ResponseBody>(
      'http://127.0.0.1:${origin.port}/cover',
    );
    final chunks = StreamIterator(response.data!.stream);
    addTearDown(chunks.cancel);
    expect(await chunks.moveNext().timeout(const Duration(seconds: 5)), isTrue);
    final bytes = BytesBuilder()..add(chunks.current);
    boot.windows = (server: '127.0.0.1:8888', bypass: '');
    await boot.refreshSystem();
    release.complete();
    while (await chunks.moveNext()) {
      bytes.add(chunks.current);
    }
    expect(utf8.decode(bytes.takeBytes()) == '${first}second', isTrue);
    expect(currentCoreAuthority, authority);
  });

  test(
    'pinned core accepts expanded subscription formats without dialing nodes',
    () async {
      final dir = await Directory.systemTemp.createTemp('seal-node-format-');
      addTearDown(() => dir.delete(recursive: true));
      const uuid = '11111111-2222-3333-4444-555555555555';
      String enc(String v) => base64Url.encode(utf8.encode(v));
      final lines = [
        'vless://$uuid@localhost:443?type=httpupgrade&security=tls&ed=1024',
        'vless://$uuid@localhost:443?type=xhttp&security=tls&mode=auto',
        'vless://$uuid@localhost:443?type=h2&security=tls&path=%2Fx',
        'hysteria://localhost:443?up=10&down=20&auth=sample',
        'hy2://sample@localhost:443?mport=8000-8010&pinSHA256=${'aa' * 32}',
        'tuic://$uuid:sample@localhost:443?sni=localhost&congestion_control=bbr',
        'tuic://sample@localhost:443?sni=localhost',
        'anytls://sample@localhost:443?sni=localhost',
        'ss://${enc('aes-256-gcm:sample')}@localhost:443?plugin=obfs-local%3Bobfs%3Dtls',
        'ss://${enc('aes-128-gcm:sample')}@localhost:443?plugin=v2ray-plugin%3Bmode%3Dwebsocket%3Btls',
        'ssr://${enc('localhost:443:origin:aes-128-cfb:plain:${enc('sample')}/?remarks=${enc('SSR')}')}',
      ];
      final nodes = setupNodes(lines.join('\n'));
      expect(nodes.length, lines.length);
      final child = await Process.start(
        File('third_party/mihomo/mihomo.exe').absolute.path,
        ['-t', '-d', dir.path, '-f', '-'],
      );
      final stdoutDone = child.stdout.drain<void>(),
          stderrDone = child.stderr.drain<void>();
      child.stdin.add(
        utf8.encode(
          jsonEncode({
            'proxies': nodes,
            'rules': ['MATCH,REJECT'],
          }),
        ),
      );
      await child.stdin.close();
      expect(await child.exitCode, 0);
      await Future.wait([stdoutDone, stderrDone]);
    },
  );
  test(
    'HTTPS bootstrap rejects untrusted TLS, follows only HTTPS, selects and reopens a saved node offline',
    () async {
      final dir = await Directory.systemTemp.createTemp('seal-bootstrap-');
      addTearDown(() => dir.delete(recursive: true));
      final cs = path.join(
        Platform.environment['SystemRoot']!,
        'Microsoft.NET',
        'Framework64',
        'v4.0.30319',
        'csc.exe',
      );
      final tool = path.join(dir.path, 'fixture.exe');
      final compile = await Process.run(cs, [
        '/nologo',
        '/out:$tool',
        path.join(Directory.current.path, 'tool', 'GuestFixtureCerts.cs'),
      ]);
      expect(compile.exitCode, 0, reason: '${compile.stdout}${compile.stderr}');
      expect((await Process.run(tool, [dir.path])).exitCode, 0);
      final tls = SecurityContext()
        ..useCertificateChain(path.join(dir.path, 'good.crt'))
        ..usePrivateKey(path.join(dir.path, 'good.key'));
      final origin = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        tls,
      );
      final relay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(relay.close);
      final tunnelHits = <String, int>{};
      serveFixtureTunnels(relay, {
        '127.0.0.1:${origin.port}': origin.port,
      }, tunnelHits);
      var gets = 0, leakedHeaders = 0;
      final clear = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var clearGets = 0;
      clear.listen((r) {
        clearGets++;
        r.response.close();
      });
      addTearDown(() => clear.close(force: true));
      origin.listen(
        (r) {
          gets++;
          if (r.headers[HttpHeaders.proxyAuthorizationHeader] != null) {
            leakedHeaders++;
          }
          if (r.uri.path == '/204') {
            r.response.statusCode = 204;
          } else if (r.uri.path == '/down') {
            r.response.statusCode = 302;
            r.response.headers.set(
              'location',
              'http://127.0.0.1:${clear.port}/no',
            );
          } else if (r.uri.path == '/redirect') {
            r.response.statusCode = 302;
            r.response.headers.set('location', '/nodes');
          } else {
            r.response.write(
              'proxies:\n  - {name: First, type: http, server: 127.0.0.1, port: 8051}\n  - {name: Second, type: http, server: 127.0.0.1, port: ${relay.port}}\n',
            );
          }
          r.response.close();
        },
        onError: (Object error) {
          if (error is! HandshakeException) throw error;
        },
      );
      addTearDown(() => origin.close(force: true));
      final box = await Hive.openBox<Object?>('bootstrap', bytes: Uint8List(0));
      addTearDown(box.close);
      String? saved;
      _Boot owner() => _Boot(box, () async => saved, (v) async {
        saved = v;
      }, dir);
      final first = owner();
      addTearDown(first.shutdown);
      publishCore(null);
      await first.load();
      final base = 'https://127.0.0.1:${origin.port}';
      await expectLater(
        first.fetchNodes('$base/nodes', NetworkMode.direct),
        throwsA(
          isA<SubscriptionFailure>().having((e) => e.code, 'code', 'tls'),
        ),
      );
      expect(gets, 0);
      // Trust only this ephemeral CA, only inside this test isolate. Never edit the Windows store.
      SecurityContext.defaultContext.setTrustedCertificates(
        path.join(dir.path, 'trusted-ca.pem'),
      );
      await expectLater(
        first.fetchNodes('$base/down', NetworkMode.direct),
        throwsA(
          isA<SubscriptionFailure>().having((e) => e.code, 'code', 'redirect'),
        ),
      );
      expect(clearGets, 0);
      final nodes = await first.fetchNodes(
        '$base/redirect',
        NetworkMode.direct,
      );
      expect(gets, 3);
      expect(leakedHeaders, 0);
      expect(first.phase, BootPhase.setup);
      expect(saved, isNull);
      expect(() => mpvProxy(base), throwsStateError);
      first.target = Uri.parse('$base/204');
      await first.apply(
        NetworkProfile(
          NetworkMode.subscription,
          address: '$base/redirect',
          nodes: nodes,
          selected: 'Second',
        ),
      );
      expect(first.phase, BootPhase.ready);
      expect(tunnelHits.values.single, 1);
      await first.shutdown();
      await origin.close(force: true);
      final next = owner();
      addTearDown(next.shutdown);
      await next.load();
      expect(next.phase, BootPhase.ready);
      expect(next.profile?.selected, 'Second');
      await next.shutdown();
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
  test(
    'pinned core verifies both listeners and tears down only its own session',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'seal-network-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final executable = File('third_party/mihomo/mihomo.exe').absolute;
      Future<CoreProcess> start() => CoreProcess.start(
        const NetworkProfile(NetworkMode.direct),
        directory,
        null,
        executable: executable,
      );
      final a = await start();
      addTearDown(a.stop);
      final b = await start();
      addTearDown(b.stop);
      expect(a.port != b.port, isTrue);
      expect(
        Uri.parse('http://${a.authority}').userInfo !=
            Uri.parse('http://${b.authority}').userInfo,
        isTrue,
      );
      await a.stop();
      await expectLater(
        Socket.connect(InternetAddress.loopbackIPv4, a.port),
        throwsA(isA<SocketException>()),
      );
      final socket = await Socket.connect(InternetAddress.loopbackIPv4, b.port);
      socket.destroy();
      await b.stop();
      expect(await directory.list().isEmpty, isTrue);
    },
  );
}
