import 'package:flutter/widgets.dart';

String normalizeServerUrl(String input) {
  final url = input.trim();
  return url.isEmpty || url.contains('://') ? url : 'http://$url';
}

String _authority(String url) {
  final scheme = url.indexOf('://');
  return url.substring(scheme < 0 ? 0 : scheme + 3).split('/').first;
}

String _trimPath(String path) => path.trim().replaceFirst(RegExp(r'/+$'), '');

Uri? parseServerAddress(String text) {
  try {
    final value = normalizeServerUrl(text);
    final uri = Uri.parse(value);
    final authority = _authority(value);
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        authority.contains('@') ||
        uri.hasQuery ||
        uri.hasFragment ||
        RegExp(r'[\s\\]').hasMatch(value) ||
        authority.endsWith(':') ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return uri.path.endsWith('/')
        ? uri.replace(path: _trimPath(uri.path))
        : uri;
  } on FormatException {
    return null;
  }
}

/// The service URL is also the boundary for password and cookie reuse. Keep
/// reverse-proxy paths, and reject ambiguous separators and dot segments
/// before Uri.parse can silently move the endpoint up a level.
Uri? parseSeerrAddress(String text) {
  final address = normalizeServerUrl(text);
  final uri = parseServerAddress(address);
  if (uri == null || _authority(address).contains('%')) return null;
  try {
    for (final segment in address.split('/').skip(3)) {
      final value = Uri.decodeComponent(segment);
      if (value == '.' ||
          value == '..' ||
          RegExp(r'[/\\\x00-\x1f\x7f]').hasMatch(value)) {
        return null;
      }
    }
  } on FormatException {
    return null;
  } on ArgumentError {
    // Uri.decodeComponent throws for incomplete percent escapes while typing.
    return null;
  }
  return uri;
}

class ServerAddress {
  ServerAddress([String? initial]) {
    if (initial == null) return;
    host.text = initial;
    split();
  }

  final host = TextEditingController();
  final port = TextEditingController(text: '443');
  final path = TextEditingController();
  bool _https = true;
  bool _explicitPort = false;
  String _previous = '';

  String get _defaultPort => _https ? '443' : '80';
  bool get https => _https;
  set https(bool value) {
    _explicitPort =
        port.text.isNotEmpty && (_explicitPort || port.text != _defaultPort);
    _https = value;
    if (!_explicitPort) port.text = _defaultPort;
  }

  void dispose() {
    host.dispose();
    port.dispose();
    path.dispose();
  }

  Uri? get _base {
    final input = host.text.trim();
    if (input.isEmpty) return null;
    if (input.contains('://')) return parseServerAddress(input);
    final scheme = https ? 'https' : 'http';
    if (!input.startsWith('[') && ':'.allMatches(input).length > 1) {
      return parseServerAddress('$scheme://[$input]');
    }
    return parseServerAddress('$scheme://$input');
  }

  void hostChanged(String input) {
    final typed =
        input.length == _previous.length + 1 && input.startsWith(_previous);
    final deleted = _previous.startsWith(input);
    _previous = input;
    if (!typed && !deleted) split();
  }

  void split() {
    final uri = _base;
    if (uri == null) return;
    final input = host.text.trim();
    final explicitPort =
        input.startsWith('[') ||
            ':'.allMatches(input).length <= 1 ||
            input.contains('://')
        ? RegExp(r':([0-9]+)$').firstMatch(_authority(input))?.group(1)
        : null;
    if (!input.contains('/') && explicitPort == null) return;
    _https = uri.scheme == 'https';
    _explicitPort = explicitPort != null;
    host.text = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    _previous = host.text;
    port.text = explicitPort ?? _defaultPort;
    path.text = uri.path;
  }

  void trimPath() {
    final trimmed = _trimPath(path.text);
    if (path.text != trimmed) path.text = trimmed;
  }

  Uri? get value {
    final base = _base;
    if (base == null) return null;
    if (host.text.contains('/') || base.hasPort) {
      return base;
    }
    final digits = port.text.trim();
    if (digits.isNotEmpty && !RegExp(r'^[0-9]+$').hasMatch(digits)) return null;
    final suffix = path.text.trim();
    final address = base.origin + (digits.isEmpty ? '' : ':$digits');
    return parseServerAddress(
      '$address${suffix.isEmpty || suffix.startsWith('/') ? suffix : '/$suffix'}',
    );
  }
}
