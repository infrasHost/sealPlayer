import 'dart:convert';
import 'dart:io';

import 'setup_nodes.dart';

const profileStorageKey = 'mihomo.profile.v1';

enum NetworkMode { direct, system, manual, subscription }

/// Only stored inside the encrypted network snapshot, never in user backups.
class NetworkFeed {
  const NetworkFeed(
    this.url,
    this.nodes, {
    this.label = '',
    this.groups = const {},
    this.enabled = true,
    this.updated = 0,
    this.skipped = 0,
  });
  final String url, label;
  final List<Map<String, Object?>> nodes;
  final Map<String, List<String>> groups;
  final bool enabled;
  final int updated, skipped;
  NetworkFeed edit({String? label, bool? enabled}) => NetworkFeed(
    url,
    nodes,
    label: label ?? this.label,
    groups: groups,
    enabled: enabled ?? this.enabled,
    updated: updated,
    skipped: skipped,
  );
  Map<String, Object?> toJson() => {
    'url': url,
    'label': label,
    'nodes': nodes,
    'groups': groups,
    'enabled': enabled,
    'updated': updated,
    'skipped': skipped,
  };
  factory NetworkFeed.decode(Map j) {
    final url = j['url'] as String;
    final nodes = savedNodes(jsonEncode(j['nodes']));
    final names = nodes.map((n) => n['name']).toSet();
    final groups = {
      for (final e in (j['groups'] as Map).entries)
        e.key as String: List<String>.from(e.value as List),
    };
    if (!validSubscriptionUrl(url) ||
        groups.values.any((g) => g.any((n) => !names.contains(n)))) {
      throw const FormatException('feed');
    }
    return NetworkFeed(
      url,
      nodes,
      label: j['label'] as String,
      groups: groups,
      enabled: j['enabled'] as bool,
      updated: j['updated'] as int,
      skipped: j['skipped'] as int,
    );
  }
}

class NetworkProfile {
  const NetworkProfile(
    this.mode, {
    this.address = '',
    this.nodes = const [],
    this.selected = '',
    this.emby = true,
    this.others = true,
    this.feeds = const [],
    this.group = '',
    this.hours = 24,
  });
  final List<NetworkFeed> feeds;
  final String group;
  final int hours;
  List<NetworkFeed> get catalog =>
      feeds.isEmpty && mode == NetworkMode.subscription
      ? [NetworkFeed(address, nodes)]
      : feeds;
  NetworkProfile withSettings({
    List<NetworkFeed>? feeds,
    int? hours,
    bool? emby,
    bool? others,
    NetworkMode? mode,
    String? address,
    String? selected,
    String? group,
  }) {
    final all = feeds ?? catalog,
        m = mode ?? this.mode,
        url = address ?? this.address;
    final feed = m == NetworkMode.subscription
        ? all.firstWhere((f) => f.url == url)
        : null;
    return NetworkProfile(
      m,
      address: url,
      nodes: feed?.nodes ?? const [],
      selected: feed == null ? '' : selected ?? this.selected,
      group: feed == null ? '' : group ?? this.group,
      feeds: all,
      hours: hours ?? this.hours,
      emby: emby ?? this.emby,
      others: others ?? this.others,
    );
  }

  final NetworkMode mode;
  final String address, selected;
  final List<Map<String, Object?>> nodes;
  final bool emby, others;

  String encode() => jsonEncode({
    'version': 2,
    'feeds': catalog.map((f) => f.toJson()).toList(),
    'group': group,
    'hours': hours,
    'mode': mode.name,
    'address': address,
    'selected': selected,
    'emby': emby,
    'others': others,
  });
  factory NetworkProfile.decode(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (![1, 2].contains(j['version'])) throw const FormatException('profile');
    final mode = NetworkMode.values.byName(j['mode'] as String);
    final feeds = j['version'] == 2
        ? [for (final f in j['feeds'] as List) NetworkFeed.decode(f as Map)]
        : <NetworkFeed>[];
    final hours = j['hours'] as int? ?? 24;
    if (feeds.length > 32 ||
        feeds.map((f) => f.url).toSet().length != feeds.length ||
        hours < 0 ||
        hours > 720) {
      throw const FormatException('profile');
    }
    final nodes = mode != NetworkMode.subscription
        ? <Map<String, Object?>>[]
        : j['version'] == 1
        ? savedNodes(jsonEncode(j['nodes']))
        : feeds.firstWhere((f) => f.url == j['address']).nodes;
    final p = NetworkProfile(
      mode,
      address: j['address'] as String,
      selected: j['selected'] as String,
      nodes: nodes,
      feeds: feeds,
      hours: hours,
      group: j['group'] as String? ?? '',
      emby: j['emby'] as bool,
      others: j['others'] as bool,
    );
    if (mode == NetworkMode.subscription &&
        (!validSubscriptionUrl(p.address) ||
            !nodes.any((n) => n['name'] == p.selected))) {
      throw const FormatException('profile');
    }
    if (mode == NetworkMode.manual) upstream(p.address);
    return p;
  }
}

bool validSubscriptionUrl(String text) {
  final u = Uri.tryParse(text);
  return u != null &&
      u.scheme == 'https' &&
      u.host.isNotEmpty &&
      !u.authority.contains('@') &&
      u.port > 0 &&
      u.port <= 65535 &&
      !text.contains(RegExp(r'[\s\\]')) &&
      !u.hasFragment;
}

Map<String, Object?> upstream(String input) {
  final u = Uri.tryParse(input.contains('://') ? input : 'http://$input');
  if (u == null ||
      input.trim().isEmpty ||
      input.contains(RegExp(r'[\s\\;]')) ||
      !{'http', 'https'}.contains(u.scheme) ||
      u.host.isEmpty ||
      u.port < 1 ||
      u.port > 65535 ||
      u.hasQuery ||
      u.hasFragment ||
      !(u.path.isEmpty || u.path == '/')) {
    throw const FormatException('upstream');
  }
  final pair = u.userInfo.split(':');
  return {
    'name': 'Seal upstream',
    'type': 'http',
    'server': u.host,
    'port': u.port,
    if (u.scheme == 'https') 'tls': true,
    if (u.userInfo.isNotEmpty) 'username': Uri.decodeComponent(pair.first),
    if (pair.length > 1)
      'password': Uri.decodeComponent(pair.skip(1).join(':')),
  };
}

// Return only expressions with a faithful translation. Unrepresentable Windows rules require an explicit different choice.
List<String> bypassRules(String bypass) {
  final rules = <String>[];
  for (final v
      in bypass
          .split(';')
          .map((v) => v.trim().toLowerCase())
          .where((v) => v.isNotEmpty)) {
    if (v == '<local>') {
      rules.add(r'DOMAIN-REGEX,^[^.]+$,DIRECT');
      continue;
    }
    if (v == '*') {
      rules.add('MATCH,DIRECT');
      continue;
    }
    if (!RegExp(r'^[a-z0-9.*_-]+$').hasMatch(v)) {
      throw const FormatException('bypass');
    }
    final ip = InternetAddress.tryParse(v);
    if (ip != null) {
      rules.add('IP-CIDR,$v/32,DIRECT,no-resolve');
    } else if (RegExp(r'^[\d.*]+$').hasMatch(v)) {
      // Numeric trailing wildcards: 10.*, 192.168.*, 172.16.1.*.
      final parts = v.split('.');
      final n = parts.indexOf('*');
      if (n < 1 ||
          n > 3 ||
          parts.length != n + 1 ||
          parts.skip(n).any((s) => s != '*') ||
          parts
              .take(n)
              .any(
                (s) =>
                    int.tryParse(s) == null ||
                    int.parse(s) > 255 ||
                    int.parse(s).toString() != s,
              )) {
        throw const FormatException('bypass');
      }
      rules.add(
        'IP-CIDR,${[...parts.take(n), ...List.filled(4 - n, '0')].join('.')}/${8 * n},DIRECT,no-resolve',
      );
      rules.add(
        'DOMAIN-REGEX,^${RegExp.escape(v).replaceAll(r'\*', '.*')}\$,DIRECT',
      );
    } else if (v.contains('*')) {
      rules.add(
        'DOMAIN-REGEX,^${RegExp.escape(v).replaceAll(r'\*', '.*')}\$,DIRECT',
      );
    } else {
      rules.add('DOMAIN,$v,DIRECT');
    }
  }
  return rules;
}

bool _loop(String host) =>
    host.toLowerCase() == 'localhost' ||
    (InternetAddress.tryParse(host)?.isLoopback ?? false);

Map<String, Object?> coreConfig(
  NetworkProfile p, {
  required int dataPort,
  required int controlPort,
  required String password,
  required String secret,
  ({String server, String bypass})? windows,
}) {
  Map<String, Object?>? node;
  final rules = <String>[
    'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
    'IP-CIDR6,::1/128,DIRECT,no-resolve',
    'DOMAIN,localhost,DIRECT',
  ];
  if (p.mode == NetworkMode.manual) node = upstream(p.address);
  if (p.mode == NetworkMode.system) {
    if (windows == null || windows.server.trim().isEmpty) {
      throw const FormatException('system');
    }
    final parts = windows.server.trim();
    if (parts.contains('=')) {
      final map = <String, String>{};
      for (final entry in parts.split(';')) {
        final i = entry.indexOf('=');
        if (i < 1) throw const FormatException('system');
        final scheme = entry.substring(0, i).trim().toLowerCase();
        if (map.containsKey(scheme)) throw const FormatException('system');
        map[scheme] = entry.substring(i + 1).trim();
      }
      if (map['http'] == null || map['http'] != map['https']) {
        throw const FormatException('system');
      }
      node = upstream(map['http']!);
    } else {
      node = upstream(parts);
    }
    rules.addAll(bypassRules(windows.bypass));
  }
  if (p.mode == NetworkMode.subscription) {
    node = Map.of(p.nodes.firstWhere((n) => n['name'] == p.selected));
    node['name'] = 'Seal upstream';
  }
  if (node != null &&
      _loop(node['server'] as String) &&
      [dataPort, controlPort].contains(node['port'])) {
    throw const FormatException('self');
  }
  final route = node == null ? 'DIRECT' : 'Seal upstream';
  // The client chooses a proxy user per request from its configured origin,
  // never from a list of hosts seen at startup. Other services on the same
  // host therefore do not inherit the Emby rule or trigger its DNS checks.
  // Subscription maintenance follows the selected exit even if the business
  // category is disabled. Explicit system rescue retains its Windows bypass.
  if (p.mode == NetworkMode.subscription || p.mode == NetworkMode.manual) {
    rules.insert(0, 'IN-USER,maintenance,$route');
  } else {
    rules.add('IN-USER,maintenance,$route');
  }
  rules.addAll([
    'IN-USER,seal,${p.others ? route : 'DIRECT'}',
    // Resolve Emby names inside mihomo, never in the application.
    'IP-CIDR,127.0.0.0/8,DIRECT', 'IP-CIDR6,::1/128,DIRECT',
    'IN-USER,emby-up,${p.emby ? route : 'DIRECT'}',
    for (final cidr in [
      '10.0.0.0/8',
      '172.16.0.0/12',
      '192.168.0.0/16',
      '169.254.0.0/16',
    ])
      'IP-CIDR,$cidr,DIRECT',
    'IP-CIDR6,fc00::/7,DIRECT', 'IP-CIDR6,fe80::/10,DIRECT',
    'IN-USER,emby,${p.emby ? route : 'DIRECT'}',
    'MATCH,REJECT',
  ]);
  return {
    'port': dataPort,
    'bind-address': '127.0.0.1',
    'allow-lan': false,
    'authentication': [
      for (final user in ['seal', 'emby', 'emby-up', 'maintenance'])
        '$user:$password',
    ],
    'skip-auth-prefixes': <String>[],
    'external-controller': '127.0.0.1:$controlPort',
    'secret': secret,
    'mode': 'rule',
    'log-level': 'silent',
    'geo-auto-update': false,
    'profile': {'store-selected': false, 'store-fake-ip': false},
    'dns': {'enable': false},
    'tun': {'enable': false},
    'proxies': [?node],
    'rules': rules,
  };
}
