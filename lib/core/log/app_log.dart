import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// App log: one redacted file per launch under `<app support>/logs`, newest [_keep] kept.
abstract final class AppLog {
  static const _keep = 5;
  static IOSink? _sink;

  static void init(String supportDirectory) {
    if (_sink != null) return;
    try {
      final dir = Directory(p.join(supportDirectory, 'logs'))..createSync(recursive: true);
      final stamp = DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-');
      _sink = File(p.join(dir.path, 'app_$stamp.log')).openWrite();
      final files = dir.listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('app_')).toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      for (final file in files.skip(_keep)) {
        file.deleteSync();
      }
    } on FileSystemException {
      // Logging is best effort; the app must still start.
    }
  }

  // mpv diagnostics may include a whole request (including headers), an
  // upstream URL, or the loopback relay capability. Drop the entire payload
  // of those messages before writing to disk. Never mirror them to stdout.
  static final _privatePlayerLine = RegExp(
    r'://|%3a%2f|[?&]|\b(?:GET|POST|HEAD|CONNECT)\s+/|(?:^|\s)/[^\s]+/|'
    r'token|api[_-]?key|authorization|bearer|cookie|password|passwd|secret|'
    r'headers?|signature|session[_-]?id|device[_-]?id|x-emby|credentials?|\bkey\s*[:=]',
    caseSensitive: false,
  );

  static String redactPlayerLog(String message) =>
      _privatePlayerLine.hasMatch(message) ? '[redacted]' : redactSecrets(message);

  static void player(String message) {
    _sink?.writeln('${DateTime.now().toIso8601String()} mpv ${redactPlayerLog(message)}');
  }

  static void info(String message) => _write('I', message);

  // Network exceptions may contain whole URLs and secret path segments. Log
  // the caller's operation and the exception class, not arbitrary exception text.
  static void error(String message, [Object? error, StackTrace? stack]) =>
      _write('E', error == null ? message : '$message (${error.runtimeType})');

  static void _write(String level, String message) {
    final line = '${DateTime.now().toIso8601String()} $level ${redactSecrets(message)}';
    debugPrint(line);
    _sink?.writeln(line);
  }

  static final _secretValue = RegExp(
    r'\b(api[_-]?key|apikey|access[_-]?token|accesstoken|token|x[_-]?emby[_-]?token|authorization|password|secret)\s*([=:])\s*([^&\s,"]+)',
    caseSensitive: false,
  );
  static final _identifier = RegExp(r'\b(PlaySessionId|DeviceId)=([^&\s,"]{5,})', caseSensitive: false);
  static final _bearer = RegExp(r'\bBearer\s+([A-Za-z0-9._~+/=-]+)', caseSensitive: false);

  /// Removes tokens, passwords and stable identifiers. Everything written to a log
  /// or shown in an error message goes through this.
  static String redactSecrets(String line) => line
      // Bearer first, so "authorization: Bearer x" does not keep the token.
      .replaceAllMapped(_bearer, (m) => 'Bearer ***')
      .replaceAllMapped(_secretValue, (m) => '${m[1]}${m[2]}***')
      .replaceAllMapped(_identifier, (m) => '${m[1]}=${m[2]!.substring(0, 4)}...');
}
