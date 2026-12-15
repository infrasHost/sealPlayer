import 'dart:convert';
import 'dart:io';

import 'setup_nodes.dart';

const profileStorageKey = 'mihomo.profile.v1';

enum NetworkMode { direct, system, manual, subscription }

enum NetworkRoute { inherit, direct, subscription, system }

NetworkRoute legacyRoute(bool enabled) =>
    enabled ? NetworkRoute.inherit : NetworkRoute.direct;

String embyUser(NetworkRoute route, bool private) =>
    'emby${private ? '-up' : ''}${route == NetworkRoute.inherit ? '' : '-${route.name}'}';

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
    this.emby = NetworkRoute.inherit,
    this.others = NetworkRoute.inherit,
    this.feeds = const [],
    this.group = '',
    this.hours = 24,
  });
  final List<NetworkFeed> feeds;
  final String group;
  final int hours;
  List<NetworkFeed> get catalog =>
      feeds.isEmpty && nodes.isNotEmpty ? [NetworkFeed(address, nodes)] : feeds;
  NetworkProfile withSettings({
    List<NetworkFeed>? feeds,
    int? hours,
    NetworkRoute? emby,
    NetworkRoute? others,
    NetworkMode? mode,
    String? address,
    String? selected,
    String? group,
  }) {
    final all = feeds ?? catalog,
        m = mode ?? this.mode,
        url = address ?? this.address;
    final feed = all.where((item) => item.url == url).firstOrNull;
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
  final NetworkRoute emby, others;
  NetworkFeed? get active =>
      catalog.where((feed) => feed.url == address).firstOrNull;
  NetworkMode resolve(NetworkRoute route) => route == NetworkRoute.inherit
      ? mode
      : NetworkMode.values.byName(route.name);
  bool uses(NetworkMode exit) =>
      mode == exit || resolve(emby) == exit || resolve(others) == exit;
  bool get missingNode => uses(NetworkMode.subscription) && active == null;

  String encode() => jsonEncode({
    'version': 3,
    'feeds': catalog.map((f) => f.toJson()).toList(),
    'group': group,
    'hours': hours,
    'mode': mode.name,
    'address': address,
    'selected': selected,
    'emby': emby.name,
    'others': others.name,
  });
  factory NetworkProfile.decode(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (![1, 2, 3].contains(j['version']))
      throw const FormatException('profile');
    final mode = NetworkMode.values.byName(j['mode'] as String);
    final feeds = j['version'] != 1
        ? [for (final f in j['feeds'] as List) NetworkFeed.decode(f as Map)]
        : <NetworkFeed>[];
    final hours = j['hours'] as int? ?? 24;
    if (feeds.length > 32 ||
        feeds.map((f) => f.url).toSet().length != feeds.length ||
        hours < 0 ||
        hours > 720) {
      throw const FormatException('profile');
    }
    final nodes = j['version'] == 1 && mode == NetworkMode.subscription
        ? savedNodes(jsonEncode(j['nodes']))
        : feeds.where((feed) => feed.url == j['address']).firstOrNull?.nodes ??
              <Map<String, Object?>>[];
    NetworkRoute route(String key) => j['version'] == 3
        ? NetworkRoute.values.byName(j[key] as String)
        : legacyRoute(j[key] as bool);
    final p = NetworkProfile(
      mode,
      address: j['address'] as String,
      selected: j['selected'] as String,
      nodes: nodes,
      feeds: feeds,
      hours: hours,
      group: j['group'] as String? ?? '',
      emby: route('emby'),
      others: route('others'),
    );
    if (p.missingNode ||
        (nodes.isNotEmpty &&
            (!validSubscriptionUrl(p.address) ||
                !nodes.any((n) => n['name'] == p.selected)))) {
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

typedef WindowsProxy = ({String server, String bypass});

({Map<String, Object?>? proxy, List<String> rules}) systemExit(
  WindowsProxy? windows,
) {
  if (windows == null) throw const FormatException('system');
  var address = windows.server.trim();
  if (address.isEmpty) return (proxy: null, rules: ['MATCH,DIRECT']);
  if (address.contains('=')) {
    final protocols = <String, String>{};
    for (final entry
        in address.split(';').where((item) => item.trim().isNotEmpty)) {
      final index = entry.indexOf('=');
      if (index < 1) throw const FormatException('system');
      final scheme = entry.substring(0, index).trim().toLowerCase();
      if (protocols.containsKey(scheme)) throw const FormatException('system');
      protocols[scheme] = entry.substring(index + 1).trim();
    }
    if (protocols['http'] == null || protocols['http'] != protocols['https'])
      throw const FormatException('system');
    address = protocols['http']!;
  }
  return (
    proxy: {...upstream(address), 'name': 'Seal Windows'},
    rules: [...bypassRules(windows.bypass), 'MATCH,Seal Windows'],
  );
}

Map<String, Object?> coreConfig(
  NetworkProfile p, {
  required int dataPort,
  required int controlPort,
  required String password,
  required String secret,
  WindowsProxy? windows,
}) {
  final proxies = <Map<String, Object?>>[];
  final subRules = <String, List<String>>{};
  void addProxy(Map<String, Object?> node) {
    if (_loop(node['server'] as String) &&
        [dataPort, controlPort].contains(node['port']))
      throw const FormatException('self');
    proxies.add(node);
  }

  try {
    final system = systemExit(windows);
    if (system.proxy case final proxy?) addProxy(proxy);
    subRules['Seal system'] = system.rules;
  } on FormatException {
    subRules['Seal system'] = ['MATCH,REJECT'];
  }
  if (p.mode == NetworkMode.manual) addProxy(upstream(p.address));
  if (p.active != null) {
    addProxy({
      ...p.nodes.firstWhere((node) => node['name'] == p.selected),
      'name': 'Seal proxy',
    });
  }
  String via(String user, NetworkMode mode) => switch (mode) {
    NetworkMode.system => 'SUB-RULE,(IN-USER,$user),Seal system',
    NetworkMode.subscription =>
      'IN-USER,$user,${p.active == null ? 'REJECT' : 'Seal proxy'}',
    NetworkMode.manual => 'IN-USER,$user,Seal upstream',
    NetworkMode.direct => 'IN-USER,$user,DIRECT',
  };
  NetworkMode serverMode(NetworkRoute route) =>
      p.resolve(route == NetworkRoute.inherit ? p.emby : route);
  final rules = <String>[
    if (p.mode == NetworkMode.subscription || p.mode == NetworkMode.manual)
      via('maintenance', p.mode),
    'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
    'IP-CIDR6,::1/128,DIRECT,no-resolve',
    'DOMAIN,localhost,DIRECT',
    if (p.mode == NetworkMode.system || p.mode == NetworkMode.direct)
      via('maintenance', p.mode),
    via('seal', p.resolve(p.others)),
    'IP-CIDR,127.0.0.0/8,DIRECT',
    'IP-CIDR6,::1/128,DIRECT',
    for (final route in NetworkRoute.values)
      via(embyUser(route, true), serverMode(route)),
    for (final cidr in [
      '10.0.0.0/8',
      '172.16.0.0/12',
      '192.168.0.0/16',
      '169.254.0.0/16',
    ])
      'IP-CIDR,$cidr,DIRECT',
    'IP-CIDR6,fc00::/7,DIRECT',
    'IP-CIDR6,fe80::/10,DIRECT',
    for (final route in NetworkRoute.values)
      via(embyUser(route, false), serverMode(route)),
    'MATCH,REJECT',
  ];
  return {
    'port': dataPort,
    'bind-address': '127.0.0.1',
    'allow-lan': false,
    'authentication': [
      'seal:$password',
      'maintenance:$password',
      for (final route in NetworkRoute.values)
        for (final private in [true, false])
          '${embyUser(route, private)}:$password',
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
    'proxies': proxies,
    'sub-rules': subRules,
    'rules': rules,
  };
}
