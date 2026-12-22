import 'dart:convert';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:win32/win32.dart';

import '../core/storage/app_storage.dart';
import '../core/storage/pref.dart';

final prefDiskGB = Pref<double>('player.diskGB', 0);
final prefDiskDir = Pref('player.diskDir', '');
const playbackCacheFolder = 'SealPlayer-Playback';

String defaultDiskRoot(String support) => path.join(support, 'cache');

// A chosen folder can contain unrelated files. Only manage mpv's files in our own subfolder.
final diskDirectoryProvider = Provider((ref) {
  final root = ref.watch(prefDiskDir.provider);
  return path.join(
    path.isAbsolute(root)
        ? root
        : defaultDiskRoot(ref.watch(supportDirProvider)),
    playbackCacheFolder,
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
  DiskBudget(this.limit, this.stop);
  final int limit;
  final void Function() stop;
  int _received = 0;

  void consume(int length) {
    if (_received >= limit) return;
    _received += length;
    if (_received >= limit) stop();
  }

  // mpv 0.42 exposes file-cache-bytes in the full demuxer-cache-state map.
  // Account for packet overhead even if the input stream is much smaller.
  void observe(Map<String, dynamic> state) {
    if (_received >= limit) return;
    if (state case {'file-cache-bytes': final int bytes} when bytes >= limit) {
      _received = limit;
      stop();
    }
  }
}

Map<String, dynamic> decodeCacheState(String? value) {
  if (value != null) {
    try {
      if (jsonDecode(value) case final Map<String, dynamic> state) return state;
    } on FormatException {
      // Older demuxers can still report time or duration separately.
    }
  }
  return const {};
}

// An absolute timestamp, never the sum of disconnected ranges after a seek.
double bufferedEnd(
  Map<String, dynamic> state,
  double position,
  double duration,
  double? time,
  double? ahead,
) {
  double? valid(Object? value) =>
      value is num && value.isFinite && value >= 0 ? value.toDouble() : null;
  double bound(double value) =>
      duration > 0 ? value.clamp(0.0, duration) : value;
  final end = valid(state['cache-end']);
  if (end != null && end > position) return bound(end);
  if (time != null && time.isFinite && time > position) return bound(time);
  if (state['seekable-ranges'] case final List ranges) {
    for (final range in ranges) {
      if (range case {
        'start': final num start,
        'end': final num last,
      } when start <= position && last > position && last.isFinite) {
        return bound(last.toDouble());
      }
    }
  }
  final seconds = valid(state['cache-duration']) ?? valid(ahead);
  return seconds == null ? 0 : bound(position + seconds);
}
