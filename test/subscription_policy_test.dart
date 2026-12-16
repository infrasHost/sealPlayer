import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';

Future<String> _never(String url) => throw StateError('unexpected fetch');

const _nodes = '''
proxies:
  - {name: first, type: http, server: one.example, port: 8443}
  - {name: second, type: socks5, server: two.example, port: 1080, udp: true}
''';

const _config =
    '''
$_nodes
port: 1
external-controller: 0.0.0.0:9090
secret: removed
dns: {enable: true}
tun: {enable: true}
proxy-providers:
  more:
    type: inline
    payload:
      - {name: third, type: http, server: three.example, port: 443, tls: true}
proxy-groups:
  - {name: choose, type: select, proxies: [auto, backup, balance, DIRECT]}
  - {name: auto, type: url-test, proxies: [first, second], interval: 600, tolerance: 80, url: http://ignored.example}
  - {name: backup, type: fallback, proxies: [second], use: [more]}
  - {name: balance, type: load-balance, strategy: round-robin, include-all: true}
rule-providers:
  sites: {type: inline, behavior: domain, payload: ['+.example.net', foo.example.org]}
  routes: {type: inline, behavior: ipcidr, payload: ['192.0.2.0/24']}
  exact: {type: inline, behavior: classical, payload: ['DOMAIN,foo.example.com']}
rules:
  - DOMAIN,one.example,first
  - DOMAIN-SUFFIX,example.com,choose
  - DOMAIN-KEYWORD,ads,REJECT
  - IP-CIDR,203.0.113.0/24,DIRECT,no-resolve
  - IP-CIDR6,2001:db8::/32,backup,no-resolve
  - RULE-SET,sites,auto
  - RULE-SET,routes,second,no-resolve
  - RULE-SET,exact,balance
  - NETWORK,udp,REJECT-DROP
  - DST-PORT,443/8000-8080,choose
  - MATCH,choose
''';

void main() {
  test(
    'preserves nested policy and rebuilds a sanitized offline snapshot',
    () async {
      final policy = await readSubscriptionPolicy(_config, fetch: _never);
      expect(policy.nodesOnly, isFalse);
      expect(policy.skipped, 0);
      expect(policy.udpNodes, {'second'});
      expect(policy.nodes.last.containsKey('udp'), isFalse);
      expect(policy.groups['choose'], ['first', 'second', 'third']);
      expect(policy.groups['backup'], ['second', 'third']);
      expect(policy.proxyGroups.first['proxies'], [
        'auto',
        'backup',
        'balance',
        'DIRECT',
      ]);
      expect(policy.proxyGroups.last['strategy'], 'round-robin');
      expect(policy.proxyGroups[1]['tolerance'], 80);
      expect(policy.rules, hasLength(11));
      final saved = jsonEncode(policy.toJson());
      for (final forbidden in [
        'external-controller',
        'ignored.example',
        'removed',
        'dns',
        'tun',
      ]) {
        expect(saved, isNot(contains(forbidden)));
      }
      final restored = SubscriptionPolicy.decode(jsonDecode(saved));
      expect(restored.toJson(), policy.toJson());
      expect(restored.groups, policy.groups);
      expect(restored.needsGeoIp, isFalse);
      expect(restored.needsGeoSite, isFalse);
    },
  );

  test(
    'pinned mihomo accepts the generated groups, rule sets and rules',
    () async {
      final policy = await readSubscriptionPolicy(_config, fetch: _never);
      expect(policy.nodesOnly, isFalse);
      final directory = await Directory.systemTemp.createTemp('seal-policy-');
      addTearDown(() => directory.delete(recursive: true));
      final process = await Process.start(
        File('third_party/mihomo/mihomo.exe').absolute.path,
        ['-t', '-d', directory.path, '-f', '-'],
      );
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.transform(utf8.decoder).join();
      process.stdin.add(
        utf8.encode(
          jsonEncode({
            'proxies': policy.nodes,
            'proxy-groups': policy.proxyGroups,
            'rule-providers': policy.ruleProviders,
            'rules': policy.rules,
          }),
        ),
      );
      await process.stdin.close();
      expect(
        await process.exitCode,
        0,
        reason: '${await output} ${await errors}',
      );
    },
    skip: !Platform.isWindows,
  );

  test(
    'downloads proxies and rules once, retaining no paths or provider URLs',
    () async {
      final requested = <String>[];
      final policy = await readSubscriptionPolicy(
        '''
proxy-providers:
  remote: {type: http, url: https://example.test/nodes, path: ./unused.yaml}
proxy-groups:
  - {name: selected, type: select, use: [remote]}
rule-providers:
  remoteRules: {type: http, url: https://example.test/sets, behavior: classical}
  addresses: {type: http, url: https://example.test/text, format: text, behavior: ipcidr}
rules:
  - RULE-SET,addresses,DIRECT,no-resolve
  - RULE-SET,remoteRules,selected
  - GEOSITE,category-media@cn,DIRECT
  - MATCH,second
''',
        fetch: (url) async {
          requested.add(url);
          return switch (Uri.parse(url).path) {
            '/nodes' => _nodes,
            '/sets' => 'payload: ["GEOIP,CN,no-resolve"]',
            '/text' => '# Test\n192.0.2.0/24\n',
            _ => throw StateError('unexpected fetch'),
          };
        },
      );
      expect(requested, hasLength(3));
      expect(policy.groups['selected'], ['first', 'second']);
      expect(policy.ruleProviders['addresses']?['payload'], ['192.0.2.0/24']);
      expect(policy.needsGeoIp, isTrue);
      expect(policy.needsGeoSite, isTrue);
      expect(jsonEncode(policy.toJson()), isNot(contains('example.test')));
      expect(jsonEncode(policy.toJson()), isNot(contains('unused.yaml')));
    },
  );

  test('plain node and Base64 feeds keep the existing node parser', () async {
    const share = 'socks5://proxy.example:1080#solo\ninvalid://skipped';
    for (final text in [share, base64Encode(utf8.encode(share))]) {
      final policy = await readSubscriptionPolicy(text, fetch: _never);
      expect(policy.nodes.single['name'], 'solo');
      expect(policy.skipped, 1);
      expect(policy.nodesOnly, isFalse);
      expect(policy.rules, isEmpty);
    }
  });

  const mixed = '''
proxies:
  - {name: first, type: http, server: one.example, port: 8443}
  - {name: skipped, type: unsupported, server: two.example, port: 1080}
''';
  test('mixed protocols retain usable groups in the saved policy', () async {
    final policy = await readSubscriptionPolicy('''
$mixed
proxy-providers:
  extra:
    type: inline
    payload:
      - {name: second, type: http, server: three.example, port: 1080}
      - {name: omitted, type: unsupported, server: four.example, port: 8443}
proxy-groups:
  - {name: choice, type: select, proxies: [first, skipped]}
  - {name: outer, type: select, proxies: [choice, omitted, DIRECT], use: [extra]}
rules: ['MATCH,outer']
''', fetch: _never);
    expect(policy.nodesOnly, isFalse);
    expect(policy.skipped, 2);
    expect(policy.proxyGroups.first['proxies'], ['first']);
    expect(policy.proxyGroups.last['proxies'], ['choice', 'DIRECT', 'second']);
    expect(policy.groups['outer'], ['first', 'second']);
    expect(policy.rules, ['MATCH,outer']);
    final restored = SubscriptionPolicy.decode(
      jsonDecode(jsonEncode(policy.toJson())),
    );
    expect(restored.toJson(), policy.toJson());
    expect(restored.groups, policy.groups);
  });

  test('skipped nodes cannot hide invalid groups or rule targets', () async {
    for (final (members, target) in [
      ('first, skipped, unknown', 'choice'),
      ('skipped', 'choice'),
      ('first, skipped', 'skipped'),
    ]) {
      final policy = await readSubscriptionPolicy('''
$mixed
proxy-groups: [{name: choice, type: select, proxies: [$members]}]
rules: ['MATCH,$target']
''', fetch: _never);
      expect(policy.nodesOnly, isTrue);
      expect(policy.rules, isEmpty);
      expect(policy.proxyGroups, isEmpty);
    }
  });

  test('invalid rules never leave an active subset', () async {
    for (final rule in [
      'IN-USER,emby,DIRECT',
      'SUB-RULE,(MATCH),other',
      'MATCH,Seal upstream',
      'MATCH,missing',
      'MATCH,first,second',
      'RULE-SET,missing,first',
      'IP-CIDR,192.0.2.0/33,DIRECT',
      'GEOSITE,https://other.invalid/resource,first',
      'GEOIP,cn,first,other',
      'DST-PORT,90000,second',
    ]) {
      final policy = await readSubscriptionPolicy('''
$_nodes
proxy-groups: [{name: fallback, type: select, proxies: [first]}]
rules: ['DOMAIN,example.com,fallback', '$rule', 'MATCH,second']
''', fetch: _never);
      expect(policy.nodesOnly, isTrue, reason: rule);
      expect(policy.nodes, hasLength(2));
      expect(policy.rules, isEmpty);
      expect(policy.proxyGroups, isEmpty);
      expect(policy.groups, isEmpty);
      expect(policy.ruleProviders, isEmpty);
      expect(SubscriptionPolicy.decode(policy.toJson()).nodesOnly, isTrue);
    }
  });

  test('invalid group targets and cycles disable policy import', () async {
    for (final group in [
      '{name: choice, type: select, proxies: [choice]}',
      '{name: choice, type: select, proxies: [missing]}',
      '{name: first, type: select, proxies: [second]}',
      '{name: Seal upstream, type: select, proxies: [second]}',
      '{name: choice, type: select, use: [missing]}',
      '{name: choice, type: relay, proxies: [first]}',
    ]) {
      final policy = await readSubscriptionPolicy(
        '${_nodes}proxy-groups: [$group]',
        fetch: _never,
      );
      expect(policy.nodesOnly, isTrue, reason: group);
    }
  });

  test(
    'forbids insecure sources and duplicate or reserved node names',
    () async {
      for (final body in [
        'proxy-providers: {bad: {type: http, url: http://example.test}}',
        'proxy-providers: {bad: {type: file, path: unused.yaml}}',
        '${_nodes}rule-providers: {bad: {type: http, url: http://example.test}}',
        _nodes.replaceFirst('first', 'second'),
        _nodes.replaceFirst('first', 'Seal upstream'),
        _nodes.replaceFirst('first', 'DIRECT'),
      ]) {
        await expectLater(
          readSubscriptionPolicy(body, fetch: _never),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'snapshot never trusts an external rule source or forged rule target',
    () async {
      final policy = await readSubscriptionPolicy(_config, fetch: _never);
      for (final change in [
        {
          'rules': ['MATCH,Seal upstream'],
        },
        {
          'udpNodes': ['missing'],
        },
        {
          'nodes': [policy.nodes.first, policy.nodes.first],
        },
        {
          'ruleProviders': {
            'sites': {'type': 'http', 'url': 'https://example.test'},
          },
        },
        {'nodesOnly': true},
      ]) {
        expect(
          () => SubscriptionPolicy.decode({...policy.toJson(), ...change}),
          throwsFormatException,
        );
      }
    },
  );

  test('keeps local and provider node lists separate and bounded', () async {
    final policy = await readSubscriptionPolicy('''
$_nodes
proxy-providers:
  extra:
    type: inline
    payload: [{name: third, type: http, server: three.example}]
proxy-groups:
  - {name: local, type: select, include-all-proxies: true}
  - {name: remote, type: select, include-all-providers: true}
''', fetch: _never);
    expect(policy.groups['local'], ['first', 'second']);
    expect(policy.groups['remote'], ['third']);
    final providers = {
      for (var index = 0; index < 33; index++)
        'provider$index': {'type': 'http', 'url': 'https://example.test/nodes'},
    };
    await expectLater(
      readSubscriptionPolicy(
        jsonEncode({'proxy-providers': providers}),
        fetch: _never,
      ),
      throwsFormatException,
    );
  });
}
