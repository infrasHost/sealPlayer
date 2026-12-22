import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:win32/win32.dart';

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
}) async {
  final directory = Directory(pathName);
  var bytes = 0;
  var skipped = false;
  if (await directory.exists()) {
    if (await FileSystemEntity.isLink(pathName)) {
      throw const FileSystemException();
    }
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File ||
          !_packetFile.hasMatch(path.basename(entity.path))) {
        continue;
      }
      try {
        if (clear && _deleteIdleFile(entity.path)) continue;
        bytes += await entity.length();
        if (clear) skipped = true;
      } on FileSystemException {
        if (await entity.exists()) skipped = true;
      }
    }
  }
  return (bytes: bytes, skipped: skipped);
}

// Delete through an exclusive handle so an in-use file can never be marked
// for deletion, even when another player has allowed shared deletes.
bool _deleteIdleFile(String file) => using((arena) {
  final handle = CreateFile(
    arena.pcwstr(file),
    DELETE,
    FILE_SHARE_NONE,
    null,
    OPEN_EXISTING,
    FILE_FLAG_DELETE_ON_CLOSE | FILE_FLAG_OPEN_REPARSE_POINT,
    null,
  ).value;
  if (handle == INVALID_HANDLE_VALUE) return false;
  CloseHandle(handle);
  return true;
});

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
