import 'package:flutter/widgets.dart';

String normalizeServerUrl(String input) {
  final url = input.trim();
  return url.isEmpty || url.contains('://') ? url : 'http://$url';
}

String _authority(String url) {
  final scheme = url.indexOf('://');
  return url.substring(scheme < 0 ? 0 : scheme + 3).split('/').first;
}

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
    return uri;
  } on FormatException {
    return null;
  }
}

class ServerAddress {
  ServerAddress([String? initial]) {
    if (initial == null) return;
    host.text = initial;
    split();
  }

  final host = TextEditingController();
  final port = TextEditingController();
  final path = TextEditingController();
  bool https = false;
  String _previous = '';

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
    if (!input.contains('://') && explicitPort == null && uri.path.isEmpty) {
      return;
    }
    https = uri.scheme == 'https';
    host.text = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    _previous = host.text;
    port.text = explicitPort ?? '';
    path.text = uri.path == '/' ? '' : uri.path;
  }

  Uri? get value {
    final base = _base;
    if (base == null) return null;
    if (host.text.contains('://') || base.hasPort || base.path.isNotEmpty) {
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
