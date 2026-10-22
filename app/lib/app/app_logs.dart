import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where the desktop app keeps log files (shown on the settings "Logs" page).
class AppLogs {
  AppLogs._();

  /// `<app support>/logs` — root of all log output.
  static Future<Directory> rootDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'logs'));
    await directory.create(recursive: true);
    return directory;
  }

  /// `<app support>/logs/player` — mpv `log-file` output written by the player
  /// process when the "player log" switch is on (one file per launch).
  static Future<Directory> playerDirectory() async {
    final root = await rootDirectory();
    final directory = Directory(p.join(root.path, 'player'));
    await directory.create(recursive: true);
    return directory;
  }
}
