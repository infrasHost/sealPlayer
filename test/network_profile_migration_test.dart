import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/network_profile.dart';

const _address = 'https://feed.example/profile';

Map<String, Object?> _node(String name, int port) => {
  'name': name,
  'type': 'http',
  'server': '127.0.0.1',
  'port': port,
};

Map<String, Object?> _legacy(int version) => {
  'version': version,
  'mode': 'subscription',
  'address': _address,
  'selected': 'DIRECT',
  'emby': true,
  'others': false,
};

void main() {
  test(
    'v1 preserves the selected upstream even if a generated alias exists',
    () {
      final source = {
        ..._legacy(1),
        'nodes': [_node('DIRECT', 8101), _node('Node DIRECT', 8102)],
      };
      final profile = NetworkProfile.decode(jsonEncode(source));
      expect(profile.selected, 'Node DIRECT 2');
      expect(profile.active!.lastNode, profile.selected);
      expect(profile.nodes.first['name'], profile.selected);
      expect(profile.nodes.first['port'], 8101);
      expect(profile.nodes.last['name'], 'Node DIRECT');
      expect(
        NetworkProfile.decode(profile.encode()).encode(),
        profile.encode(),
      );
      expect(
        () => NetworkProfile.decode(jsonEncode({...source, 'address': ''})),
        throwsFormatException,
      );
    },
  );

  final source = {
    ..._legacy(2),
    'group': 'Favorites',
    'feeds': [
      NetworkFeed(
        _address,
        [
          _node('Seal proxy', 8101),
          _node('DIRECT', 8102),
          _node('Seal Windows', 8103),
          _node('GLOBAL', 8104),
          _node('Stable', 8105),
          _node('REJECT', 8106),
        ],
        groups: const {
          'Favorites': ['DIRECT', 'Seal proxy', 'Stable'],
          'Node DIRECT': ['Seal Windows'],
        },
        lastNode: 'Seal proxy',
      ).toJson(),
      NetworkFeed('https://another.example/data', [
        _node('DIRECT', 8201),
      ], lastNode: 'DIRECT').toJson(),
    ],
  };

  test('v2 remaps references independently within each subscription', () {
    final profile = NetworkProfile.decode(jsonEncode(source));
    expect(profile.selected, 'Node DIRECT 2');
    expect(profile.group, 'Favorites');
    expect(profile.active!.lastNode, 'Node Seal proxy');
    expect(profile.active!.groups['Favorites'], [
      'Node DIRECT 2',
      'Node Seal proxy',
      'Stable',
    ]);
    expect(profile.active!.groups['Node DIRECT'], ['Node Seal Windows']);
    expect(profile.feeds.last.lastNode, 'Node DIRECT');
    expect(profile.feeds.last.nodes.single['name'], 'Node DIRECT');
    expect(NetworkProfile.decode(profile.encode()).encode(), profile.encode());
  });

  test('v2 direct and system ignore a stale subscription address', () {
    for (final mode in ['direct', 'system']) {
      final saved = NetworkProfile.decode(
        jsonEncode({...source, 'mode': mode, 'selected': ''}),
      );
      expect(saved.mode.name, mode);
      expect(saved.active, isNull);
      expect(saved.catalog, hasLength(2));
    }
  });

  test(
    'pinned core loads migrated nodes alongside system and internal groups',
    () async {
      final profile = NetworkProfile.decode(jsonEncode(source));
      final config = coreConfig(
        profile,
        dataPort: 8601,
        controlPort: 8602,
        password: 'test',
        secret: 'test',
        windows: (server: 'localhost:8111', bypass: ''),
      );
      final group = (config['proxy-groups'] as List).last;
      expect(group['proxies'].first, profile.selected);
      final home = await Directory.systemTemp.createTemp('seal-profile-');
      addTearDown(() => home.delete(recursive: true));
      final child = await Process.start(
        File('third_party/mihomo/mihomo.exe').absolute.path,
        ['-t', '-d', home.path, '-f', '-'],
      );
      final output = child.stdout.transform(utf8.decoder).join();
      final errors = child.stderr.transform(utf8.decoder).join();
      child.stdin.add(utf8.encode(jsonEncode(config)));
      await child.stdin.close();
      expect(
        await child.exitCode,
        0,
        reason: '${await output} ${await errors}',
      );
    },
    skip: !Platform.isWindows,
  );
}
