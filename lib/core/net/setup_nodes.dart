/// Turns a pasted subscription into a small, safe list of mihomo (Clash) proxies.
///
/// Accepts a Clash YAML `proxies:` list, a JSON list, a line list of proxy URIs, or a
/// Base64-encoded line list. Only fields this parser knows are copied out; the rest of
/// the subscription (groups, rules, providers, DNS, controllers, listeners) is ignored.
///
/// Supports common SS/SSR, VLESS/VMess, Trojan, Hysteria 1/2, TUIC, AnyTLS,
/// HTTP and SOCKS5 node configurations. A node that needs a plugin or transport this parser
/// cannot express exactly is skipped instead of being reduced to another mode. The
/// subscription's `allowInsecure` is not copied, so certificate checks stay on.
library;

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'subscription_groups.dart';

part 'subscription_hysteria.dart';
part 'subscription_ss.dart';
part 'subscription_tls_nodes.dart';

const _maxBody = 2 * 1024 * 1024;
const _maxNodes = 300;
const _maxLine = 8192;
const _maxName = 80;
const _maxSecret = 512;
const _maxPath = 1024;

const _types = {
  'ss',
  'trojan',
  'vless',
  'vmess',
  'http',
  'socks5',
  'hysteria',
  'hysteria2',
  'ssr',
  'tuic',
  'anytls',
};
const _networks = {'tcp', 'ws', 'grpc', 'h2', 'xhttp'};

const _ssCiphers = {
  'none',
  'aes-128-cfb',
  'aes-192-cfb',
  'aes-256-cfb',
  'aes-128-ctr',
  'aes-192-ctr',
  'aes-256-ctr',
  'aes-128-gcm',
  'aes-192-gcm',
  'aes-256-gcm',
  'aes-128-ccm',
  'aes-256-ccm',
  'rc4-md5',
  'chacha20-ietf',
  'chacha20-ietf-poly1305',
  'xchacha20',
  'xchacha20-ietf-poly1305',
  '2022-blake3-aes-128-gcm',
  '2022-blake3-aes-256-gcm',
  '2022-blake3-chacha20-poly1305',
};
const _vmessCiphers = {
  'auto',
  'aes-128-gcm',
  'chacha20-poly1305',
  'none',
  'zero',
};

final _control = RegExp(r'[\x00-\x1F\x7F]');
final _label = RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$');
final _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Nodes from a subscription body, for the setup screen.
///
/// Throws a [FormatException] without echoing the body when nothing usable is found.
typedef NodeImport = ({
  List<Map<String, Object?>> nodes,
  Map<String, List<String>> groups,
  Set<String> skippedNames,
  int skipped,
});

List<Map<String, Object?>> setupNodes(String body) => importNodes(body).nodes;

class NoUsableNodes extends FormatException {
  const NoUsableNodes() : super('The subscription has no usable nodes.');
}

NodeImport importNodes(String body) {
  final text = _checked(body);
  final trimmed = text.trim();
  if (trimmed.isEmpty) {
    throw const FormatException('The subscription is empty.');
  }

  final nodes = <Map<String, Object?>>[];
  final names = <String>{};
  int total = 0;
  Object? rawGroups;
  final skippedNames = <String>{};
  if (_looksLikeYaml(trimmed)) {
    Object? root;
    try {
      root = loadYaml(trimmed);
    } on Object {
      throw const FormatException('invalid document');
    }
    final rows = root is Map ? root['proxies'] ?? [root] : root;
    if (rows is! List) throw const FormatException('invalid nodes');
    final declared = <String>{};
    for (final raw in rows) {
      final label = raw is Map ? raw['name'] : null;
      if (label is String && !declared.add(label.trim())) {
        throw const FormatException('duplicate name');
      }
      total++;
      final count = nodes.length;
      if (count < _maxNodes) _add(raw, nodes, names);
      if (nodes.length == count && label is String) {
        skippedNames.add(label.trim());
      }
    }
    if (root is Map) rawGroups = root['proxy-groups'];
  } else {
    final lines = trimmed.contains('://')
        ? trimmed
        : _decodeBody(trimmed) ?? trimmed;
    for (final raw in const LineSplitter().convert(lines)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#') || line.startsWith('//')) {
        continue;
      }
      total++;
      if (nodes.length < _maxNodes && line.length <= _maxLine) {
        _addParsed(_fromUri(line), nodes, names);
      }
    }
  }
  if (nodes.isEmpty) {
    throw const NoUsableNodes();
  }
  return (
    nodes: nodes,
    groups: subscriptionGroups(rawGroups, names, skippedNodes: skippedNames),
    skippedNames: skippedNames,
    skipped: total - nodes.length,
  );
}

/// Re-reads nodes saved by the app as a JSON list, applying the same checks.
List<Map<String, Object?>> savedNodes(String body) {
  final trimmed = _checked(body).trim();
  Object? data;
  try {
    data = jsonDecode(trimmed);
  } on FormatException {
    throw const FormatException('The saved nodes are not valid JSON.');
  }
  if (data is! List) {
    throw const FormatException('The saved nodes are not a list.');
  }

  final nodes = <Map<String, Object?>>[];
  final names = <String>{};
  for (final raw in data) {
    _add(raw, nodes, names);
    if (nodes.length == _maxNodes) break;
  }
  if (nodes.isEmpty) {
    throw const FormatException('The saved nodes have no usable entries.');
  }
  return nodes;
}

String _checked(String body) {
  if (body.length > _maxBody) {
    throw const FormatException('The subscription is too large.');
  }
  return body.startsWith('﻿') ? body.substring(1) : body;
}

bool _looksLikeYaml(String text) =>
    text.startsWith('{') ||
    text.startsWith('[') ||
    RegExp(r'^proxies\s*:', multiLine: true).hasMatch(text);

void _add(Object? raw, List<Map<String, Object?>> nodes, Set<String> names) {
  _addParsed(_fromMap(raw), nodes, names);
}

void _addParsed(
  ({Map<String, Object?> node, String fallback})? parsed,
  List<Map<String, Object?>> nodes,
  Set<String> names,
) {
  if (parsed == null || nodes.length == _maxNodes) return;
  nodes.add({'name': _uniqueName(parsed.fallback, names), ...parsed.node});
}

({Map<String, Object?> node, String fallback})? _fromMap(Object? raw) {
  if (raw is! Map) return null;
  final type = _text(raw['type']).toLowerCase();
  if (!_types.contains(type)) return null;
  // Never silently turn a chained, file-backed or unsupported transport into
  // an ordinary single-hop node. Only the explicitly understood map survives.
  const fields = {
    'type',
    'name',
    'server',
    'port',
    'cipher',
    'password',
    'username',
    'uuid',
    'flow',
    'encryption',
    'alterId',
    'aid',
    'scy',
    'security',
    'tls',
    'sni',
    'servername',
    'peer',
    'alpn',
    'client-fingerprint',
    'reality-opts',
    'network',
    'ws-opts',
    'grpc-opts',
    'h2-opts',
    'xhttp-opts',
    'headerType',
    'header-type',
    'tcp-opts',
    'skip-cert-verify',
    'udp',
    'ip-version',
    'headers',
  };
  final ownFields = const {
    'hysteria2',
    'hysteria',
    'tuic',
    'anytls',
    'ssr',
  }.contains(type);
  if (!ownFields &&
      raw.keys.any(
        (k) =>
            !fields.contains(k) &&
            !(k == 'fingerprint' && type == 'vless') &&
            !(type == 'ss' && (k == 'plugin' || k == 'plugin-opts')),
      )) {
    return null;
  }
  final server = _host(raw['server']);
  final port = raw['port'] == null && type == 'http'
      ? (_truthy(raw['tls']) ? 443 : 80)
      : _port(raw['port']);
  if (server == null || port == null) return null;

  final node = <String, Object?>{'type': type, 'server': server, 'port': port};
  switch (type) {
    case 'tuic':
    case 'anytls':
      if (!_tlsNode(node, raw, type)) return null;
      break;
    case 'ssr':
      if (!_ssrNode(node, raw)) return null;
      break;
    case 'hysteria2':
    case 'hysteria':
      if (!_hysteriaNode(node, raw, type == 'hysteria2')) return null;
      break;
    case 'ss':
      final cipher = _text(raw['cipher']).toLowerCase();
      final password = _value(raw['password'], _maxSecret);
      if (!_ssCiphers.contains(cipher) || password == null) return null;
      if (!_ssPlugin(node, raw)) return null;
      node['cipher'] = cipher;
      node['password'] = password;
      break;
    case 'trojan':
      final password = _value(raw['password'], _maxSecret);
      if (password == null) return null;
      node['password'] = password;
      if (!_secure(node, raw, type, trojan: true)) return null;
      if (!_transport(node, raw)) return null;
      break;
    case 'vless':
      final uuid = _text(raw['uuid']).toLowerCase();
      if (!_uuidPattern.hasMatch(uuid)) return null;
      final encryption = _text(raw['encryption']).toLowerCase();
      if (encryption.isNotEmpty && encryption != 'none') return null;
      node['uuid'] = uuid;
      if (_text(raw['fingerprint']).isNotEmpty) {
        final pin = _certPin(raw['fingerprint']);
        if (pin == null ||
            !(_truthy(raw['tls']) ||
                ['tls', 'xtls'].contains(raw['security']))) {
          return null;
        }
        node['fingerprint'] = pin;
      }
      final flow = _token(raw['flow'], 40);
      if (flow != null) node['flow'] = flow;
      if (!_secure(node, raw, type)) return null;
      if (!_transport(node, raw)) return null;
      break;
    case 'vmess':
      final uuid = _text(raw['uuid']).toLowerCase();
      if (!_uuidPattern.hasMatch(uuid)) return null;
      node['uuid'] = uuid;
      node['alterId'] = _alterId(raw['alterId'] ?? raw['aid']);
      final cipher = _text(raw['cipher'] ?? raw['scy']).toLowerCase();
      node['cipher'] = _vmessCiphers.contains(cipher) ? cipher : 'auto';
      if (!_secure(node, raw, type)) return null;
      if (!_transport(node, raw)) return null;
      break;
    case 'http':
    case 'socks5':
      final username = _value(raw['username'], _maxSecret);
      final password = _value(raw['password'], _maxSecret);
      if (username != null) node['username'] = username;
      if (password != null) node['password'] = password;
      if (!_secure(node, raw, type)) return null;
      break;
  }
  return (
    node: node,
    fallback: _value(raw['name'], _maxName) ?? '$type $server:$port',
  );
}

bool _secure(
  Map<String, Object?> node,
  Map raw,
  String type, {
  bool trojan = false,
}) {
  final security = _text(raw['security']).toLowerCase();
  const known = {'', 'none', 'tls', 'reality', 'xtls'};
  if (!known.contains(security)) return false;
  if (trojan && security == 'none') return false;

  final realityRaw = raw['reality-opts'];
  final realityValues =
      realityRaw is Map &&
      (_text(realityRaw['public-key']).isNotEmpty ||
          _text(realityRaw['short-id']).isNotEmpty);
  final hasReality = security == 'reality' || realityValues;
  Map<String, Object?>? reality;
  if (hasReality) {
    reality = _reality(realityRaw);
    if (reality == null) return false;
  }

  final tls =
      trojan ||
      hasReality ||
      _truthy(raw['tls']) ||
      security == 'tls' ||
      security == 'xtls';
  if (tls) {
    // A subscription's allowInsecure is not copied: the app keeps checking
    // certificates itself, so a trojan node still gets TLS.
    if (!trojan) node['tls'] = true;

    final sni = _host(raw['sni'] ?? raw['servername'] ?? raw['peer']);
    if (sni != null) {
      node[type == 'vless' || type == 'vmess' ? 'servername' : 'sni'] = sni;
    }

    final alpn = _alpn(raw['alpn']);
    if (alpn != null) node['alpn'] = alpn;

    final fingerprint = _token(raw['client-fingerprint'], 24);
    if (fingerprint != null) node['client-fingerprint'] = fingerprint;
  }
  if (reality != null) node['reality-opts'] = reality;
  return true;
}

Map<String, Object?>? _reality(Object? raw) {
  if (raw is! Map) return null;
  final publicKey = _token(raw['public-key'], 64);
  if (publicKey == null) return null;
  final rawShort = _text(raw['short-id']);
  if (rawShort.isEmpty) return {'public-key': publicKey};
  final shortId = _token(rawShort, 32);
  if (shortId == null) return null;
  return {'public-key': publicKey, 'short-id': shortId};
}

bool _transport(Map<String, Object?> node, Map raw) {
  final requested = _text(raw['network']).toLowerCase();
  final network = requested.isEmpty || requested == 'raw' ? 'tcp' : requested;
  if (!_networks.contains(network)) return false;
  if ((network == 'xhttp' && node['type'] != 'vless') ||
      (network == 'h2' && node['type'] == 'trojan')) {
    return false;
  }
  for (final k in ['ws', 'grpc', 'xhttp', 'h2']) {
    if (k != network && raw.containsKey('$k-opts')) return false;
  }
  if (network == 'h2' || network == 'xhttp') {
    final opts = raw['$network-opts'];
    if (opts != null) {
      if (opts is! Map ||
          opts.keys.any(
            (k) =>
                !{'host', 'path', if (network == 'xhttp') 'mode'}.contains(k),
          )) {
        return false;
      }
      final copy = <String, Object?>{};
      if (opts.containsKey('path')) {
        final path = _path(opts['path']);
        if (path == null) return false;
        copy['path'] = path;
      }
      if (opts.containsKey('host')) {
        if (network == 'h2') {
          final hosts = opts['host'];
          if (hosts is! List ||
              hosts.isEmpty ||
              hosts.length > 32 ||
              hosts.any((h) => _host(h) == null)) {
            return false;
          }
          copy['host'] = [for (final h in hosts) _host(h)!];
        } else {
          final h = _host(opts['host']);
          if (h == null) return false;
          copy['host'] = h;
        }
      }
      if (opts.containsKey('mode')) {
        if (!{
          'auto',
          'packet-up',
          'stream-up',
          'stream-one',
        }.contains(opts['mode'])) {
          return false;
        }
        copy['mode'] = opts['mode'];
      }
      node['$network-opts'] = copy;
    }
  }

  final header = _text(raw['headerType'] ?? raw['header-type']).toLowerCase();
  if (network == 'tcp' && header.isNotEmpty && header != 'none') return false;
  if (raw['tcp-opts'] is Map && (raw['tcp-opts'] as Map).isNotEmpty) {
    return false;
  }
  node['network'] = network;

  if (network == 'ws') {
    final opts = raw['ws-opts'];
    if (opts != null && opts is! Map) return false;
    String? path;
    String? host;
    if (opts is Map) {
      if (_text(opts['path']).isNotEmpty) {
        path = _path(opts['path']);
        if (path == null) return false;
      }
      final headers = opts['headers'];
      if (headers != null) {
        if (headers is! Map) return false;
        final rawHost = headers['Host'] ?? headers['host'];
        if (_text(rawHost).isNotEmpty) {
          host = _host(rawHost);
          if (host == null) return false;
        }
      }
    }
    final ws = <String, Object?>{
      'path': ?path,
      'headers': ?(host == null ? null : {'Host': host}),
    };
    if (opts is Map) {
      for (final k in [
        'v2ray-http-upgrade',
        'v2ray-http-upgrade-fast-open',
        'max-early-data',
        'early-data-header-name',
      ]) {
        if (!opts.containsKey(k)) continue;
        final v = opts[k];
        if (k == 'max-early-data') {
          final n = int.tryParse(_text(v));
          if (n == null || n < 0 || n > 65535) return false;
          ws[k] = n;
        } else if (k == 'early-data-header-name') {
          final h = _text(v);
          if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(h)) return false;
          ws[k] = h;
        } else if (v is bool) {
          ws[k] = v;
        } else {
          return false;
        }
      }
    }
    if (ws.isNotEmpty) node['ws-opts'] = ws;
  }

  if (network == 'grpc' && raw['grpc-opts'] != null) {
    final grpc = raw['grpc-opts'];
    if (grpc is! Map) return false;
    if (grpc['grpc-service-name'] != null) {
      final service = _value(grpc['grpc-service-name'], 256);
      if (service == null) {
        if (_text(grpc['grpc-service-name']).isNotEmpty) return false;
      } else {
        node['grpc-opts'] = {'grpc-service-name': service};
      }
    }
  }
  return true;
}

({Map<String, Object?> node, String fallback})? _fromUri(String line) {
  try {
    final scheme = line.split(':').first.toLowerCase();
    if (const {'hysteria', 'hysteria2', 'hy2'}.contains(scheme)) {
      return _fromMap(_hysteriaShare(line));
    }
    if (scheme == 'ssr') return _fromMap(_ssrShare(line));
    return _standardUri(line);
  } on FormatException {
    return null;
  }
}

({Map<String, Object?> node, String fallback})? _standardUri(String line) {
  Uri uri;
  try {
    uri = Uri.parse(line);
  } on FormatException {
    return null;
  }
  final scheme = uri.scheme.toLowerCase();
  Map<String, String> params;
  try {
    params = _params(uri);
  } on FormatException {
    return null;
  }
  if (scheme == 'tuic' || scheme == 'anytls') {
    return _fromMap(_tlsShare(uri, params));
  }
  if (scheme == 'ss') {
    if (params.keys.any((k) => k != 'plugin')) return null;
    return _ss(uri, line, _decode(uri.fragment).trim(), params['plugin']);
  }
  const known = {
    'security',
    'sni',
    'peer',
    'allowinsecure',
    'insecure',
    'alpn',
    'type',
    'network',
    'path',
    'host',
    'servicename',
    'service-name',
    'headertype',
    'header-type',
    'encryption',
    'flow',
    'fp',
    'fingerprint',
    'pbk',
    'public-key',
    'sid',
    'short-id',
    'tls',
  };
  if ((scheme == 'vless' || scheme == 'trojan') &&
      (params['type'] ?? params['network']) == 'raw') {
    params['type'] = 'tcp';
  }
  final ws = {
    'ws',
    'httpupgrade',
  }.contains(params['type'] ?? params['network']);
  // Some VLESS exporters include the QUIC form's defaults even for WS/TCP.
  // A non-default QUIC setting must not silently downgrade to another transport.
  if (scheme == 'vless' &&
      {'', 'none'}.contains(params['quicsecurity']?.toLowerCase())) {
    params.remove('quicsecurity');
  }
  if (params.keys.any(
    (k) =>
        !known.contains(k) &&
        !(scheme == 'vless' && k == 'pcs') &&
        !(ws && {'ed', 'eh'}.contains(k)) &&
        !(scheme == 'vless' &&
            (params['type'] ?? params['network']) == 'xhttp' &&
            k == 'mode'),
  )) {
    return null;
  }
  if (!{'vless', 'trojan'}.contains(scheme) &&
      params.keys.any(
        (k) => !{'tls', 'sni', 'allowinsecure', 'insecure'}.contains(k),
      )) {
    return null;
  }
  final name = _decode(uri.fragment).trim();
  final server = _host(uri.host);
  final port =
      _port(uri.hasPort ? uri.port : null) ??
      (scheme == 'http'
          ? 80
          : scheme == 'https'
          ? 443
          : null);

  switch (scheme) {
    case 'trojan':
      if (server == null || port == null) return null;
      final password = _value(_decode(uri.userInfo), _maxSecret);
      if (password == null) return null;
      final raw = <String, Object?>{
        'type': 'trojan',
        'name': name,
        'server': server,
        'port': port,
        'password': password,
        'security': params['security'],
        'sni': params['sni'] ?? params['peer'],
        'skip-cert-verify': params['allowinsecure'] ?? params['insecure'],
        'alpn': params['alpn'],
      };
      _putTransport(
        raw,
        params['type'] ?? params['network'],
        params['path'],
        params['host'],
        params['servicename'] ?? params['service-name'],
        params['headertype'] ?? params['header-type'],
      );
      if (!_shareWs(raw, params)) return null;
      if (raw['network'] == 'xhttp' && params.containsKey('mode')) {
        (raw['xhttp-opts'] as Map)['mode'] = params['mode'];
      }
      return _fromMap(raw);
    case 'vless':
      if (server == null || port == null) return null;
      final uuid = _text(_decode(uri.userInfo)).toLowerCase();
      final raw = <String, Object?>{
        'type': 'vless',
        'name': name,
        'server': server,
        'port': port,
        'uuid': uuid,
        'encryption': params['encryption'],
        if (_text(params['pcs']).isNotEmpty) 'fingerprint': params['pcs'],
        'security': params['security'],
        'flow': params['flow'],
        'sni': params['sni'] ?? params['peer'],
        'skip-cert-verify': params['allowinsecure'] ?? params['insecure'],
        'alpn': params['alpn'],
        'client-fingerprint': params['fp'] ?? params['fingerprint'],
        'reality-opts': {
          'public-key': params['pbk'] ?? params['public-key'],
          'short-id': params['sid'] ?? params['short-id'],
        },
      };
      _putTransport(
        raw,
        params['type'] ?? params['network'],
        params['path'],
        params['host'],
        params['servicename'] ?? params['service-name'],
        params['headertype'] ?? params['header-type'],
      );
      if (!_shareWs(raw, params)) return null;
      if (raw['network'] == 'xhttp' && params.containsKey('mode')) {
        (raw['xhttp-opts'] as Map)['mode'] = params['mode'];
      }
      return _fromMap(raw);
    case 'vmess':
      return _vmess(line, name);
    case 'http':
    case 'https':
      if (server == null || port == null) return null;
      final userInfo = _decode(uri.userInfo);
      final colon = userInfo.indexOf(':');
      final raw = <String, Object?>{
        'type': 'http',
        'name': name,
        'server': server,
        'port': port,
        'username': colon < 0 ? userInfo : userInfo.substring(0, colon),
        'password': colon < 0 ? null : userInfo.substring(colon + 1),
        'tls': scheme == 'https' ? true : params['tls'],
        'sni': params['sni'],
        'skip-cert-verify': params['allowinsecure'] ?? params['insecure'],
      };
      return _fromMap(raw);
    case 'socks5':
    case 'socks5h':
    case 'socks':
      if (server == null || port == null) return null;
      final userInfo = _decode(uri.userInfo);
      final colon = userInfo.indexOf(':');
      final raw = <String, Object?>{
        'type': 'socks5',
        'name': name,
        'server': server,
        'port': port,
        'username': colon < 0 ? userInfo : userInfo.substring(0, colon),
        'password': colon < 0 ? null : userInfo.substring(colon + 1),
        'tls': params['tls'],
        'skip-cert-verify': params['allowinsecure'] ?? params['insecure'],
      };
      return _fromMap(raw);
  }
  return null;
}

({Map<String, Object?> node, String fallback})? _ss(
  Uri uri,
  String line,
  String name,
  String? plugin,
) {
  var userInfo = _decode(uri.userInfo);
  String? host;
  int? port;

  if (uri.userInfo.isNotEmpty) {
    host = _host(uri.host);
    port = _port(uri.hasPort ? uri.port : null);
  } else {
    // Legacy `ss://BASE64(method:password@host:port)`.
    final payload = line
        .substring(line.indexOf('://') + 3)
        .split('#')
        .first
        .split('?')
        .first;
    final decoded = _decodeBase64(payload);
    if (decoded == null) return null;
    final at = decoded.lastIndexOf('@');
    if (at < 1) return null;
    userInfo = decoded.substring(0, at);
    final hostPort = decoded.substring(at + 1);
    if (hostPort.startsWith('[')) {
      final close = hostPort.indexOf(']');
      if (close < 0 ||
          close + 1 >= hostPort.length ||
          hostPort[close + 1] != ':') {
        return null;
      }
      host = _host(hostPort.substring(0, close + 1));
      port = _port(hostPort.substring(close + 2));
    } else {
      final colon = hostPort.lastIndexOf(':');
      if (colon < 1) return null;
      host = _host(hostPort.substring(0, colon));
      port = _port(hostPort.substring(colon + 1));
    }
  }
  if (!userInfo.contains(':')) userInfo = _decodeBase64(userInfo) ?? '';
  final colon = userInfo.indexOf(':');
  if (colon < 1 || host == null || port == null) return null;

  final opts = plugin == null ? null : _sip002(plugin);
  if (plugin != null && opts == null) return null;
  final raw = <String, Object?>{
    ...?opts,
    'type': 'ss',
    'name': name,
    'server': host,
    'port': port,
    'cipher': userInfo.substring(0, colon),
    'password': userInfo.substring(colon + 1),
  };
  return _fromMap(raw);
}

({Map<String, Object?> node, String fallback})? _vmess(
  String line,
  String name,
) {
  final payload = line
      .substring(line.indexOf('://') + 3)
      .split('#')
      .first
      .split('?')
      .first;
  final decoded = _decodeBase64(payload);
  if (decoded == null) return null;
  Object? json;
  try {
    json = jsonDecode(decoded);
  } on FormatException {
    return null;
  }
  if (json is! Map) return null;
  final raw = <String, Object?>{
    'type': 'vmess',
    'name': name.isEmpty ? json['ps'] : name,
    'server': json['add'],
    'port': json['port'],
    'uuid': json['id'],
    'aid': json['aid'],
    'cipher': json['scy'],
    'tls': json['tls'],
    'security': json['security'],
    'sni': json['sni'],
    'reality-opts': {'public-key': json['pbk'], 'short-id': json['sid']},
    'skip-cert-verify': json['allowInsecure'] ?? json['insecure'],
    'alpn': json['alpn'],
    'client-fingerprint': json['fp'],
  };
  _putTransport(
    raw,
    json['net'],
    json['path'],
    json['host'],
    json['serviceName'],
    json['type'],
  );
  return _fromMap(raw);
}

bool _shareWs(Map<String, Object?> raw, Map<String, String> params) {
  final upgrade = raw['network'] == 'httpupgrade';
  if (!upgrade && raw['network'] != 'ws') return true;
  final opts = Map<String, Object?>.from(raw['ws-opts'] as Map? ?? {});
  if (upgrade) {
    raw['network'] = 'ws';
    opts['v2ray-http-upgrade'] = true;
    final path = params['path'], host = params['host'];
    if (path != null && path.isNotEmpty) opts['path'] = path;
    if (host != null && host.isNotEmpty) opts['headers'] = {'Host': host};
  }
  if (params.containsKey('ed')) {
    final n = int.tryParse(params['ed']!);
    if (n == null || n < 0 || n > 65535) return false;
    if (upgrade) {
      opts['v2ray-http-upgrade-fast-open'] = true;
    } else {
      opts['max-early-data'] = n;
      opts['early-data-header-name'] = 'Sec-WebSocket-Protocol';
    }
  }
  if (params.containsKey('eh')) opts['early-data-header-name'] = params['eh'];
  raw['ws-opts'] = opts;
  return true;
}

void _putTransport(
  Map<String, Object?> raw,
  Object? network,
  Object? path,
  Object? host,
  Object? service,
  Object? headerType,
) {
  final value = _text(network).toLowerCase();
  if (value.isNotEmpty) raw['network'] = value;
  final header = _text(headerType);
  if (header.isNotEmpty) raw['headerType'] = header;

  final pathText = _text(path);
  final hostText = _text(host);
  if (value == 'http' || value == 'h2' || value == 'xhttp') {
    final h2 = value != 'xhttp';
    raw['network'] = h2 ? 'h2' : 'xhttp';
    raw[h2 ? 'h2-opts' : 'xhttp-opts'] = {
      if (pathText.isNotEmpty) 'path': pathText,
      if (hostText.isNotEmpty) 'host': h2 ? hostText.split(',') : hostText,
    };
  }
  if (value == 'ws' && (pathText.isNotEmpty || hostText.isNotEmpty)) {
    raw['ws-opts'] = {
      if (pathText.isNotEmpty) 'path': pathText,
      if (hostText.isNotEmpty) 'headers': {'Host': hostText},
    };
  }
  final serviceText = _text(service);
  if (value == 'grpc' && serviceText.isNotEmpty) {
    raw['grpc-opts'] = {'grpc-service-name': serviceText};
  }
}

Map<String, String> _params(Uri uri) {
  final out = <String, String>{};
  for (final entry in uri.queryParametersAll.entries) {
    final key = entry.key.toLowerCase();
    if (entry.value.length != 1 || out.containsKey(key)) {
      throw const FormatException('duplicate option');
    }
    out[key] = entry.value.single;
  }
  return out;
}

String _uniqueName(String raw, Set<String> names) {
  var base = raw
      .replaceAll(_control, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (base.isEmpty) base = 'node';
  if (base.length > _maxName) base = base.substring(0, _maxName);
  var name = base;
  var count = 2;
  while (!names.add(name)) {
    final suffix = ' $count';
    final room = _maxName - suffix.length;
    name = '${base.length > room ? base.substring(0, room) : base}$suffix';
    count++;
  }
  return name;
}

String _text(Object? raw) => raw is String
    ? raw.trim()
    : raw is num || raw is bool
    ? '$raw'
    : '';

String? _value(Object? raw, int max) {
  final value = _text(raw);
  if (value.isEmpty || value.length > max || _control.hasMatch(value)) {
    return null;
  }
  return value;
}

String? _token(Object? raw, int max) {
  final value = _value(raw, max);
  return value != null && RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(value)
      ? value
      : null;
}

String? _host(Object? raw) {
  var value = _value(raw, 253);
  if (value == null) return null;
  if (value.startsWith('[') && value.endsWith(']')) {
    value = value.substring(1, value.length - 1);
  }
  if (value.contains(':')) {
    final ip = InternetAddress.tryParse(value);
    return ip != null && ip.type == InternetAddressType.IPv6 ? value : null;
  }
  final wildcard = value.startsWith('*.');
  final body = wildcard ? value.substring(2) : value;
  if (body.isEmpty) return null;
  final trimmed = body.endsWith('.')
      ? body.substring(0, body.length - 1)
      : body;
  final labels = trimmed.split('.');
  if (labels.length > 127) return null;
  for (final label in labels) {
    if (!_label.hasMatch(label)) return null;
  }
  if (labels.length == 4 &&
      labels.every((label) => RegExp(r'^\d+$').hasMatch(label))) {
    final ip = InternetAddress.tryParse(trimmed);
    if (ip == null || ip.type != InternetAddressType.IPv4) return null;
  }
  return wildcard ? '*.$trimmed' : trimmed;
}

int? _port(Object? raw) {
  final text = _text(raw);
  if (!RegExp(r'^\d{1,5}$').hasMatch(text)) return null;
  final value = int.parse(text);
  return value > 0 && value <= 65535 ? value : null;
}

int _alterId(Object? raw) {
  final value = raw is int ? raw : int.tryParse(_text(raw));
  return value != null && value >= 0 && value <= 65535 ? value : 0;
}

bool _truthy(Object? raw) =>
    raw == true ||
    (raw is String &&
        const {'1', 'true', 'yes', 'on'}.contains(raw.toLowerCase()));

String? _path(Object? raw) {
  final value = _value(raw, _maxPath);
  return value != null && value.startsWith('/') ? value : null;
}

List<String>? _alpn(Object? raw) {
  final values = raw is List
      ? raw.map(_text)
      : raw is String
      ? raw.split(RegExp(r'[,|]'))
      : const <String>[];
  final out = <String>[];
  for (final value in values) {
    final item = value.trim();
    if (RegExp(r'^[A-Za-z0-9./_-]{1,20}$').hasMatch(item) &&
        !out.contains(item)) {
      out.add(item);
    }
    if (out.length == 4) break;
  }
  return out.isEmpty ? null : out;
}

String _decode(String value) {
  try {
    return Uri.decodeComponent(value);
  } on FormatException {
    return value;
  }
}

String? _decodeBase64(String value) {
  var text = value
      .replaceAll(RegExp(r'\s'), '')
      .replaceAll('-', '+')
      .replaceAll('_', '/');
  if (text.isEmpty || !RegExp(r'^[A-Za-z0-9+/]+=*$').hasMatch(text)) {
    return null;
  }
  text = text.padRight((text.length + 3) ~/ 4 * 4, '=');
  try {
    return utf8.decode(base64.decode(text));
  } on FormatException {
    return null;
  }
}

String? _decodeBody(String text) {
  if (text.length > _maxBody * 2) return null;
  return _decodeBase64(text);
}
