import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the desktop app keeps log files (shown on the settings "Logs" page).
///
/// Besides the optional full mpv debug log, the shell always writes a small,
/// redacted `diagnostic_*.log` for every launch. It is written line by line
/// while the player process is alive, so a player stuck on "buffering" (no
/// exitCode, no stderr buffer flush) still leaves usable evidence.
class AppLogs {
  AppLogs._();

  /// Root of all log output.
  static Future<Directory> rootDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'logs'));
    await directory.create(recursive: true);
    return directory;
  }

  /// `<app support>/logs/player` — mpv `log-file` output when the "player log"
  /// switch is on, and the always-on diagnostic log.
  static Future<Directory> playerDirectory() async {
    final root = await rootDirectory();
    final directory = Directory(p.join(root.path, 'player'));
    await directory.create(recursive: true);
    return directory;
  }

  /// Caps for the always-on diagnostic log. These are deliberately small: the
  /// file holds redacted warnings and structured events, not an mpv debug log.
  static const int maxDiagnosticBytes = 512 * 1024;
  static const int maxDiagnosticLines = 2000;
  static const int diagnosticLogKeep = 5;

  /// `diagnostic_yy-MM-dd_HH-mm-ss.log`, one per launch. The timestamp shape
  /// matches the native `mpvLogFilePath()` so both kinds of log sort together.
  static String diagnosticLogName(DateTime now) =>
      'diagnostic_${_stamp(now)}.log';

  static File diagnosticLogFile(Directory dir, DateTime now) =>
      File(p.join(dir.path, diagnosticLogName(now)));

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _stamp(DateTime now) =>
      '${_two(now.year % 100)}-${_two(now.month)}-${_two(now.day)}_'
      '${_two(now.hour)}-${_two(now.minute)}-${_two(now.second)}';

  /// Secret query values / headers that must never reach a log file or a
  /// user-facing error message. Matches `api_key=...`, `X-Emby-Token: ...`,
  /// `access_token=...` and their case/hyphen variants.
  static final RegExp _secretValue = RegExp(
    r'\b(api[_-]?key|apikey|access[_-]?token|accesstoken|token|x[_-]?emby[_-]?token|authorization|password|secret)\s*([=:])\s*([^&\s,"]+)',
    caseSensitive: false,
  );

  /// Session / device identifiers are not secrets but are stable identifiers;
  /// keep only a short prefix so logs can be shared without fingerprinting.
  static final RegExp _identifier = RegExp(
    r'\b(PlaySessionId|DeviceId)=([^&\s,"]{5,})',
    caseSensitive: false,
  );

  static final RegExp _bearer = RegExp(
    r'\bBearer\s+([A-Za-z0-9._~+/=-]+)',
    caseSensitive: false,
  );

  /// Remove secrets from one line of stderr or a structured event. Pure and
  /// synchronous: the caller writes only the returned string.
  static String redactSecrets(String line) {
    // Bearer first: a following "key=Bearer <token>" match must not consume
    // the word "Bearer" and leave the actual token behind.
    final withoutBearer = line.replaceAllMapped(
      _bearer,
      (match) => 'Bearer ***',
    );
    final withoutSecrets = withoutBearer.replaceAllMapped(_secretValue, (match) {
      return '${match.group(1)}${match.group(2)}***';
    });
    return withoutSecrets.replaceAllMapped(_identifier, (match) {
      final value = match.group(2)!;
      return '${match.group(1)}=${value.substring(0, 4)}...';
    });
  }

  /// Keep the newest [keep] diagnostic logs; older ones are removed. Best
  /// effort: a missing directory or an unwritable file must never break
  /// playback.
  static Future<void> rotateDiagnosticLogs(Directory dir,
      {int keep = diagnosticLogKeep}) async {
    if (!await dir.exists()) return;
    final List<File> files;
    try {
      files = dir
          .listSync()
          .whereType<File>()
          .where((file) =>
              p.basename(file.path).startsWith('diagnostic_') &&
              file.path.endsWith('.log'))
          .toList()
        ..sort((a, b) =>
            p.basename(b.path).compareTo(p.basename(a.path)));
    } catch (_) {
      return;
    }
    for (final file in files.skip(keep)) {
      try {
        await file.delete();
      } catch (_) {
        // Diagnostics are best effort.
      }
    }
  }
}
