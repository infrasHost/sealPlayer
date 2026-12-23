import 'dart:convert';
import 'dart:io';

import 'setup_nodes.dart';
import 'subscription_policy.dart';

const defaultProbe = 'https://cp.cloudflare.com/generate_204';

const profileStorageKey = 'mihomo.profile.v1';
const _manualFeed = 'local:manual-upstream';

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
    this.policy,
    this.lastNode = '',
    this.selections = const {},
    this.legacyAliases = const {},
    this.interval = -1,
    this.via,
    this.usedBytes,
    this.totalBytes,
    this.expires,
    this.useRules = false,
  });
  final String url, label, lastNode;
  final SubscriptionPolicy? policy;
  final Map<String, String> selections, legacyAliases;
  final int interval;
  final bool useRules;
  final NetworkMode? via;
  final int? usedBytes, totalBytes, expires;
  bool get local => url.startsWith('local:');
  bool contains(String name) =>
      nodes.any((node) => node['name'] == name) ||
      policy?.proxyGroups.any((group) => group['name'] == name) == true;
  String get initialExit {
    if (contains(lastNode)) return lastNode;
    final manual = policy?.proxyGroups
        .where((group) => group['type'] == 'select')
        .firstOrNull;
    return (manual ?? nodes.first)['name'] as String;
  }

  final List<Map<String, Object?>> nodes;
  final Map<String, List<String>> groups;
  final bool enabled;
  final int updated, skipped;

  String? legacyAlias(Map<String, Object?> node) {
    final name = node['name'] as String;
    if (legacyAliases.containsValue(name)) throw const FormatException('alias');
    if (!_legacyReserved.contains(name)) return null;
    final known = legacyAliases[name];
    if (known == null && (policy != null || legacyAliases.isNotEmpty)) {
      return null;
    }
    final matches = nodes.where((old) {
      if (known == null) {
        return _isAlias(name, old['name'] as String) &&
            jsonEncode({...old, 'name': name}) == jsonEncode(node);
      }
      return old['name'] == known &&
          old['type'] == node['type'] &&
          old['server'] == node['server'] &&
          old['port'] == node['port'];
    });
    return matches.singleOrNull?['name'] as String?;
  }

  NetworkFeed edit({
    String? label,
    bool? enabled,
    String? lastNode,
    Map<String, String>? selections,
    Map<String, String>? legacyAliases,
    int? interval,
    Object? via = false,
    bool? useRules,
  }) => NetworkFeed(
    url,
    nodes,
    label: label ?? this.label,
    groups: groups,
    enabled: enabled ?? this.enabled,
    updated: updated,
    skipped: skipped,
    policy: policy,
    lastNode: lastNode ?? this.lastNode,
    selections: selections ?? this.selections,
    legacyAliases: legacyAliases ?? this.legacyAliases,
    interval: interval ?? this.interval,
    via: via == false ? this.via : via as NetworkMode?,
    useRules: useRules ?? this.useRules,
    usedBytes: usedBytes,
    totalBytes: totalBytes,
    expires: expires,
  );
  Map<String, Object?> toJson() => {
    'url': url,
    'label': label,
    if (policy == null) ...{
      'nodes': nodes,
      'groups': groups,
    } else
      'policy': policy!.toJson(),
    'lastNode': lastNode,
    'selections': selections,
    if (legacyAliases.isNotEmpty) 'legacyAliases': legacyAliases,
    'interval': interval,
    'via': via?.name,
    'useRules': useRules,
    'usedBytes': usedBytes,
    'totalBytes': totalBytes,
    'expires': expires,
    'enabled': enabled,
    'updated': updated,
    'skipped': skipped,
  };
  factory NetworkFeed.decode(Map j) {
    final url = j['url'] as String;
    final policy = j['policy'] == null
        ? null
        : SubscriptionPolicy.decode(j['policy'] as Map);
    final nodes = policy?.nodes ?? savedNodes(jsonEncode(j['nodes']));
    final names = nodes.map((n) => n['name']).toSet();
    final aliases = j['legacyAliases'] ?? const {};
    if (aliases is! Map) throw const FormatException('alias');
    final legacyAliases = <String, String>{};
    for (final entry in aliases.entries) {
      final original = entry.key, alias = entry.value;
      if (original is! String ||
          !_legacyReserved.contains(original) ||
          alias is! String ||
          !names.contains(alias) ||
          !_isAlias(original, alias)) {
        throw const FormatException('alias');
      }
      legacyAliases[original] = alias;
    }
    final groups =
        policy?.groups ??
        {
          for (final e in (j['groups'] as Map).entries)
            e.key as String: List<String>.from(e.value as List),
        };
    final interval = j['interval'] as int? ?? -1;
    final via = j['via'] == null
        ? null
        : NetworkMode.values.byName(j['via'] as String);
    if ((!validSubscriptionUrl(url) &&
            !RegExp(r'^local:[a-z0-9-]{1,64}$').hasMatch(url)) ||
        interval < -1 ||
        interval > 720 ||
        via == NetworkMode.manual ||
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
      policy: policy,
      lastNode: j['lastNode'] as String? ?? '',
      selections: Map<String, String>.from(j['selections'] as Map? ?? {}),
      legacyAliases: legacyAliases,
      interval: interval,
      via: via,
      useRules: j['useRules'] == true,
      usedBytes: j['usedBytes'] as int?,
      totalBytes: j['totalBytes'] as int?,
      expires: switch (j['expires']) {
        int ms when ms > 0 && ms < 253402300800000 => ms,
        _ => null,
      },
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
    this.probeUrl = defaultProbe,
    this.timeout = 6000,
    this.parallelism = 4,
    this.ipv6 = true,
    this.dns = false,
  });
  final List<NetworkFeed> feeds;
  final String group;
  final int hours, timeout, parallelism;
  final String probeUrl;
  final bool ipv6, dns;
  bool get ruleMode => active?.useRules == true;
  List<NetworkFeed> get catalog =>
      feeds.isEmpty && nodes.isNotEmpty ? [NetworkFeed(address, nodes)] : feeds;
  NetworkProfile withSettings({
    List<NetworkFeed>? feeds,
    int? hours,
    int? timeout,
    int? parallelism,
    String? probeUrl,
    bool? ruleMode,
    bool? ipv6,
    bool? dns,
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
      feeds: [
        for (final item in all)
          if (item.url == url)
            item.edit(lastNode: selected ?? this.selected, useRules: ruleMode)
          else if (item.url == this.address && url != this.address)
            item.edit(lastNode: this.selected)
          else
            item,
      ],
      probeUrl: probeUrl ?? this.probeUrl,
      timeout: timeout ?? this.timeout,
      parallelism: parallelism ?? this.parallelism,
      ipv6: ipv6 ?? this.ipv6,
      dns: dns ?? this.dns,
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
  NetworkMode serverMode(NetworkRoute route) =>
      resolve(route == NetworkRoute.inherit ? emby : route);
  bool uses(NetworkMode exit) =>
      mode == exit || resolve(emby) == exit || resolve(others) == exit;
  bool get missingNode => uses(NetworkMode.subscription) && active == null;

  NetworkProfile migrateManual() {
    if (mode != NetworkMode.manual) return this;
    const name = 'Manual HTTP proxy';
    final node = {...upstream(address), 'name': name};
    final nodes = savedNodes(jsonEncode([node]));
    for (final field in ['username', 'password']) {
      if ((nodes.single[field] ?? '') != (node[field] ?? '')) {
        throw const FormatException('upstream');
      }
    }
    return withSettings(
      mode: NetworkMode.subscription,
      address: _manualFeed,
      feeds: [...feeds, NetworkFeed(_manualFeed, nodes, enabled: false)],
      selected: name,
      group: '',
    );
  }

  String encode() => jsonEncode({
    'version': 3,
    'probeUrl': probeUrl,
    'timeout': timeout,
    'parallelism': parallelism,
    'ipv6': ipv6,
    'dns': dns,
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
    if (![1, 2, 3].contains(j['version'])) {
      throw const FormatException('profile');
    }
    final mode = NetworkMode.values.byName(j['mode'] as String);
    final address =
        j['version'] != 3 &&
            mode != NetworkMode.subscription &&
            mode != NetworkMode.manual
        ? ''
        : j['address'] as String;
    var selected = j['selected'] as String;
    final feeds = [
      if (j['version'] == 1 && mode == NetworkMode.subscription)
        NetworkFeed(
          address,
          savedNodes(jsonEncode(j['nodes'])),
          lastNode: selected,
        ),
      if (j['version'] != 1)
        for (final feed in j['feeds'] as List) NetworkFeed.decode(feed as Map),
    ];
    final hours = j['hours'] as int? ?? 24;
    if ((j['version'] == 1 &&
            feeds.isNotEmpty &&
            !validSubscriptionUrl(address)) ||
        feeds.where((feed) => feed.url != _manualFeed).length > 32 ||
        feeds.map((f) => f.url).toSet().length != feeds.length ||
        hours < 0 ||
        hours > 720) {
      throw const FormatException('profile');
    }
    for (final (index, feed) in feeds.indexed) {
      if (feed.policy != null) continue;
      final renamed = _renameLegacyNodes(feed);
      if (renamed.isEmpty) continue;
      if (feed.url == address) selected = renamed[selected] ?? selected;
      final last = feed.lastNode.isEmpty && feed.url == address
          ? selected
          : feed.lastNode;
      feeds[index] = feed.edit(
        lastNode: renamed[last] ?? last,
        legacyAliases: renamed,
      );
    }
    final nodes =
        feeds.where((feed) => feed.url == address).firstOrNull?.nodes ??
        <Map<String, Object?>>[];
    NetworkRoute route(String key) => j['version'] == 3
        ? NetworkRoute.values.byName(j[key] as String)
        : legacyRoute(j[key] as bool);
    final p = NetworkProfile(
      mode,
      address: address,
      selected: selected,
      nodes: nodes,
      feeds: feeds,
      hours: hours,
      probeUrl: j['probeUrl'] as String? ?? defaultProbe,
      timeout: j['timeout'] as int? ?? 6000,
      parallelism: j['parallelism'] as int? ?? 4,
      ipv6: j['ipv6'] != false,
      dns: j['dns'] == true,
      group: j['group'] as String? ?? '',
      emby: route('emby'),
      others: route('others'),
    );
    if (p.missingNode ||
        !validSubscriptionUrl(p.probeUrl) ||
        p.timeout < 1000 ||
        p.timeout > 30000 ||
        p.parallelism < 1 ||
        p.parallelism > 12 ||
        (p.ruleMode && (p.active?.policy?.rules.isEmpty ?? true)) ||
        (nodes.isNotEmpty && p.active?.contains(p.selected) != true)) {
      throw const FormatException('profile');
    }
    if (mode == NetworkMode.manual) upstream(p.address);
    return p;
  }
}

const _legacyReserved = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'GLOBAL',
  'PASS',
  'COMPATIBLE',
  'Seal proxy',
  'Seal system',
  'Seal rules',
  'Seal Windows',
  'Seal upstream',
};

bool _isAlias(String original, String alias) =>
    alias == 'Node $original' ||
    RegExp(
      '^Node $original '
      r'(?:[2-9]|[1-9][0-9]+)$',
    ).hasMatch(alias);

Map<String, String> _renameLegacyNodes(NetworkFeed feed) {
  final taken = {
    ...feed.groups.keys,
    for (final node in feed.nodes) node['name'],
  };
  final renamed = <String, String>{};
  for (final node in feed.nodes) {
    final name = node['name'] as String;
    if (!_legacyReserved.contains(name)) continue;
    var alias = 'Node $name', suffix = 1;
    while (!taken.add(alias)) {
      alias = 'Node $name ${++suffix}';
    }
    node['name'] = renamed[name] = alias;
  }
  if (renamed.isNotEmpty) {
    for (final members in feed.groups.values) {
      for (final (index, member) in members.indexed) {
        members[index] = renamed[member] ?? member;
      }
    }
  }
  return renamed;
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
    if (protocols['http'] == null || protocols['http'] != protocols['https']) {
      throw const FormatException('system');
    }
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
        [dataPort, controlPort].contains(node['port'])) {
      throw const FormatException('self');
    }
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
  final feed = p.active, policy = feed?.policy;
  final groups = <Map<String, Object?>>[];
  if (feed != null) {
    for (final node in feed.nodes) {
      addProxy(node);
    }
    for (final group in policy?.proxyGroups ?? const <Map<String, Object?>>[]) {
      final items = (group['proxies'] as List).cast<String>();
      final choice = feed.selections[group['name']];
      groups.add({
        ...group,
        if (group.containsKey('url')) 'url': p.probeUrl,
        if (choice != null &&
            group['type'] == 'select' &&
            items.contains(choice))
          'proxies': [choice, ...items.where((item) => item != choice)],
      });
    }
    final names = [
      ...feed.nodes,
      ...groups,
    ].map((node) => node['name'] as String);
    groups.add({
      'name': 'Seal proxy',
      'type': 'select',
      'proxies': [p.selected, ...names.where((name) => name != p.selected)],
    });
    if (p.ruleMode) {
      subRules['Seal rules'] = [...policy!.rules, 'MATCH,Seal proxy'];
    }
  }
  String via(String user, NetworkMode mode) => switch (mode) {
    NetworkMode.system => 'SUB-RULE,(IN-USER,$user),Seal system',
    NetworkMode.subscription when p.ruleMode =>
      'SUB-RULE,(IN-USER,$user),Seal rules',
    NetworkMode.subscription =>
      'IN-USER,$user,${p.active == null ? 'REJECT' : 'Seal proxy'}',
    NetworkMode.manual => 'IN-USER,$user,Seal upstream',
    NetworkMode.direct => 'IN-USER,$user,DIRECT',
  };
  final rules = <String>[
    if (feed != null) via('probe', NetworkMode.subscription),
    if (p.mode == NetworkMode.subscription || p.mode == NetworkMode.manual)
      via('maintenance', p.mode),
    'IP-CIDR,127.0.0.0/8,DIRECT,no-resolve',
    'IP-CIDR6,::1/128,DIRECT,no-resolve',
    'DOMAIN,localhost,DIRECT',
    if (p.mode == NetworkMode.system || p.mode == NetworkMode.direct)
      via('maintenance', p.mode),
    'IP-CIDR,127.0.0.0/8,DIRECT',
    'IP-CIDR6,::1/128,DIRECT',
    for (final route in NetworkRoute.values)
      via(embyUser(route, true), p.serverMode(route)),
    for (final cidr in [
      '10.0.0.0/8',
      '172.16.0.0/12',
      '192.168.0.0/16',
      '169.254.0.0/16',
    ])
      'IP-CIDR,$cidr,DIRECT',
    'IP-CIDR6,fc00::/7,DIRECT',
    'IP-CIDR6,fe80::/10,DIRECT',
    via('seal', p.resolve(p.others)),
    for (final route in NetworkRoute.values)
      via(embyUser(route, false), p.serverMode(route)),
    'MATCH,REJECT',
  ];
  return {
    'port': dataPort,
    'bind-address': '127.0.0.1',
    'allow-lan': false,
    'authentication': [
      'seal:$password',
      'maintenance:$password',
      if (feed != null) 'probe:$password',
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
    'geox-url': {'geoip': '', 'geosite': '', 'mmdb': '', 'asn': ''},
    'profile': {'store-selected': false, 'store-fake-ip': false},
    'ipv6': p.ipv6,
    'dns': {
      'enable': p.dns,
      if (p.dns) ...{
        'listen': '',
        'nameserver': ['system'],
        'ipv6': p.ipv6,
      },
    },
    'geodata-mode': true,
    'proxy-groups': groups,
    if (p.ruleMode) 'rule-providers': policy!.ruleProviders,
    'tun': {'enable': false},
    'proxies': proxies,
    'sub-rules': subRules,
    'rules': rules,
  };
}
