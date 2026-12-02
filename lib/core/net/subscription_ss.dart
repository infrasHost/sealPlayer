part of 'setup_nodes.dart';

// SIP002 plugin names below denote mihomo's built-in adapters, never executables.
bool _ssPlugin(Map<String, Object?> node, Map raw) {
  if (!raw.containsKey('plugin')) return !raw.containsKey('plugin-opts');
  final kind = raw['plugin'], options = raw['plugin-opts'];
  final obfs = kind == 'obfs' || kind == 'obfs-local' || kind == 'simple-obfs';
  if ((!obfs && kind != 'v2ray-plugin') || options is! Map) return false;
  final keys = obfs
      ? {'mode', 'host'}
      : {
          'mode',
          'host',
          'path',
          'tls',
          'mux',
          'skip-cert-verify',
          'fingerprint',
        };
  if (options.keys.any((k) => !keys.contains(k))) return false;
  final mode = options['mode'];
  if (obfs ? !{'tls', 'http'}.contains(mode) : mode != 'websocket') {
    return false;
  }
  final opts = <String, Object?>{'mode': mode};
  for (final k in options.keys) {
    final v = options[k];
    if (k == 'mode' || k == 'skip-cert-verify') continue;
    final result = switch (k) {
      'host' => _host(v),
      'path' => _path(v),
      'fingerprint' => _certPin(v),
      'tls' || 'mux' => switch (_text(v).toLowerCase()) {
        'true' || '1' => true,
        'false' || '0' => false,
        _ => null,
      },
      _ => null,
    };
    if (result == null) return false;
    opts[k as String] = result;
  }
  if (opts.containsKey('fingerprint') && opts['tls'] != true) return false;
  node['plugin'] = obfs ? 'obfs' : 'v2ray-plugin';
  node['plugin-opts'] = opts;
  return true;
}

Map<String, Object?>? _sip002(String plugin) {
  final parts = plugin.split(';'), name = parts.first;
  final obfs = {'simple-obfs', 'obfs-local', 'obfs'}.contains(name);
  if (!obfs && name != 'v2ray-plugin') return null;
  final options = <String, Object?>{};
  for (final term in parts.skip(1)) {
    if (term.isEmpty) continue;
    final i = term.indexOf('='), key = i < 0 ? term : term.substring(0, i);
    final k = obfs
        ? switch (key) {
            'obfs' => 'mode',
            'obfs-host' => 'host',
            _ => key,
          }
        : key;
    if (options.containsKey(k)) return null;
    options[k] = i < 0 ? true : term.substring(i + 1);
  }
  if (!obfs) options.putIfAbsent('mode', () => 'websocket');
  return {'plugin': name, 'plugin-opts': options};
}

Map<String, Object?>? _ssrShare(String line) {
  final text = _decodeBase64(line.substring(line.indexOf('://') + 3));
  if (text == null) return null;
  final split = text.indexOf('/?');
  final fields = (split < 0 ? text : text.substring(0, split)).split(':');
  if (fields.length != 6) return null;
  final params = split < 0
      ? <String, String>{}
      : _params(Uri.parse('ssr://localhost/?${text.substring(split + 2)}'));
  if (params.keys.any(
        (k) => !{
          'remarks',
          'group',
          'obfsparam',
          'protoparam',
          'udpport',
          'uot',
        }.contains(k),
      ) ||
      !{null, '', '0'}.contains(params['udpport']) ||
      !{null, '', '0'}.contains(params['uot'])) {
    return null;
  }
  final raw = <String, Object?>{
    'type': 'ssr',
    'server': fields[0],
    'port': fields[1],
    'protocol': fields[2],
    'cipher': fields[3],
    'obfs': fields[4],
    'password': _decodeBase64(fields[5]),
  };
  for (final (a, b) in [
    ('remarks', 'name'),
    ('obfsparam', 'obfs-param'),
    ('protoparam', 'protocol-param'),
  ]) {
    final input = params[a];
    if (input == null || input.isEmpty) continue;
    final value = _decodeBase64(input);
    if (value == null) return null;
    raw[b] = value;
  }
  return raw;
}

bool _ssrNode(Map<String, Object?> node, Map raw) {
  if (raw.keys.any(
    (k) => !{
      'name',
      'type',
      'server',
      'port',
      'password',
      'cipher',
      'protocol',
      'obfs',
      'obfs-param',
      'protocol-param',
      'udp',
    }.contains(k),
  )) {
    return false;
  }
  for (final k in [
    'password',
    'cipher',
    'protocol',
    'obfs',
    'obfs-param',
    'protocol-param',
  ]) {
    if (k.endsWith('-param') && !raw.containsKey(k)) continue;
    final v = {'cipher', 'protocol', 'obfs'}.contains(k)
        ? _token(raw[k], 64)
        : _value(raw[k], _maxSecret);
    if (v == null) return false;
    node[k] = v;
  }
  if (raw.containsKey('udp')) {
    if (raw['udp'] is! bool) return false;
    node['udp'] = raw['udp'];
  }
  return true;
}
