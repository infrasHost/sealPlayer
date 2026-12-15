import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_profile.dart';

void main() {
  NetworkProfile sample(int port) => NetworkProfile(
    NetworkMode.subscription,
    address: 'https://feed.invalid/list',
    selected: 'One',
    nodes: [
      {'name': 'One', 'type': 'http', 'server': '127.0.0.1', 'port': port},
    ],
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
