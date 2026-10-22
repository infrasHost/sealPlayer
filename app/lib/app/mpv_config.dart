/// The user's own mpv.conf (reference: 自定义 mpv.conf).
///
/// The whole file is injected into mpv (`--include`), so every mpv option can
/// be set by hand. The structured options the shell sends (hardware decoding,
/// rendering, subtitles, cache, network…) keep their priority and win over
/// the file, and the immutable render protocol (`vo=libmpv`) cannot be
/// replaced from there either.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class MpvConfigFile {
  MpvConfigFile._();

  /// Overrides the folder the config lives in (tests).
  @visibleForTesting
  static Directory? directoryOverride;

  /// `<app support>/config/mpv.conf`.
  static Future<File> configFile() async {
    final Directory directory;
    if (directoryOverride != null) {
      directory = directoryOverride!;
    } else {
      final support = await getApplicationSupportDirectory();
      directory = Directory(p.join(support.path, 'config'));
    }
    await directory.create(recursive: true);
    return File(p.join(directory.path, 'mpv.conf'));
  }

  /// The current content, empty when the file does not exist yet.
  static Future<String> read() async {
    try {
      final file = await configFile();
      if (!await file.exists()) return '';
      return await file.readAsString();
    } catch (_) {
      return '';
    }
  }

  /// Writes the content (creating the file when needed).
  static Future<void> write(String content) async {
    final file = await configFile();
    await file.writeAsString(content, flush: true);
  }

  /// The path to hand to the player, empty when there is no config file.
  static Future<String> pathIfExists() async {
    try {
      final target = await configFile();
      if (!await target.exists()) return '';
      if ((await target.length()) == 0) return '';
      return target.path;
    } catch (_) {
      return '';
    }
  }
}
