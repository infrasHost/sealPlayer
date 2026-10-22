/// The on-disk video cache of the player (reference: 已缓存的视频将存入磁盘).
///
/// mpv writes the demuxer cache into a folder we hand it
/// (`demuxer-cache-dir`); the folder lives under the app's support directory
/// so the shell can report its size and empty it ("清空磁盘缓存").
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class PlaybackCache {
  PlaybackCache._();

  /// Overrides the folder the cache lives in (tests).
  @visibleForTesting
  static Directory? directoryOverride;

  /// `<app support>/cache` — the folder mpv writes its cache files into.
  static Future<Directory> directory() async {
    final Directory directory;
    if (directoryOverride != null) {
      directory = directoryOverride!;
    } else {
      final support = await getApplicationSupportDirectory();
      directory = Directory(p.join(support.path, 'cache'));
    }
    await directory.create(recursive: true);
    return directory;
  }

  /// The path to hand to the player as `demuxer-cache-dir`.
  static Future<String> path() async => (await directory()).path;

  /// Total size of the cached files in bytes (0 when the folder is gone).
  static Future<int> sizeInBytes() async {
    try {
      final dir = await directory();
      var total = 0;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {
            // The file was removed while we walked the folder.
          }
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  /// Deletes every cached file (the folder itself is kept).
  static Future<void> clear() async {
    try {
      final dir = await directory();
      await for (final entity in dir.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // A file the player still holds open cannot be deleted on Windows;
          // it is removed when the player exits.
        }
      }
    } catch (_) {
      // Nothing cached yet.
    }
  }
}
