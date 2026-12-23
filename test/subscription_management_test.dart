@TestOn('windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/storage/network_snapshot.dart';
import 'support/fixture_tunnels.dart';

class _Boot extends NetworkBoot {
  _Boot(
    super.box,
    super.readProfile,
    super.saveProfile,
    super.directory,
    this.probeTarget, {
    required super.isPlaying,
  });
  @override
  final Uri probeTarget;
  @override
  Future<CoreProcess> launch(NetworkProfile p) => CoreProcess.start(
    p,
    directory,
    null,
    executable: File('third_party/mihomo/mihomo.exe').absolute,
  );
}

void main() {
  test(
    'production maintenance path: refresh every enabled feed, defer, verify same-group replacement and keep old on failure',
    () async {
      final tmp = await Directory.systemTemp.createTemp('seal-feed-');
      addTearDown(() => tmp.delete(recursive: true));
      final tool = p.join(tmp.path, 'cert.exe');
      expect(
        (await Process.run(
          p.join(
            Platform.environment['SystemRoot']!,
            'Microsoft.NET',
            'Framework64',
            'v4.0.30319',
            'csc.exe',
          ),
          [
            '/nologo',
            '/out:$tool',
            p.join(Directory.current.path, 'tool', 'GuestFixtureCerts.cs'),
          ],
        )).exitCode,
        0,
      );
      expect(
        (await Process.run(tool, [tmp.path, 'business-fixture'])).exitCode,
        0,
      );
      SecurityContext.defaultContext.setTrustedCertificates(
        p.join(tmp.path, 'trusted-ca.pem'),
      );
      final origin = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        SecurityContext()
          ..useCertificateChain(p.join(tmp.path, 'good.crt'))
          ..usePrivateKey(p.join(tmp.path, 'good.key')),
      );
      addTearDown(() => origin.close(force: true));
      final a = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
          b = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(a.close);
      addTearDown(b.close);
      final h = '192.0.2.81:${origin.port}',
          hits = <String, int>{},
          ah = <String, int>{},
          bh = <String, int>{};
      serveFixtureTunnels(a, {h: origin.port}, ah);
      serveFixtureTunnels(b, {h: origin.port}, bh);
      Map<String, Object?> node(String name, int port) => {
        'type': 'http',
        'server': '127.0.0.1',
        'port': port,
        'name': name,
      };
      final first = node('A', a.port), second = node('B', b.port);
      String doc(List<Map<String, Object?>> nodes, {bool group = true}) =>
          jsonEncode({
            'proxies': nodes,
            if (group)
              'proxy-groups': [
                {
                  'type': 'fallback',
                  'name': 'G',
                  'proxies': [for (final n in nodes) n['name']],
                  'url': 'https://ignored.invalid',
                },
              ],
          });
      var body = doc([second]), leaks = 0, probeOK = true;
      final held = Completer<HttpRequest>();
      origin.listen((r) {
        final path = r.uri.path;
        if (path == '/held') {
          held.complete(r);
          return;
        }
        hits.update(path, (n) => n + 1, ifAbsent: () => 1);
        if ([
          'authorization',
          'proxy-authorization',
          'x-emby-token',
          'x-emby-authorization',
          'cookie',
        ].any((k) => r.headers[k] != null)) {
          leaks++;
        }
        if (path == '/denied') {
          r.response.statusCode = 403;
          r.response.write('not for display');
        } else if (path == '/204') {
          r.response.statusCode = probeOK ? 204 : 503;
        } else if (path == '/custom') {
          r.response.statusCode = 204;
        } else {
          r.response.headers.set('content-encoding', 'gzip');
          r.response.headers.set(
            'subscription-userinfo',
            'upload=100; download=1000; total=5000; expire=1800000000',
          );
          r.response.add(
            gzip.encode(utf8.encode(path == '/other' ? doc([second]) : body)),
          );
        }
        r.response.close();
      });
      final url = 'https://$h/feed',
          other = 'https://$h/other',
          disabled = 'https://$h/disabled';
      final book = [
        NetworkFeed(
          url,
          [first, second],
          groups: {
            'G': ['A', 'B'],
          },
        ),
        NetworkFeed(other, [first]),
        NetworkFeed(disabled, [first], enabled: false),
      ];
      final snap = NetworkSnapshot(tmp);
      await snap.write(
        NetworkProfile(
          NetworkMode.subscription,
          address: url,
          nodes: [first, second],
          selected: 'A',
          feeds: book,
          group: 'G',
          others: NetworkRoute.direct,
        ).encode(),
      );
      final box = await Hive.openBox<Object?>('sub-mgmt', bytes: Uint8List(0));
      addTearDown(box.close);
      var playing = true, failSave = false;
      final boot = _Boot(
        box,
        snap.read,
        (s) async {
          if (failSave) throw StateError('write');
          await snap.write(s);
        },
        tmp,
        Uri.parse('https://$h/204'),
        isPlaying: () => playing,
      );
      addTearDown(boot.shutdown);
      await boot.load();
      final original = currentCoreAuthority;
      await boot.choose(boot.profile!.active!, 'B', 'G');
      expect(boot.profile!.selected, 'B');
      expect((await boot.groupStatus())['Seal proxy'], 'B');
      expect(currentCoreAuthority == original, isTrue);
      await boot.choose(boot.profile!.active!, 'A', 'G');
      expect(boot.profile!.selected, 'A');
      final old = currentCoreAuthority;
      await boot.refreshDue();
      expect(hits['/feed'], 1);
      expect(hits['/other'], 1);
      expect(hits['/disabled'], isNull);
      expect(boot.profile!.selected, 'A');
      expect(currentCoreAuthority == old, isTrue);
      playing = false;
      await boot.refreshDue();
      expect(boot.profile!.selected, 'B');
      expect(boot.notice, 'replaced');
      expect(boot.profile!.active!.usedBytes, 1100);
      expect(boot.profile!.active!.totalBytes, 5000);
      expect(boot.profile!.active!.expires, 1800000000000);
      expect(bh[h], greaterThan(0));
      expect(ah[h], greaterThan(0));
      expect(hits['/204'], greaterThan(0));
      expect(currentCoreAuthority != old, isTrue);
      final promoted = await snap.read(), authority = currentCoreAuthority;
      await expectLater(
        boot.saveFeed('https://$h/denied?private=redacted', ''),
        throwsA(anything),
      );
      expect(boot.notice, 'http:403');
      expect(await snap.read() == promoted, isTrue);
      expect(currentCoreAuthority == authority, isTrue);
      Future<void> refused(String code) async {
        await expectLater(
          boot.refreshFeed(boot.profile!.catalog.first),
          throwsA(anything),
        );
        expect(boot.notice, code);
        expect((await snap.read()) == promoted, isTrue);
        expect(currentCoreAuthority == authority, isTrue);
      }

      body = doc([first], group: false);
      await refused('missing');
      body = 'proxies: []';
      await refused('nodes');
      body = '${doc([first])}${' ' * (2 * 1024 * 1024)}';
      await refused('size');
      body = doc([first]);
      probeOK = false;
      await refused('missing');
      probeOK = true;
      failSave = true;
      await refused('save');
      failSave = false;
      expect(boot.profile!.selected, 'B');
      expect(leaks, 0);
      expect(hits['/disabled'], isNull);
      final saved = boot.profile!;
      await boot.configure(saved.withSettings(hours: 0));
      final count = Map.of(hits);
      await boot.refreshDue();
      expect(hits, count);
      for (final embyFirst in [true, false]) {
        await boot.configure(
          boot.profile!.withSettings(
            mode: NetworkMode.subscription,
            emby: NetworkRoute.subscription,
            others: NetworkRoute.subscription,
          ),
        );
        probeOK = false;
        final beforeProbe = hits['/204'];
        await boot.configure(
          boot.profile!.withSettings(
            mode: embyFirst ? null : NetworkMode.direct,
            emby: embyFirst ? NetworkRoute.direct : null,
          ),
        );
        await boot.configure(
          boot.profile!.withSettings(
            mode: NetworkMode.direct,
            emby: NetworkRoute.direct,
          ),
        );
        expect(boot.profile!.others, NetworkRoute.subscription);
        await box.put('servers', '[{"routeOverride":"subscription"}]');
        await boot.configure(
          boot.profile!.withSettings(others: NetworkRoute.direct),
        );
        expect(hits['/204'], beforeProbe);
        expect(boot.profile!.selected, 'B');
        final beforeAdding = await snap.read();
        await expectLater(
          boot.configure(
            boot.profile!.withSettings(emby: NetworkRoute.subscription),
          ),
          throwsA(isA<SubscriptionFailure>()),
        );
        expect(boot.notice, 'probe');
        expect(await snap.read(), beforeAdding);
        await box.delete('servers');
        probeOK = true;
      }
      await box.put('servers', '[{"routeOverride":"subscription"}]');
      final beforeRefresh = currentCoreAuthority, previous = await snap.read();
      body = doc([first, second]);
      probeOK = false;
      await expectLater(
        boot.refreshFeed(
          boot.profile!.active!,
          rescue: NetworkMode.subscription,
          automatic: true,
        ),
        throwsA(isA<SubscriptionFailure>()),
      );
      expect(boot.notice, 'probe');
      expect(currentCoreAuthority == beforeRefresh, isTrue);
      expect(await snap.read() == previous, isTrue);
      await box.delete('servers');
      probeOK = true;
      await boot.configure(
        boot.profile!.withSettings(
          mode: NetworkMode.subscription,
          emby: NetworkRoute.inherit,
        ),
      );
      String grouped(List<String> choices, {bool reject = false}) =>
          jsonEncode({
            'proxies': [first, second],
            'proxy-groups': [
              {'name': 'Manual', 'type': 'select', 'proxies': choices},
            ],
            'rules': [
              'DOMAIN,example.test,Manual',
              reject ? 'MATCH,REJECT' : 'MATCH,Manual',
            ],
          });
      body = grouped(['A', 'B']);
      await boot.refreshFeed(boot.profile!.active!);
      await boot.choose(boot.profile!.active!, 'A', '');
      final oldClient = fixedProxyClient(
        scopedAuthority(currentCoreAuthority, emby: true),
      );
      addTearDown(() => oldClient.close(force: true));
      final pending = await oldClient.getUrl(Uri.parse('https://$h/held'));
      final disconnected = expectLater(
        pending.close().timeout(const Duration(seconds: 8)),
        throwsA(isA<IOException>()),
      );
      await held.future.timeout(const Duration(seconds: 4));
      final throughA = ah[h], throughB = bh[h]!;
      final changed = routeChanges.first;
      await boot.selectGroup('Manual', 'B');
      expect((await changed).selected, 'Manual');
      expect(await boot.groupStatus(), containsPair('Seal proxy', 'Manual'));
      expect(await boot.groupStatus(), containsPair('Manual', 'B'));
      expect(boot.effectiveLeafNode, 'B');
      await disconnected;
      final newClient = fixedProxyClient(
        scopedAuthority(currentCoreAuthority, emby: true),
      );
      addTearDown(() => newClient.close(force: true));
      final request = await newClient.getUrl(Uri.parse('https://$h/204'));
      expect((await request.close()).statusCode, 204);
      expect(ah[h], throughA);
      expect(bh[h], throughB + 1);
      await boot.choose(boot.profile!.active!, 'A', '');
      final beforeA = ah[h], beforeB = bh[h]!;
      await boot.configure(boot.profile!.withSettings(ruleMode: true));
      expect(ah[h], beforeA);
      expect(bh[h], greaterThan(beforeB));
      expect((await boot.groupStatus())['Manual'], 'B');
      final config = coreConfig(
        boot.profile!,
        dataPort: 1,
        controlPort: 2,
        password: 'test',
        secret: 'test',
      );
      expect(
        config['rules'],
        contains('SUB-RULE,(IN-USER,maintenance),Seal rules'),
      );
      expect(config['rules'], contains('SUB-RULE,(IN-USER,probe),Seal rules'));
      await boot.configure(
        boot.profile!.withSettings(probeUrl: 'https://$h/custom'),
      );
      final oldUrlCount = hits['/custom'];
      expect(oldUrlCount, greaterThan(0));
      await boot.configure(boot.profile!.withSettings(probeUrl: defaultProbe));
      expect(hits['/custom'], oldUrlCount);
      final beforeMissing = currentCoreAuthority;
      body = grouped(['A', 'B'], reject: true);
      await expectLater(
        boot.refreshFeed(boot.profile!.active!),
        throwsA(isA<SubscriptionFailure>()),
      );
      expect(boot.notice, 'ruleRejected');
      expect(currentCoreAuthority, beforeMissing);
      body = grouped(['A']);
      await expectLater(
        boot.refreshFeed(boot.profile!.active!, automatic: true),
        throwsA(isA<SubscriptionFailure>()),
      );
      expect(boot.notice, 'staleSelection');
      expect(currentCoreAuthority == beforeMissing, isTrue);
      expect((await boot.groupStatus())['Manual'], 'B');
      final prompts = <List<String>>[];
      await boot.refreshFeed(
        boot.profile!.active!,
        confirmReset: (groups) async {
          prompts.add(groups);
          return true;
        },
      );
      expect(prompts, [
        ['Manual'],
      ]);
      expect(boot.profile!.active!.selections, isEmpty);
      expect((await boot.groupStatus())['Manual'], 'A');
      await boot.configure(boot.profile!.withSettings(ruleMode: false));
      await boot.selectGroup('Manual', 'A');
      await boot.choose(boot.profile!.active!, 'A', '');
      body = doc([first, second], group: false);
      await boot.refreshFeed(boot.profile!.active!, automatic: true);
      expect(boot.profile!.active!.selections, isEmpty);
      expect(boot.profile!.selected, 'A');
      await boot.configure(
        boot.profile!.withSettings(mode: NetworkMode.direct, address: ''),
      );
      await boot.removeFeed(boot.profile!.catalog.first);
      expect(boot.profile!.catalog.length, 2);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
