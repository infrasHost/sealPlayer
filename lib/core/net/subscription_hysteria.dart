part of 'setup_nodes.dart';

// A certificate pin is not a uTLS client fingerprint. Never drop a bad pin.
String? _certPin(Object? raw) {
  final value = _text(raw).replaceAll(':', '');
  return RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value)
      ? value.toLowerCase()
      : null;
}

String? _hopPorts(Object? raw) {
  final text = _value(raw, 512);
  if (text == null) return null;
  final ranges = text.split(RegExp(r'[,/]'));
  if (ranges.length > 28) return null;
  for (final range in ranges) {
    final bounds = range.split('-');
    final a = _port(bounds.first), b = _port(bounds.last);
    if (bounds.length > 2 || a == null || b == null || b < a) return null;
  }
  return ranges.join(',');
}

Map<String, Object?>? _hysteriaShare(String line) {
  // A port range is valid in a Hysteria share link, but not in a generic URI.
  final match = RegExp(
    r'^([\w]+://(?:[^/?#@]+@)?(?:\[[^\]]+\]|[^:/?#@]+)):([\d,-]+)(?=[/?#]|$)',
    caseSensitive: false,
  ).firstMatch(line);
  String? range;
  if (match != null && match[2]!.contains(RegExp(r'[,-]'))) {
    range = _hopPorts(match[2]);
    if (range == null) return null;
    line = line.replaceRange(
      match.start,
      match.end,
      '${match[1]}:${range.split(RegExp(r'[,-]')).first}',
    );
  }
  final u = Uri.tryParse(line);
  if (u == null ||
      u.hasPort && _port(u.port) == null ||
      !(u.path == '' || u.path == '/')) {
    return null;
  }
  final q = _params(u), v2 = u.scheme != 'hysteria';
  final keys = {
    'insecure',
    'allowinsecure',
    'sni',
    'peer',
    'alpn',
    'up',
    'down',
    'mport',
    'obfs',
    'pinsha256',
    if (v2) 'obfs-password' else ...['upmbps', 'downmbps', 'auth', 'protocol'],
  };
  if (q.keys.any((k) => !keys.contains(k)) ||
      (range != null && q.containsKey('mport')) ||
      (!v2 && u.userInfo.isNotEmpty)) {
    return null;
  }
  return {
    'name': _decode(u.fragment),
    'type': v2 ? 'hysteria2' : 'hysteria',
    'server': u.host,
    'port': u.hasPort ? u.port : 443,
    if (v2) 'password': _decode(u.userInfo),
    if (!v2 && q.containsKey('auth')) 'auth-str': q['auth'],
    if (!v2 && q.containsKey('protocol')) 'protocol': q['protocol'],
    if (range != null || q.containsKey('mport')) 'ports': range ?? q['mport'],
    if (q.containsKey('pinsha256')) 'fingerprint': q['pinsha256'],
    if (q.containsKey('sni') || q.containsKey('peer'))
      'sni': q['sni'] ?? q['peer'],
    for (final k in ['alpn', 'obfs', 'obfs-password'])
      if (q.containsKey(k)) k: q[k],
    for (final k in ['up', 'down'])
      if (q.containsKey(k) || q.containsKey('${k}mbps'))
        k: q[k] ?? q['${k}mbps'],
  };
}

bool _hysteriaNode(Map<String, Object?> node, Map raw, bool v2) {
  final keys = {
    'type',
    'server',
    'port',
    'name',
    'ports',
    'up',
    'down',
    'sni',
    'alpn',
    'fingerprint',
    'skip-cert-verify',
    'obfs',
    'hop-interval',
    if (v2) ...[
      'password',
      'obfs-password',
    ] else ...[
      'auth',
      'auth-str',
      'protocol',
    ],
  };
  if (raw.keys.any((k) => !keys.contains(k))) return false;
  if (v2) {
    final auth = _value(raw['password'], _maxSecret);
    if (auth == null) return false;
    node['password'] = auth;
  } else if (raw.containsKey('auth') && raw.containsKey('auth-str')) {
    return false;
  }
  for (final k in [
    'auth',
    'auth-str',
    'obfs',
    'obfs-password',
    'protocol',
    'up',
    'down',
    'ports',
    'fingerprint',
    'sni',
    'alpn',
    'hop-interval',
  ]) {
    if (!raw.containsKey(k)) continue;
    final value = _value(raw[k], _maxSecret);
    final Object? out = switch (k) {
      'alpn' => _alpn(raw[k]),
      'sni' => _host(raw[k]),
      'fingerprint' => _certPin(raw[k]),
      'ports' => _hopPorts(raw[k]),
      'obfs' when v2 => value == 'salamander' ? value : null,
      'up' || 'down' =>
        value != null &&
                RegExp(
                  r'^[1-9]\d{0,7}(?:\s*[kmgt]?bps)?$',
                  caseSensitive: false,
                ).hasMatch(value)
            ? value
            : null,
      'hop-interval' =>
        value != null &&
                RegExp(
                  v2 ? r'^\d{1,5}(?:-\d{1,5})?$' : r'^\d{1,5}$',
                ).hasMatch(value)
            ? (v2 ? value : int.parse(value))
            : null,
      'protocol' =>
        ['udp', 'wechat-video', 'faketcp'].contains(value) ? value : null,
      _ => value,
    };
    if (out == null) return false;
    node[k] = out;
  }
  if (!v2 && (node['up'] == null || node['down'] == null)) return false;
  return !v2 || node.containsKey('obfs') == node.containsKey('obfs-password');
}
