import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;

import '../core/storage/app_storage.dart';
import '../core/storage/pref.dart';

final prefDiskGB = Pref<double>('player.diskGB', 0);
final prefDiskDir = Pref('player.diskDir', '');

String defaultDiskRoot(String support) => path.join(support, 'cache');

// A chosen folder can contain unrelated files. Only manage mpv's files in our own subfolder.
final diskDirectoryProvider = Provider((ref) {
  final root = ref.watch(prefDiskDir.provider);
  return path.join(
    path.isAbsolute(root)
        ? root
        : defaultDiskRoot(ref.watch(supportDirProvider)),
    'SealPlayer-Playback',
  );
});

final _packetFile = RegExp(r'^mpv-cache-[A-Za-z0-9_-]{6}\.dat$');

Future<({int bytes, bool skipped})> diskUsage(
  String pathName, {
  bool clear = false,
  bool busy = false,
}) async {
  final directory = Directory(pathName);
  var bytes = 0;
  var skipped = false;
  if (await directory.exists()) {
    if (await FileSystemEntity.isLink(pathName))
      throw const FileSystemException();
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !_packetFile.hasMatch(path.basename(entity.path)))
        continue;
      try {
        if (clear && !busy) {
          try {
            await entity.delete();
            continue;
          } on FileSystemException {
            // Windows denies deletion while another player has this file open.
          }
        }
        bytes += await entity.length();
        if (clear) skipped = true;
      } on FileSystemException {
        if (await entity.exists()) skipped = true;
      }
    }
  }
  return (bytes: bytes, skipped: skipped);
}

// mpv's disk file is append-only. demuxer-max-bytes only limits packet metadata.
// Stop new disk writes before passing the last 2% of the budget to the demuxer.
class DiskBudget {
  DiskBudget(this.remaining, this.stop);
  int remaining;
  final void Function() stop;
  void consume(int length) {
    if (remaining <= 0) return;
    remaining -= length;
    if (remaining <= 0) stop();
  }
}
