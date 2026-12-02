@TestOn('windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/net/local_panel.dart';
import 'package:sealplayer2/core/net/panel_assets.dart';

class _Owner extends NetworkBoot {
  _Owner(super.box, super.readProfile, super.saveProfile, super.directory);
  late CoreProcess running;
  @override
  Future<CoreProcess> launch(NetworkProfile p) async =>
      running = await CoreProcess.start(
        p,
        directory,
        null,
        executable: File('third_party/mihomo/mihomo.exe').absolute,
      );
}

void main() {
  test(
    'real controller: pairing, anonymous connections, scoped operations and independent shutdown',
    () async {
      final dir = await Directory.systemTemp.createTemp('seal-panel-');
      addTearDown(() => dir.delete(recursive: true));
      final box = await Hive.openBox<Object?>('panel', bytes: Uint8List(0));
      addTearDown(box.close);
      final boot = _Owner(
        box,
        () async => const NetworkProfile(NetworkMode.direct).encode(),
        (_) async {},
        dir,
      );
      addTearDown(boot.shutdown);
      await boot.load();
      final authority = currentCoreAuthority,
          bundle = File('third_party/metacubexd/ui.tgz');
      var opens = 0;
      Future<void> open() => boot.openPanel(
        bundle: bundle,
        launchBrowser: (u) async {
          expect(u.hasQuery || u.hasFragment || u.userInfo.isNotEmpty, false);
          opens++;
        },
      );
      await open();
      expect(opens, 0);
      await boot.enablePanel(true);
      expect(boot.panel, isNull);
      await open();
      expect(opens, 1);
      final panel = boot.panel!, origin = panel.origin;
      final http = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => http.close(force: true));
      String? key;
      Future<(int, String)> call(
        String endpoint, {
        String method = 'GET',
        String? body,
        String? sender,
        bool auth = true,
        String? host,
      }) async {
        final r = await http.openUrl(method, Uri.parse('$origin$endpoint'));
        if (sender != null) r.headers.set('origin', sender);
        if (auth && key != null) r.headers.set('authorization', 'Bearer $key');
        if (host != null) r.headers.set('host', host);
        if (body != null) r.write(body);
        final res = await r.close();
        return (res.statusCode, await utf8.decoder.bind(res).join());
      }

      expect((await call('/api/version')).$1, 401);
      expect(
        (await call(
          '/pair',
          method: 'POST',
          body: panel.pairingCode,
          sender: 'http://other.invalid',
        )).$1,
        403,
      );
      final paired = await call(
        '/pair',
        method: 'POST',
        sender: origin,
        body: panel.pairingCode,
      );
      expect(paired.$1, 200);
      key = paired.$2;
      expect(key.length, 32);
      expect(panel.pairingCode, isNull);
      expect((await call('/api/version')).$1, 200);
      expect((await call('/api/version', host: 'elsewhere.invalid')).$1, 403);
      for (final path in ['/api/configs', '/api/restart', '/api/connections']) {
        expect((await call(path, method: 'DELETE', sender: origin)).$1, 404);
      }
      expect((await call('/sw.js')).$1, 404);
      for (final request in [
        ('PATCH', '/api/configs'),
        ('PUT', '/api/configs'),
        ('POST', '/api/upgrade'),
        ('PUT', '/api/providers/proxies/global'),
      ]) {
        expect(
          (await call(request.$2, method: request.$1, sender: origin)).$1,
          404,
        );
      }
      await expectLater(
        WebSocket.connect(
          '${origin.replaceFirst('http:', 'ws:')}/api/logs',
          protocols: ['seal-panel', key],
          headers: {'Origin': 'http://other.invalid'},
        ),
        throwsA(isA<WebSocketException>()),
      );
      final fake = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => fake.close(force: true));
      final started = Completer<void>(), release = Completer<void>();
      fake.listen((r) async {
        if (!started.isCompleted) started.complete();
        await release.future;
        try {
          r.response.write('ok');
          await r.response.close();
        } on Object {
          /* interrupted */
        }
      });
      final client = fixedProxyClient(scopedAuthority(authority, emby: true));
      addTearDown(() => client.close(force: true));
      final pending = () async {
        try {
          final req = await client.getUrl(
            Uri.parse('http://127.0.0.1:${fake.port}/private-fixture-path'),
          );
          await (await req.close()).drain<void>();
        } on Object {
          /* targeted disconnect */
        }
      }();
      await started.future.timeout(const Duration(seconds: 4));
      final ws = await WebSocket.connect(
        '${origin.replaceFirst('http:', 'ws:')}/api/connections',
        protocols: ['seal-panel', key],
        headers: {'Origin': origin},
      );
      final it = StreamIterator(ws);
      expect(await it.moveNext().timeout(const Duration(seconds: 5)), isTrue);
      final raw = it.current as String;
      expect(
        raw.contains('private-fixture-path') ||
            raw.contains('127.0.0.1') ||
            raw.contains('inboundUser'),
        false,
      );
      final entries = jsonDecode(raw)['connections'] as List;
      expect(entries.length, 1);
      expect(entries.single['metadata']['host'], 'Emby');
      final id = entries.single['id'];
      expect(
        (await call(
          '/api/connections/$id',
          method: 'DELETE',
          sender: origin,
        )).$1,
        204,
      );
      await pending.timeout(const Duration(seconds: 5));
      release.complete();
      await boot.stopPanel();
      expect(await it.moveNext().timeout(const Duration(seconds: 5)), false);
      expect(boot.running.alive, isTrue);
      expect(currentCoreAuthority == authority, isTrue);
      await expectLater(call('/api/version'), throwsA(isA<SocketException>()));
      await open();
      expect(
        (await http.getUrl(Uri.parse('${boot.panel!.origin}/api/version')).then(
          (r) {
            r.headers.set('Authorization', 'Bearer $key');
            return r.close();
          },
        )).statusCode,
        401,
      );
      await boot.enablePanel(false);
      expect(boot.panel, isNull);
      expect(boot.running.alive, isTrue);
      final assets = await PanelAssets.load(bundle);
      final expires = await LocalPanel.start(
        assets: assets,
        core: boot.running,
        nodes: const [],
        selected: '',
        select: (_) async {},
        measure: (_) async => 0,
        onChange: () {},
        lifetime: const Duration(milliseconds: 60),
      );
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(expires.active, false);
      expect(expires.pairingCode, isNull);
      await boot.enablePanel(true);
      await open();
      final previous = boot.panel!, oldCore = boot.running;
      await oldCore.stop();
      final deadline = DateTime.now().add(const Duration(seconds: 8));
      while ((identical(boot.running, oldCore) ||
              boot.phase != BootPhase.ready) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(boot.running != oldCore && boot.running.alive, true);
      expect(previous.active, false);
      expect(
        boot.panel,
        isNull,
        reason: 'automatic core recovery never opens a panel',
      );
      await open();
      final last = boot.panel!;
      await boot.shutdown();
      expect(last.active, false);
      expect(boot.panel, isNull);
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
  test(
    'official metacubexd rendered in disposable headless Edge',
    () async {
      final dir = await Directory.systemTemp.createTemp('seal-panel-browser-');
      addTearDown(() => dir.delete(recursive: true));
      final core = await CoreProcess.start(
        const NetworkProfile(NetworkMode.direct),
        dir,
        null,
        executable: File('third_party/mihomo/mihomo.exe').absolute,
      );
      addTearDown(core.stop);
      final panel = await LocalPanel.start(
        assets: await PanelAssets.load(File('third_party/metacubexd/ui.tgz')),
        core: core,
        nodes: ['Fixture'],
        selected: 'Fixture',
        select: (_) async {},
        measure: (_) async => 5,
        onChange: () {},
      );
      addTearDown(panel.stop);
      final proc = await Process.start('python', [
        '-I',
        '-X',
        'utf8',
        'tool/panel_browser_smoke.py',
      ]);
      proc.stdin.writeln(jsonEncode([panel.origin, panel.pairingCode]));
      await proc.stdin.close();
      final output = proc.stdout.transform(utf8.decoder).join();
      final err = proc.stderr.drain<void>();
      final code = await proc.exitCode;
      await err;
      final summary = await output;
      expect(code, 0, reason: summary);
      expect(summary, contains('Official overview rendered'));
    },
    skip: Platform.environment['SEAL_PANEL_BROWSER'] != '1',
    timeout: const Timeout(Duration(seconds: 80)),
  );
}
