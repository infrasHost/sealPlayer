import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'network_profile.dart' show NetworkFeed, validSubscriptionUrl;
import 'setup_nodes.dart';
import 'subscription_groups.dart';

typedef _Entry = Map<String, Object?>;

const _maxDocument = 2 * 1024 * 1024;
const _maxProviders = 32;
const _maxNodes = 300;
const _maxRules = 20000;
const _builtins = {'DIRECT', 'REJECT', 'REJECT-DROP'};
const _testUrl = 'https://cp.cloudflare.com/generate_204';

class SubscriptionPolicy {
  const SubscriptionPolicy._(
    this.nodes,
    this.skipped, {
    this.nodesOnly = false,
    this.udpNodes = const {},
    this.legacyAliases = const {},
    this.proxyGroups = const [],
    this.groups = const {},
    this.rules = const [],
    this.ruleProviders = const {},
  });

  final List<Map<String, Object?>> nodes, proxyGroups;
  final List<String> rules;
  final Map<String, Map<String, Object?>> ruleProviders;
  final Map<String, List<String>> groups;
  final int skipped;
  final bool nodesOnly;
  final Set<String> udpNodes;
  final Map<String, String> legacyAliases;

  bool get needsGeoIp => _uses('GEOIP,');
  bool get needsGeoSite => _uses('GEOSITE,');

  bool _uses(String prefix) =>
      rules.any((line) => line.startsWith(prefix)) ||
      ruleProviders.values.any(
        (provider) =>
            provider['behavior'] == 'classical' &&
            (provider['payload'] as List<String>).any(
              (line) => line.startsWith(prefix),
            ),
      );

  Map<String, Object?> toJson() => {
    'nodes': nodes,
    'proxyGroups': proxyGroups,
    'rules': rules,
    'ruleProviders': ruleProviders,
    'skipped': skipped,
    'nodesOnly': nodesOnly,
    'udpNodes': udpNodes.toList(),
  };

  factory SubscriptionPolicy.decode(Map json) {
    final rows = _list(json['nodes'], _maxNodes);
    final nodes = savedNodes(jsonEncode(rows));
    final skipped = json['skipped'], nodesOnly = json['nodesOnly'];
    if (nodes.length != rows.length ||
        skipped is! int ||
        skipped < 0 ||
        nodesOnly is! bool) {
      _invalid();
    }
    final names = _nodeNames(nodes);
    for (final (index, row) in rows.indexed) {
      if (row is! Map || row['name'] != nodes[index]['name']) _invalid();
    }
    final udp = _list(json['udpNodes'] ?? const [], _maxNodes);
    if (!udp.every(names.contains)) _invalid();
    final udpNodes = Set<String>.from(udp);
    final providers = _providers(json['ruleProviders']);
    final groups = _list(json['proxyGroups'], 200);
    final rules = _list(json['rules'], _maxRules);
    if (nodesOnly) {
      if (providers.isNotEmpty || groups.isNotEmpty || rules.isNotEmpty) {
        _invalid();
      }
      return SubscriptionPolicy._(
        nodes,
        skipped,
        nodesOnly: true,
        udpNodes: udpNodes,
      );
    }
    return _assemble(
      nodes,
      names,
      skipped,
      groups,
      const {},
      rules,
      providers,
      udpNodes,
    );
  }
}

Never _invalid() => throw const FormatException('Invalid subscription policy.');

List _list(Object? value, int max) {
  if (value is! List || value.length > max) _invalid();
  return value;
}

Map _providers(Object? value) {
  if (value is! Map || value.length > _maxProviders) _invalid();
  return value;
}

final _control = RegExp(r'[\x00-\x1f\x7f]');

String _name(Object? value) {
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > 80 ||
      value.contains(',') ||
      _control.hasMatch(value)) {
    _invalid();
  }
  final name = value.trim();
  if (name.toLowerCase().startsWith('seal') ||
      const {'GLOBAL', 'PASS', 'COMPATIBLE'}.contains(name)) {
    _invalid();
  }
  return name;
}

Set<String> _nodeNames(List<_Entry> nodes) {
  final names = <String>{};
  for (final node in nodes) {
    final name = _name(node['name']);
    if (_builtins.contains(name) || !names.add(name)) _invalid();
  }
  return names;
}

Object? _document(String body) {
  if (body.length > _maxDocument) _invalid();
  final text = body.trim();
  if (!text.startsWith('{') &&
      !text.startsWith('[') &&
      !RegExp(
        r'^(proxies|proxy-providers|payload)\s*:',
        multiLine: true,
      ).hasMatch(text)) {
    return text;
  }
  try {
    return loadYaml(text);
  } on Object {
    _invalid();
  }
}

String _nodeText(List rows) {
  var remaining = _maxDocument;
  void bound(Object? value, int depth) {
    remaining -= value is String ? value.length + 2 : 1;
    if (remaining < 0 || depth > 12) _invalid();
    if (value is Map) {
      for (final pair in value.entries) {
        if (pair.key is! String) _invalid();
        bound(pair.key, depth + 1);
        bound(pair.value, depth + 1);
      }
    } else if (value is List) {
      for (final item in value) {
        bound(item, depth + 1);
      }
    }
  }

  bound(rows, 0);
  try {
    return jsonEncode(rows);
  } on JsonUnsupportedObjectError {
    _invalid();
  }
}

Future<SubscriptionPolicy> readSubscriptionPolicy(
  String body, {
  required Future<String> Function(String url) fetch,
  NetworkFeed? previous,
}) async {
  final document = _document(body);
  final root = document is Map ? document : const {};
  final proxies = _providers(root['proxy-providers'] ?? const {});
  final sets = _providers(root['rule-providers'] ?? const {});
  if (proxies.length + sets.length > _maxProviders) _invalid();
  var remaining = 2 * _maxDocument - body.length;
  Future<Object?> payload(Object? item, {required bool rules}) async {
    if (item is! Map) _invalid();
    if (item['type'] == 'inline') {
      return _list(item['payload'], rules ? _maxRules : _maxNodes);
    }
    final url = item['url'];
    if (item['type'] != 'http' ||
        url is! String ||
        url.length > 8192 ||
        !validSubscriptionUrl(url)) {
      _invalid();
    }
    final text = await fetch(url);
    remaining -= text.length;
    if (remaining < 0 || text.length > _maxDocument) _invalid();
    if (rules && item['format'] == 'text') {
      return const LineSplitter()
          .convert(text)
          .map((line) => line.trim())
          .where(
            (line) =>
                line.isNotEmpty &&
                !line.startsWith('#') &&
                !line.startsWith('//'),
          )
          .toList();
    }
    final content = _document(text);
    return content is Map ? content[rules ? 'payload' : 'proxies'] : content;
  }

  final nodes = <_Entry>[];
  final udpNodes = <String>{};
  final skippedNames = <String>{};
  final legacyAliases = <String, String>{};
  var skipped = 0;
  List<String> addNodes(Object? data) {
    if (data is! String && data is! List) _invalid();
    final text = data is String ? data : _nodeText(data as List);
    final parsed = importNodes(text);
    if (nodes.length + parsed.nodes.length > _maxNodes) _invalid();
    skipped += parsed.skipped;
    skippedNames.addAll(parsed.skippedNames);
    nodes.addAll(parsed.nodes);
    final names = [for (final node in parsed.nodes) node['name'] as String];
    for (final node in parsed.nodes) {
      final alias = previous?.legacyAlias(node);
      if (alias != null) {
        legacyAliases[node['name'] as String] = alias;
        node['name'] = alias;
      }
    }
    if (data is List) {
      for (final row in data) {
        if (row is Map && row['udp'] == true && names.contains(row['name'])) {
          udpNodes.add(legacyAliases[row['name']] ?? row['name'] as String);
        }
      }
    }
    return [for (final name in names) legacyAliases[name] ?? name];
  }

  final local = root.isEmpty
      ? document
      : root['proxies'] ?? (root.containsKey('type') ? [root] : const []);
  if (local is! List || local.isNotEmpty) addNodes(local);
  final sources = <String, List<String>>{};
  var unsupported = false;
  for (final entry in proxies.entries) {
    final name = _name(entry.key), item = entry.value;
    if (sources.containsKey(name) || item is! Map) _invalid();
    if (item.keys.any(
      (field) => !const {
        'type',
        'payload',
        'url',
        'path',
        'interval',
        'health-check',
      }.contains(field),
    )) {
      unsupported = true;
    }
    sources[name] = addNodes(await payload(item, rules: false));
  }
  if (nodes.isEmpty) throw const NoUsableNodes();
  final names = _nodeNames(nodes);
  SubscriptionPolicy fallback() => SubscriptionPolicy._(
    nodes,
    skipped,
    nodesOnly: true,
    udpNodes: udpNodes,
    legacyAliases: legacyAliases,
  );
  if (unsupported) return fallback();
  final providers = <String, _Entry>{};
  for (final entry in sets.entries) {
    final name = _name(entry.key), item = entry.value;
    if (providers.containsKey(name) || item is! Map) _invalid();
    if (!const {null, 'yaml', 'text'}.contains(item['format']) ||
        item.keys.any(
          (field) => !const {
            'type',
            'payload',
            'url',
            'path',
            'interval',
            'behavior',
            'format',
          }.contains(field),
        )) {
      return fallback();
    }
    providers[name] = {
      'type': 'inline',
      'behavior': item['behavior'],
      'payload': await payload(item, rules: true),
    };
  }
  try {
    return _assemble(
      nodes,
      names,
      skipped,
      _list(root['proxy-groups'] ?? const [], 200),
      sources,
      _list(root['rules'] ?? const [], _maxRules),
      providers,
      udpNodes,
      skippedNames: skippedNames,
      legacyAliases: legacyAliases,
      previous: previous,
    );
  } on FormatException {
    return fallback();
  }
}

SubscriptionPolicy _assemble(
  List<_Entry> nodes,
  Set<String> names,
  int skipped,
  List rawGroups,
  Map<String, List<String>> sources,
  List rawRules,
  Map rawProviders,
  Set<String> udpNodes, {
  Set<String> skippedNames = const {},
  Map<String, String> legacyAliases = const {},
  NetworkFeed? previous,
}) {
  final groups = <_Entry>[];
  final sourceNames = sources.values.expand((source) => source).toSet();
  final local = names.difference(sourceNames);
  final omitted = skippedNames.difference(_builtins);
  if (names.any(omitted.contains)) _invalid();
  final oldGroups = previous?.policy?.proxyGroups;
  final legacyGroups = oldGroups == null
      ? previous?.groups
      : {
          if (legacyAliases.isNotEmpty)
            for (final group in oldGroups)
              group['name'] as String: group['proxies'] as List<String>,
        };
  var references = 0;
  for (final raw in rawGroups) {
    final group = _group(raw, sources, local, legacyAliases, legacyGroups);
    final members = group['proxies'] as List<String>;
    references += members.length;
    if (references > 10000 ||
        omitted.contains(group['name']) ||
        previous?.legacyAliases.containsValue(group['name']) == true) {
      _invalid();
    }
    members.removeWhere(omitted.contains);
    if (members.isEmpty) _invalid();
    groups.add(group);
  }
  final leaves = subscriptionGroups([
    for (final group in groups)
      {'name': group['name'], 'type': 'select', 'proxies': group['proxies']},
  ], names);
  final targets = {...names, ...leaves.keys, ..._builtins}
    ..removeAll(legacyAliases.values);
  final providers = <String, _Entry>{};
  var remaining = _maxRules - rawRules.length;
  for (final entry in rawProviders.entries) {
    final name = _name(entry.key), raw = entry.value;
    if (providers.containsKey(name) || raw is! Map || raw['type'] != 'inline') {
      _invalid();
    }
    final behavior = raw['behavior'];
    final rows = _list(raw['payload'], remaining);
    if (rows.isEmpty) _invalid();
    remaining -= rows.length;
    providers[name] = {
      'type': 'inline',
      'behavior': behavior,
      'payload': <String>[
        for (final row in rows)
          switch (behavior) {
            'classical' => _rule(row),
            'domain' => _domain(row, wildcard: true),
            'ipcidr' => _cidr(row),
            _ => _invalid(),
          },
      ],
    };
  }
  final rules = [
    for (final raw in rawRules)
      _rule(raw, targets: targets, providers: providers),
  ];
  return SubscriptionPolicy._(
    nodes,
    skipped,
    proxyGroups: groups,
    groups: leaves,
    rules: rules,
    ruleProviders: providers,
    udpNodes: udpNodes,
    legacyAliases: legacyAliases,
  );
}

_Entry _group(
  Object? raw,
  Map<String, List<String>> sources,
  Set<String> nodes,
  Map<String, String> legacyAliases,
  Map<String, List<String>>? legacyGroups,
) {
  const allowed = {
    'name',
    'type',
    'proxies',
    'use',
    'include-all',
    'include-all-proxies',
    'include-all-providers',
    'icon',
    'url',
    'lazy',
    'interval',
    'tolerance',
    'timeout',
    'strategy',
    'disable-udp',
    'hidden',
  };
  if (raw is! Map || raw.keys.any((key) => !allowed.contains(key))) _invalid();
  final name = _name(raw['name']), type = raw['type'];
  if (_builtins.contains(name) ||
      !const {
        'select',
        'url-test',
        'fallback',
        'load-balance',
      }.contains(type)) {
    _invalid();
  }
  for (final field in [
    'include-all',
    'include-all-proxies',
    'include-all-providers',
    'lazy',
    'disable-udp',
    'hidden',
  ]) {
    if (raw.containsKey(field) && raw[field] is! bool) _invalid();
  }
  final members = <String>{};
  final oldMembers = legacyGroups?[name] ?? const [];
  for (final value in _list(raw['proxies'] ?? const [], 10000)) {
    final original = value is String ? value.trim() : null;
    final alias = legacyAliases[original];
    if (legacyAliases.containsValue(original)) _invalid();
    if (alias != null &&
        oldMembers.contains(alias) &&
        !oldMembers.contains(original)) {
      members.add(alias);
    } else {
      members.add(_name(value));
    }
  }
  if (raw['include-all'] == true || raw['include-all-proxies'] == true) {
    members.addAll(nodes);
  }
  for (final key in _list(raw['use'] ?? const [], _maxProviders)) {
    final source = sources[_name(key)];
    if (source == null) _invalid();
    members.addAll(source);
  }
  if (raw['include-all'] == true || raw['include-all-providers'] == true) {
    members.addAll(sources.values.expand((source) => source));
  }
  final group = <String, Object?>{
    'name': name,
    'type': type,
    'proxies': members.toList(),
    if (raw['disable-udp'] == true) 'disable-udp': true,
  };
  if (type != 'select') {
    group['url'] = _testUrl;
    group['interval'] = _number(raw['interval'] ?? 300, 30, 86400);
    group['lazy'] = raw['lazy'] ?? true;
    if (raw.containsKey('timeout')) {
      group['timeout'] = _number(raw['timeout'], 100, 30000);
    }
    if (type == 'url-test' && raw.containsKey('tolerance')) {
      group['tolerance'] = _number(raw['tolerance'], 0, 65535);
    }
    if (type == 'load-balance') {
      final strategy = raw['strategy'] ?? 'consistent-hashing';
      if (!const {
        'round-robin',
        'consistent-hashing',
        'sticky-sessions',
      }.contains(strategy)) {
        _invalid();
      }
      group['strategy'] = strategy;
    }
  }
  return group;
}

int _number(Object? value, int min, int max) {
  if (value is! int || value < min || value > max) _invalid();
  return value;
}

String _domain(Object? value, {bool wildcard = false}) {
  if (value is! String || value.isEmpty || value.length > 253) _invalid();
  final labels = value.split('.');
  if (wildcard && labels.length > 1 && const {'+', ''}.contains(labels.first)) {
    labels.removeAt(0);
  }
  for (final label in labels) {
    if (wildcard && label == '*') continue;
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,63}$').hasMatch(label)) _invalid();
  }
  return value;
}

String _cidr(Object? value, {bool ipv6 = false}) {
  if (value is! String || value.length > 50 || value.contains('%')) _invalid();
  final parts = value.split('/');
  if (parts.length != 2 || !RegExp(r'^\d{1,3}$').hasMatch(parts.last)) {
    _invalid();
  }
  final address = InternetAddress.tryParse(parts.first);
  if (address == null || ipv6 && address.type != InternetAddressType.IPv6) {
    _invalid();
  }
  _number(int.parse(parts.last), 0, address.rawAddress.length * 8);
  return value;
}

String _rule(
  Object? raw, {
  Set<String>? targets,
  Map<String, _Entry> providers = const {},
}) {
  if (raw is! String || raw.length > 1024 || _control.hasMatch(raw)) _invalid();
  final fields = raw.split(',').map((field) => field.trim()).toList();
  final kind = fields.first.toUpperCase();
  fields[0] = kind;
  if (kind == 'MATCH') {
    if (targets == null || fields.length != 2 || !targets.contains(fields[1])) {
      _invalid();
    }
    return fields.join(',');
  }
  final count = targets == null ? 2 : 3;
  if (fields.length == count + 1) {
    if (fields.last != 'no-resolve' ||
        !const {'IP-CIDR', 'IP-CIDR6', 'GEOIP', 'RULE-SET'}.contains(kind)) {
      _invalid();
    }
  } else if (fields.length != count) {
    _invalid();
  }
  if (targets != null && !targets.contains(fields[2])) _invalid();
  final value = fields[1];
  switch (kind) {
    case 'DOMAIN':
    case 'DOMAIN-SUFFIX':
      _domain(value);
    case 'DOMAIN-KEYWORD':
      if (!RegExp(r'^[a-zA-Z0-9_.-]{1,253}$').hasMatch(value)) _invalid();
    case 'IP-CIDR':
    case 'IP-CIDR6':
      _cidr(value, ipv6: kind == 'IP-CIDR6');
    case 'GEOIP':
    case 'GEOSITE':
      if (!RegExp(
        r'^!?[a-zA-Z0-9_.-]{1,80}(@[a-zA-Z0-9_!-]+)?$',
      ).hasMatch(value)) {
        _invalid();
      }
    case 'DST-PORT':
      for (final range in value.split('/')) {
        final ends = range.split('-');
        if (ends.length > 2) _invalid();
        var minimum = 1;
        for (final port in ends) {
          if (!RegExp(r'^\d{1,5}$').hasMatch(port)) _invalid();
          minimum = _number(int.parse(port), minimum, 65535);
        }
      }
    case 'NETWORK':
      if (!const {'TCP', 'UDP'}.contains(value.toUpperCase())) _invalid();
      fields[1] = value.toUpperCase();
    case 'RULE-SET':
      if (!providers.containsKey(value)) _invalid();
    default:
      _invalid();
  }
  return fields.join(',');
}
