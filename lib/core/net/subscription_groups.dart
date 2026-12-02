/// Expands an already parsed `proxy-groups` list into leaf node names.
///
/// Only `select`, `url-test` and `fallback` groups that list their members
/// explicitly in `proxies` are accepted. A member is either an imported node
/// name or another accepted group; nested groups are expanded depth-first and
/// de-duplicated, so each result is the ordered node set a group can offer for
/// a manual choice or a one-for-one group replacement.
///
/// `url`, `interval`, `tolerance` and `lazy` are dropped without reading them.
/// Every other field makes the list unsupported, including `use` (providers
/// and local provider files), provider/filter/include fields, health-check
/// options, and `icon`. Nothing is executed; this is pure Dart.
///
/// The input count, recursion depth and expansion size are bounded. A
/// [FormatException] with a fixed message is thrown without echoing the input.
/// `null` and an empty list yield an empty map.
library;

const _maxGroups = 200;
const _maxReferences = 10000;
const _maxDepth = 32;
const _maxLeaves = 5000;
const _maxName = 80;

const _types = {'select', 'url-test', 'fallback'};
const _metadata = {'url', 'interval', 'tolerance', 'lazy'};
const _fields = {'name', 'type', 'proxies', ..._metadata};

final _control = RegExp(r'[\x00-\x1F\x7F]');

/// Group name to its ordered, unique leaf node names.
Map<String, List<String>> subscriptionGroups(
  Object? raw,
  Set<String> nodes, {
  Set<String> skippedNodes = const {},
}) {
  if (raw == null) return {};
  if (raw is! List) {
    throw const FormatException('The proxy groups are not a list.');
  }
  if (raw.length > _maxGroups) {
    throw const FormatException('There are too many proxy groups.');
  }

  final groups = <String, List<String>>{};
  var references = 0;
  for (final item in raw) {
    if (item is! Map) {
      throw const FormatException('A proxy group is not a mapping.');
    }
    for (final key in item.keys) {
      if (key is! String || !_fields.contains(key)) {
        throw const FormatException('A proxy group has an unsupported field.');
      }
    }

    final name = _name(item['name']);
    final type = item['type'];
    if (type is! String || !_types.contains(type)) {
      throw const FormatException('A proxy group has an unsupported type.');
    }
    if (nodes.contains(name) || groups.containsKey(name)) {
      throw const FormatException('A proxy group name is used twice.');
    }

    final proxies = item['proxies'];
    if (proxies is! List) {
      throw const FormatException('A proxy group has no proxies list.');
    }
    final members = <String>[];
    for (final proxy in proxies) {
      final member = _name(proxy);
      if (!skippedNodes.contains(member)) members.add(member);
      if (++references > _maxReferences) {
        throw const FormatException('There are too many proxy references.');
      }
    }
    groups[name] = members;
  }

  final memo = <String, List<String>>{};
  final out = <String, List<String>>{};
  for (final name in groups.keys) {
    out[name] = _expand(name, groups, nodes, memo, <String>{}, 0);
  }
  return out;
}

String _name(Object? raw) {
  if (raw is! String) {
    throw const FormatException('A proxy group name is not text.');
  }
  final name = raw.trim();
  if (name.isEmpty || name.length > _maxName || _control.hasMatch(name)) {
    throw const FormatException('A proxy group name is invalid.');
  }
  return name;
}

List<String> _expand(
  String name,
  Map<String, List<String>> groups,
  Set<String> nodes,
  Map<String, List<String>> memo,
  Set<String> path,
  int depth,
) {
  final cached = memo[name];
  if (cached != null) return cached;
  if (depth > _maxDepth) {
    throw const FormatException('The proxy groups are nested too deeply.');
  }
  if (!path.add(name)) {
    throw const FormatException('The proxy groups contain a cycle.');
  }

  final leaves = <String>{};
  for (final member in groups[name]!) {
    if (nodes.contains(member)) {
      leaves.add(member);
    } else {
      final nested = groups[member];
      if (nested == null) {
        // Built-in policies aren't subscription nodes. Never turn DIRECT or
        // REJECT into an endpoint the player can promote as its upstream.
        if (const {
          'DIRECT',
          'REJECT',
          'REJECT-DROP',
          'PASS',
          'COMPATIBLE',
          'GLOBAL',
        }.contains(member)) {
          continue;
        }
        throw const FormatException('A proxy group has an unknown reference.');
      }
      leaves.addAll(_expand(member, groups, nodes, memo, path, depth + 1));
    }
    if (leaves.length > _maxLeaves) {
      throw const FormatException('A proxy group expands too far.');
    }
  }

  path.remove(name);
  final result = List<String>.unmodifiable(leaves);
  memo[name] = result;
  return result;
}
