import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';

class _ProbeCore extends Fake implements CoreProcess {
  _ProbeCore({this.subscriptionDelay = Duration.zero});

  final Duration subscriptionDelay;
  final events = StreamController<({String level, String message})>.broadcast();
  bool unavailable = false;

  @override
  String get authority => 'seal:test@127.0.0.1:1';

  @override
  Stream<({String level, String message})> logs({String level = 'debug'}) {
    if (unavailable) throw StateError('offline');
    return Stream.multi((controller) {
      Timer(subscriptionDelay, () {
        final subscription = events.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = subscription.cancel;
        events.add((
          level: 'info',
          message:
              '[TCP] 127.0.0.1:64252 --> 127.0.0.1:1 '
              'match SubRules((IN-USER,probe)) using REJECT',
        ));
      });
    });
  }
}

void main() {
  final rejected = throwsA(
    isA<FormatException>().having(
      (error) => error.message,
      'reason',
      'ruleRejected',
    ),
  );
  final target = Uri.parse('https://192.0.2.81:8043/204');
  test('only a matching probe rejection changes a failed check', () async {
    final core = _ProbeCore();
    addTearDown(core.events.close);
    const prefix =
        '[TCP] 127.0.0.1:64253 --> 192.0.2.81:8043 '
        'match SubRules((IN-USER,probe)) using ';
    final failure = StateError('failed');
    Future<void> check(String message) => core.checkRuleProbe(target, () async {
      core.events.add((level: 'info', message: message));
      throw failure;
    });
    await expectLater(check('${prefix}REJECT'), rejected);
    await expectLater(check('${prefix}REJECT-DROP'), rejected);
    for (final line in [
      '${prefix}REJECT backup',
      '${prefix}Proxy[REJECT]',
      '${prefix}REJECT'.replaceFirst('probe', 'maintenance'),
      '${prefix}REJECT'.replaceFirst('8043', '8443'),
      '${prefix}REJECT'.replaceFirst('192.0.2.81', '192.0.2.82'),
    ]) {
      await expectLater(check(line), throwsA(same(failure)));
    }
    await core.checkRuleProbe(target, () async {
      core.events.add((level: 'info', message: '${prefix}REJECT'));
    });
    expect(core.events.hasListener, isFalse);
    await expectLater(
      core.checkRuleProbe(target, () async {
        core.events.addError(StateError('offline'));
        throw failure;
      }),
      throwsA(same(failure)),
    );
    core.unavailable = true;
    await expectLater(check('${prefix}REJECT'), throwsA(same(failure)));
    await core.checkRuleProbe(target, () async {});
  });

  test('delayed log subscription still reports probe rejection', () async {
    final core = _ProbeCore(
      subscriptionDelay: const Duration(milliseconds: 10),
    );
    addTearDown(core.events.close);
    const prefix =
        '[TCP] 127.0.0.1:64253 --> 192.0.2.81:8043 '
        'match SubRules((IN-USER,probe)) using ';
    final failure = StateError('failed');
    var probeStarted = false;
    await expectLater(
      core.checkRuleProbe(target, () async {
        probeStarted = true;
        core.events.add((level: 'info', message: '${prefix}REJECT'));
        throw failure;
      }),
      rejected,
    );
    expect(probeStarted, isTrue);
  });

  test(
    'pinned core reports probe rejection from subscription rules',
    () async {
      final temp = await Directory.systemTemp.createTemp('seal-rule-probe-');
      addTearDown(() => temp.delete(recursive: true));
      final policy = await readSubscriptionPolicy('''
proxies: [{name: Local, type: http, server: 127.0.0.1, port: 1}]
proxy-groups: [{name: Manual, type: select, proxies: [REJECT, Local]}]
rules:
  - IP-CIDR,192.0.2.82/32,Manual,no-resolve
  - MATCH,REJECT
''', fetch: (_) => throw StateError('unexpected fetch'));
      const address = 'local:test';
      final profile = NetworkProfile(
        NetworkMode.subscription,
        address: address,
        selected: 'Local',
        nodes: policy.nodes,
        feeds: [
          NetworkFeed(address, policy.nodes, policy: policy, useRules: true),
        ],
      );
      final core = await CoreProcess.start(
        profile,
        temp,
        null,
        executable: File('third_party/mihomo/mihomo.exe').absolute,
      );
      addTearDown(core.stop);
      for (final url in [target, target.replace(host: '192.0.2.82')]) {
        final client = fixedProxyClient(
          core.authority.replaceFirst('seal:', 'probe:'),
        );
        try {
          Future<void> check() async {
            final request = await client.getUrl(url);
            await (await request.close()).drain<void>();
          }

          await expectLater(
            core.checkRuleProbe(url, check, profile: profile),
            rejected,
          );
        } finally {
          client.close(force: true);
        }
      }
    },
    skip: !Platform.isWindows,
  );

  NetworkProfile sample(int port) => NetworkProfile(
    NetworkMode.subscription,
    address: 'https://feed.invalid/list',
    selected: 'One',
    nodes: [
      {'name': 'One', 'type': 'http', 'server': '127.0.0.1', 'port': port},
    ],
  );
  test(
    'LAN WebDAV goes direct before third-party routing, after Emby LAN opt-in',
    () {
      final rules =
          coreConfig(
                sample(8888),
                dataPort: 1,
                controlPort: 2,
                password: 'test',
                secret: 'test',
                windows: null,
              )['rules']
              as List;
      final lan = rules.indexOf('IP-CIDR,192.168.0.0/16,DIRECT');
      final optIn = rules.indexOf('IN-USER,emby-up,Seal proxy');
      expect(optIn, isNonNegative);
      expect(lan, greaterThan(optIn));
      expect(rules.indexOf('IN-USER,seal,Seal proxy'), greaterThan(lan));
      expect(rules.indexOf('IN-USER,emby,Seal proxy'), greaterThan(lan));
    },
  );
  test('48 route combinations keep the independent subscription on disk', () {
    for (final mode in [
      NetworkMode.direct,
      NetworkMode.system,
      NetworkMode.subscription,
    ]) {
      for (final emby in NetworkRoute.values) {
        for (final other in NetworkRoute.values) {
          final saved = sample(
            8888,
          ).withSettings(mode: mode, emby: emby, others: other);
          final copy = NetworkProfile.decode(saved.encode());
          expect(copy.selected, 'One');
          expect(copy.mode, mode);
          final config = coreConfig(
            copy,
            dataPort: 1,
            controlPort: 2,
            password: 'test',
            secret: 'test',
            windows: (server: 'localhost:8889', bypass: '*.internal'),
          );
          final rules = config['rules'] as List;
          String ruleFor(String user, NetworkRoute route) {
            final choice = route == NetworkRoute.inherit
                ? mode.name
                : route.name;
            return switch (choice) {
              'system' => 'SUB-RULE,(IN-USER,$user),Seal system',
              'direct' => 'IN-USER,$user,DIRECT',
              _ => 'IN-USER,$user,Seal proxy',
            };
          }

          expect(
            rules,
            containsAll([
              ruleFor('seal', other),
              ruleFor('emby', emby),
              ruleFor('emby-up', emby),
            ]),
          );
          expect(
            rules.any((rule) => rule.toString().contains('internal')),
            isFalse,
          );
        }
      }
    }
  });
  test('old flags migrate, unknown system policy never means direct', () {
    final legacy = jsonDecode(sample(8088).encode()) as Map<String, dynamic>;
    legacy.addAll({'version': 2, 'emby': false, 'others': true});
    final saved = NetworkProfile.decode(jsonEncode(legacy));
    expect(saved.emby, NetworkRoute.direct);
    expect(saved.others, NetworkRoute.inherit);
    expect(systemExit((server: '', bypass: '')).rules, ['MATCH,DIRECT']);
    expect(() => systemExit(null), throwsFormatException);
    expect(
      () => systemExit((server: 'http=x;https=y', bypass: '')),
      throwsFormatException,
    );
    expect(
      () => NetworkProfile.decode(
        const NetworkProfile(
          NetworkMode.direct,
          others: NetworkRoute.subscription,
        ).encode(),
      ),
      throwsFormatException,
    );
  });
  test(
    'two distinct upstreams and per-server routes run in one pinned core',
    () async {
      final temp = await Directory.systemTemp.createTemp('seal-mixed-');
      addTearDown(() => temp.delete(recursive: true));
      Future<int> upstreamPort(String label) async {
        final upstream = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(upstream.close);
        upstream.listen((socket) async {
          var header = '';
          await for (final chunk in socket) {
            header += latin1.decode(chunk);
            if (!header.contains('\r\n\r\n')) continue;
            if (header.startsWith('CONNECT ')) {
              socket.write('HTTP/1.1 200 Connection Established\r\n\r\n');
              await socket.flush();
              header = '';
              continue;
            }
            socket.write(
              'HTTP/1.1 200 OK\r\nContent-Length: ${label.length}\r\nConnection: close\r\n\r\n$label',
            );
            await socket.flush();
            break;
          }
          socket.destroy();
        });
        return upstream.port;
      }

      final builtIn = await upstreamPort('built-in'),
          system = await upstreamPort('system');
      final profile = sample(builtIn).withSettings(
        mode: NetworkMode.direct,
        emby: NetworkRoute.system,
        others: NetworkRoute.subscription,
        dns: true,
      );
      final core = await CoreProcess.start(profile, temp, (
        server: '127.0.0.1:$system',
        bypass: '*.invalid',
      ), executable: File('third_party/mihomo/mihomo.exe').absolute);
      addTearDown(core.stop);
      Future<String> read(
        bool emby, {
        NetworkRoute route = NetworkRoute.inherit,
      }) async {
        final http = fixedProxyClient(
          scopedAuthority(core.authority, emby: emby, routeOverride: route),
        );
        try {
          final request = await http.getUrl(
            Uri.parse('http://192.0.2.11/test'),
          );
          return await (await request.close()).transform(utf8.decoder).join();
        } finally {
          http.close(force: true);
        }
      }

      expect(await read(false), 'built-in');
      expect(await read(true), 'system');
      expect(await read(true, route: NetworkRoute.subscription), 'built-in');
    },
  );
}
