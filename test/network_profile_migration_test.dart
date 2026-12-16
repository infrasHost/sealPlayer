import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';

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

  test(
    'legacy aliases survive refresh and restart without changing DIRECT',
    () async {
      final nodes = [_node('DIRECT', 8101), _node('Node DIRECT', 8102)];
      final saved = NetworkProfile.decode(
        jsonEncode({..._legacy(1), 'nodes': nodes}),
      );
      var previous = NetworkProfile.decode(saved.encode()).active!;
      final body = jsonEncode({
        'proxies': [
          {...nodes.first, 'udp': true},
          nodes.last,
        ],
        'proxy-groups': [
          {'name': 'all', 'type': 'select', 'include-all': true},
          {
            'name': 'choice',
            'type': 'select',
            'proxies': ['DIRECT', 'all'],
          },
        ],
        'rules': ['DOMAIN,example.org,DIRECT', 'MATCH,choice'],
      });
      for (var iteration = 0; iteration < 2; iteration++) {
        final policy = await readSubscriptionPolicy(
          body,
          fetch: (_) => throw StateError('unexpected fetch'),
          previous: previous,
        );
        expect(policy.nodes.first['name'], 'Node DIRECT 2');
        expect(policy.udpNodes, {'Node DIRECT 2'});
        expect(policy.groups['all'], ['Node DIRECT 2', 'Node DIRECT']);
        expect(policy.proxyGroups.last['proxies'], ['DIRECT', 'all']);
        expect(policy.rules, ['DOMAIN,example.org,DIRECT', 'MATCH,choice']);
        final refreshed = NetworkFeed(
          _address,
          policy.nodes,
          policy: policy,
          groups: policy.groups,
          legacyAliases: policy.legacyAliases,
        );
        final updated = saved.withSettings(feeds: [refreshed]);
        previous = NetworkProfile.decode(updated.encode()).active!;
        expect(previous.lastNode, 'Node DIRECT 2');
      }
    },
  );

  test(
    'legacy aliases do not admit unknown nodes or name collisions',
    () async {
      final node = _node('DIRECT', 8101);
      final previous = NetworkProfile.decode(
        jsonEncode({
          ..._legacy(1),
          'nodes': [node],
        }),
      ).active!;
      for (final proxies in [
        [_node('DIRECT', 8201)],
        [node, _node('REJECT', 8101)],
        [node, _node('Node DIRECT', 8102)],
      ]) {
        await expectLater(
          readSubscriptionPolicy(
            jsonEncode({'proxies': proxies}),
            fetch: (_) => throw StateError('unexpected fetch'),
            previous: previous,
          ),
          throwsFormatException,
        );
      }
      expect(
        () => NetworkFeed.decode({
          ...previous.toJson(),
          'legacyAliases': {'REJECT': 'Node DIRECT'},
        }),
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

  test('only recorded group members use their migrated alias', () async {
    final saved = NetworkProfile.decode(jsonEncode(source));
    final body = jsonEncode({
      'proxies': [_node('DIRECT', 8102), _node('Seal proxy', 8101)],
      'proxy-groups': [
        {
          'name': 'Favorites',
          'type': 'select',
          'proxies': ['DIRECT', 'Seal proxy'],
        },
        {
          'name': 'new',
          'type': 'select',
          'proxies': ['DIRECT', 'Favorites'],
        },
      ],
      'rules': ['DOMAIN,example.org,DIRECT', 'MATCH,Favorites'],
    });
    var previous = saved.active!;
    for (var iteration = 0; iteration < 2; iteration++) {
      final policy = await readSubscriptionPolicy(
        body,
        fetch: (_) => throw StateError('unexpected fetch'),
        previous: previous,
      );
      expect(policy.proxyGroups.first['proxies'], [
        'Node DIRECT 2',
        'Node Seal proxy',
      ]);
      expect(policy.proxyGroups.last['proxies'], ['DIRECT', 'Favorites']);
      expect(policy.rules.first, 'DOMAIN,example.org,DIRECT');
      previous = NetworkFeed.decode(
        NetworkFeed(
          _address,
          policy.nodes,
          policy: policy,
          legacyAliases: policy.legacyAliases,
        ).toJson(),
      );
    }
  });

  test(
    'old snapshots without alias metadata require one exact match',
    () async {
      final node = _node('DIRECT', 8101);
      final body = jsonEncode({
        'proxies': [node],
      });
      Future<SubscriptionPolicy> refresh(List<Map<String, Object?>> nodes) =>
          readSubscriptionPolicy(
            body,
            fetch: (_) => throw StateError('unexpected fetch'),
            previous: NetworkFeed(_address, nodes),
          );
      final alias = _node('Node DIRECT', 8101);
      expect((await refresh([alias])).legacyAliases, {'DIRECT': 'Node DIRECT'});
      await expectLater(
        refresh([alias, _node('Node DIRECT 2', 8101)]),
        throwsFormatException,
      );
      await expectLater(
        refresh([
          {...alias, 'tls': true},
        ]),
        throwsFormatException,
      );
    },
  );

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
