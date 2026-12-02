part of 'setup_nodes.dart';

// TUIC v4 authenticates with a token, TUIC v5 and AnyTLS with a secret
// (UUID + password, or password). The subscription's allowInsecure is accepted
// but not copied, so certificate checks stay on. A certificate pin is a
// SHA-256 digest, not a uTLS client fingerprint, and is always kept.

const _tuicControllers = {'cubic', 'new_reno', 'bbr'};
const _tuicRelayModes = {'native', 'quic'};
const _tuicProfiles = {'standard', 'conservative', 'aggressive'};

const _tuicParams = {
  'token',
  'uuid',
  'password',
  'insecure',
  'allowinsecure',
  'sni',
  'peer',
  'alpn',
  'pinsha256',
  'fingerprint',
  'congestion_control',
  'congestion-controller',
  'udp_relay_mode',
  'udp-relay-mode',
  'disable_sni',
  'disable-sni',
  'reduce_rtt',
  'reduce-rtt',
  'heartbeat_interval',
  'heartbeat-interval',
  'request_timeout',
  'request-timeout',
  'max_udp_relay_packet_size',
  'max-udp-relay-packet-size',
  'fast_open',
  'fast-open',
  'max_open_streams',
  'max-open-streams',
  'cwnd',
  'bbr_profile',
  'bbr-profile',
  'recv_window_conn',
  'recv-window-conn',
  'recv_window',
  'recv-window',
  'disable_mtu_discovery',
  'disable-mtu-discovery',
  'max_datagram_frame_size',
  'max-datagram-frame-size',
  'udp_over_stream',
  'udp-over-stream',
  'udp_over_stream_version',
  'udp-over-stream-version',
  'ip',
  'name_cert_verify',
  'name-cert-verify',
};

const _anytlsParams = {
  'password',
  'insecure',
  'allowinsecure',
  'sni',
  'peer',
  'alpn',
  'security',
  'hpkp',
  'pinsha256',
  'fingerprint',
  'fp',
  'client_fingerprint',
  'client-fingerprint',
  'udp',
  'client_metadata',
  'client-metadata',
  'idle_session_check_interval',
  'idle-session-check-interval',
  'idle_session_timeout',
  'idle-session-timeout',
  'min_idle_session',
  'min-idle-session',
  'disable_reuse',
  'disable-reuse',
  'name_cert_verify',
  'name-cert-verify',
};

bool? _tlsBool(Object? raw) {
  final value = _text(raw).toLowerCase();
  if (const {'1', 'true', 'yes', 'on'}.contains(value)) return true;
  if (const {'0', 'false', 'no', 'off'}.contains(value)) return false;
  return null;
}

int? _tlsInt(Object? raw, int min, int max) {
  final value = _text(raw);
  if (!RegExp(r'^\d{1,10}$').hasMatch(value)) return null;
  final parsed = int.parse(value);
  return parsed >= min && parsed <= max ? parsed : null;
}

String? _tlsEnum(Object? raw, Set<String> values) {
  final value = _text(raw).toLowerCase();
  return values.contains(value) ? value : null;
}

String? _tlsIp(Object? raw) {
  final value = _host(raw);
  return value != null && InternetAddress.tryParse(value) != null
      ? value
      : null;
}

Map<String, Object?>? _tlsShare(Uri uri, Map<String, String> params) {
  final type = uri.scheme.toLowerCase();
  if (type != 'tuic' && type != 'anytls') return null;
  final server = _host(uri.host);
  final port = _port(uri.hasPort ? uri.port : null);
  if (server == null ||
      port == null ||
      !(uri.path.isEmpty || uri.path == '/') ||
      params.keys.any(
        (key) => !(type == 'tuic' ? _tuicParams : _anytlsParams).contains(key),
      )) {
    return null;
  }

  final raw = <String, Object?>{
    'type': type,
    'name': _decode(uri.fragment).trim(),
    'server': server,
    'port': port,
  };
  if (type == 'tuic') {
    final info = uri.userInfo;
    final colon = info.indexOf(':');
    final hasToken = params.containsKey('token');
    final hasPair =
        params.containsKey('uuid') || params.containsKey('password');
    if (colon >= 0) {
      if (hasToken || hasPair) return null;
      raw['uuid'] = _decode(info.substring(0, colon));
      raw['password'] = _decode(info.substring(colon + 1));
    } else if (info.isNotEmpty) {
      if (hasToken || hasPair) return null;
      raw['token'] = _decode(info);
    } else if (hasToken) {
      raw['token'] = params['token'];
    } else if (hasPair) {
      raw['uuid'] = params['uuid'];
      raw['password'] = params['password'];
    } else {
      return null;
    }
  } else {
    if (params.containsKey('security') &&
        !const {'', 'tls'}.contains(_text(params['security']).toLowerCase())) {
      return null;
    }
    final info = uri.userInfo;
    final colon = info.indexOf(':');
    final given = params['password'];
    if (info.isNotEmpty) {
      // The canonical scheme is username:password. A secret alone is
      // also accepted and repeated as the username, as mihomo's converter does.
      final secret = _decode(colon < 0 ? info : info.substring(colon + 1));
      if (given != null && given != secret) return null;
      final username = _decode(colon < 0 ? info : info.substring(0, colon));
      if (username.isNotEmpty) raw['username'] = username;
      raw['password'] = secret;
    } else if (given != null) {
      raw['password'] = given;
    }
  }

  var conflict = false;
  void take(String key, List<String> names) {
    String? found;
    for (final name in names) {
      if (!params.containsKey(name)) continue;
      final value = params[name]!;
      if (found != null && found != value) conflict = true;
      found = value;
    }
    if (found != null) raw[key] = found;
  }

  take('sni', ['sni', 'peer']);
  take('alpn', ['alpn']);
  take('fingerprint', ['hpkp', 'pinsha256', 'fingerprint']);
  take('allowinsecure', ['allowinsecure', 'insecure']);
  if (type == 'tuic') {
    take('congestion-controller', [
      'congestion_control',
      'congestion-controller',
    ]);
    take('udp-relay-mode', ['udp_relay_mode', 'udp-relay-mode']);
    take('disable-sni', ['disable_sni', 'disable-sni']);
    take('reduce-rtt', ['reduce_rtt', 'reduce-rtt']);
    take('heartbeat-interval', ['heartbeat_interval', 'heartbeat-interval']);
    take('request-timeout', ['request_timeout', 'request-timeout']);
    take('max-udp-relay-packet-size', [
      'max_udp_relay_packet_size',
      'max-udp-relay-packet-size',
    ]);
    take('fast-open', ['fast_open', 'fast-open']);
    take('max-open-streams', ['max_open_streams', 'max-open-streams']);
    take('cwnd', ['cwnd']);
    take('bbr-profile', ['bbr_profile', 'bbr-profile']);
    take('recv-window-conn', ['recv_window_conn', 'recv-window-conn']);
    take('recv-window', ['recv_window', 'recv-window']);
    take('disable-mtu-discovery', [
      'disable_mtu_discovery',
      'disable-mtu-discovery',
    ]);
    take('max-datagram-frame-size', [
      'max_datagram_frame_size',
      'max-datagram-frame-size',
    ]);
    take('udp-over-stream', ['udp_over_stream', 'udp-over-stream']);
    take('udp-over-stream-version', [
      'udp_over_stream_version',
      'udp-over-stream-version',
    ]);
    take('ip', ['ip']);
    take('name-cert-verify', ['name_cert_verify', 'name-cert-verify']);
  } else {
    take('client-fingerprint', [
      'fp',
      'client_fingerprint',
      'client-fingerprint',
    ]);
    take('udp', ['udp']);
    take('client-metadata', ['client_metadata', 'client-metadata']);
    take('idle-session-check-interval', [
      'idle_session_check_interval',
      'idle-session-check-interval',
    ]);
    take('idle-session-timeout', [
      'idle_session_timeout',
      'idle-session-timeout',
    ]);
    take('min-idle-session', ['min_idle_session', 'min-idle-session']);
    take('disable-reuse', ['disable_reuse', 'disable-reuse']);
    take('name-cert-verify', ['name_cert_verify', 'name-cert-verify']);
    // Share links enable UDP, as mihomo's own converter does. YAML keeps the
    // option's own default.
    if (!raw.containsKey('udp')) raw['udp'] = true;
  }
  return conflict ? null : raw;
}

bool _tlsNode(Map<String, Object?> node, Map raw, String type) {
  if (type == 'tuic') return _tuicNode(node, raw);
  if (type == 'anytls') return _anytlsNode(node, raw);
  return false;
}

bool _tuicNode(Map<String, Object?> node, Map raw) {
  const keys = {
    'type',
    'server',
    'port',
    'name',
    'token',
    'uuid',
    'password',
    'congestion-controller',
    'udp-relay-mode',
    'alpn',
    'sni',
    'disable-sni',
    'reduce-rtt',
    'heartbeat-interval',
    'request-timeout',
    'max-udp-relay-packet-size',
    'fast-open',
    'max-open-streams',
    'cwnd',
    'bbr-profile',
    'recv-window-conn',
    'recv-window',
    'disable-mtu-discovery',
    'max-datagram-frame-size',
    'udp-over-stream',
    'udp-over-stream-version',
    'ip',
    'name-cert-verify',
    'fingerprint',
    'allowinsecure',
    'insecure',
    'skip-cert-verify',
    'udp',
  };
  if (raw.keys.any((key) => !keys.contains(key))) return false;

  if (raw.containsKey('skip-cert-verify') &&
      _tlsBool(raw['skip-cert-verify']) == null) {
    return false;
  }
  if (raw.containsKey('udp') && _tlsBool(raw['udp']) != true) return false;
  if (raw.containsKey('token')) {
    final token = _value(raw['token'], _maxSecret);
    if (token == null ||
        raw.containsKey('uuid') ||
        raw.containsKey('password')) {
      return false;
    }
    node['token'] = token;
  } else {
    final uuid = _text(raw['uuid']).toLowerCase();
    final password = _value(raw['password'], _maxSecret);
    if (!_uuidPattern.hasMatch(uuid) || password == null) return false;
    node['uuid'] = uuid;
    node['password'] = password;
  }

  return _tlsFields(node, raw, tuic: true);
}

bool _anytlsNode(Map<String, Object?> node, Map raw) {
  const keys = {
    'type',
    'server',
    'port',
    'name',
    'username',
    'password',
    'sni',
    'alpn',
    'security',
    'client-fingerprint',
    'fingerprint',
    'udp',
    'client-metadata',
    'idle-session-check-interval',
    'idle-session-timeout',
    'min-idle-session',
    'disable-reuse',
    'name-cert-verify',
    'allowinsecure',
    'insecure',
    'skip-cert-verify',
  };
  if (raw.keys.any((key) => !keys.contains(key))) return false;
  if (raw.containsKey('skip-cert-verify') &&
      _tlsBool(raw['skip-cert-verify']) == null) {
    return false;
  }

  final password = _value(raw['password'], _maxSecret);
  if (password == null) return false;
  node['password'] = password;
  final username = _value(raw['username'], _maxSecret);
  if (raw.containsKey('username')) {
    if (username == null) return false;
    node['username'] = username;
  }

  return _tlsFields(node, raw, tuic: false);
}

bool _tlsFields(Map<String, Object?> node, Map raw, {required bool tuic}) {
  for (final key in tuic ? _tuicFields : _anytlsFields) {
    if (!raw.containsKey(key)) continue;
    final value = raw[key];
    if (key == 'allowinsecure' || key == 'insecure') {
      if (_tlsBool(value) == null) return false;
      continue;
    }
    if (key == 'security') {
      if (!const {'', 'tls'}.contains(_text(value).toLowerCase())) return false;
      continue;
    }
    final Object? out = switch (key) {
      'sni' || 'name-cert-verify' => _host(value),
      'username' => _value(value, _maxSecret),
      'alpn' => _alpn(value),
      'fingerprint' => _certPin(value),
      'disable-sni' ||
      'reduce-rtt' ||
      'fast-open' ||
      'disable-mtu-discovery' ||
      'udp-over-stream' ||
      'udp' ||
      'disable-reuse' => _tlsBool(value),
      'congestion-controller' => _tlsEnum(value, _tuicControllers),
      'udp-relay-mode' => _tlsEnum(value, _tuicRelayModes),
      'bbr-profile' => _tlsEnum(value, _tuicProfiles),
      'heartbeat-interval' => _tlsInt(value, 1, 3600000),
      'request-timeout' => _tlsInt(value, 1, 600000),
      'max-udp-relay-packet-size' => _tlsInt(value, 1, 65535),
      'max-open-streams' => _tlsInt(value, 1, 65535),
      'cwnd' => _tlsInt(value, 1, 1000000),
      'recv-window-conn' || 'recv-window' => _tlsInt(value, 1, 2147483647),
      'max-datagram-frame-size' => _tlsInt(value, 1, 65535),
      'udp-over-stream-version' => switch (_text(value)) {
        '1' => 1,
        '2' => 2,
        _ => null,
      },
      'ip' => _tlsIp(value),
      'client-fingerprint' => _token(value, 24),
      'client-metadata' => _value(value, 512),
      'idle-session-check-interval' ||
      'idle-session-timeout' => _tlsInt(value, 1, 86400),
      'min-idle-session' => _tlsInt(value, 0, 65535),
      _ => null,
    };
    if (out == null) return false;
    node[key] = out;
  }
  return true;
}

const _tuicFields = [
  'congestion-controller',
  'udp-relay-mode',
  'sni',
  'alpn',
  'disable-sni',
  'reduce-rtt',
  'heartbeat-interval',
  'request-timeout',
  'max-udp-relay-packet-size',
  'fast-open',
  'max-open-streams',
  'cwnd',
  'bbr-profile',
  'recv-window-conn',
  'recv-window',
  'disable-mtu-discovery',
  'max-datagram-frame-size',
  'udp-over-stream',
  'udp-over-stream-version',
  'ip',
  'name-cert-verify',
  'fingerprint',
  'allowinsecure',
  'insecure',
];

const _anytlsFields = [
  'username',
  'sni',
  'alpn',
  'security',
  'client-fingerprint',
  'fingerprint',
  'udp',
  'client-metadata',
  'idle-session-check-interval',
  'idle-session-timeout',
  'min-idle-session',
  'disable-reuse',
  'name-cert-verify',
  'allowinsecure',
  'insecure',
];
