import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

import '../../core/storage/app_storage.dart';
import '../../core/storage/pref.dart';

final prefDownloadDir = Pref<String>('downloads.dir', '');
final prefDownloadSlots = Pref<int>('downloadSlots', 1);
final prefDownloadSubtitles = Pref<bool>('downloadSubtitles', true);
final prefDownloadClose = Pref<String>('downloadClose', 'ask');
final prefDownloadLimit = Pref<bool>('downloadLimit', false);
final prefDownloadRate = Pref<int>('downloadRate', 5);

String? _videos() {
  if (!Platform.isWindows) return null;
  try {
    return using((arena) {
      final folder = SHGetKnownFolderPath(
        FOLDERID_Videos.toNative(allocator: arena),
        KF_FLAG_DEFAULT,
        null,
      );
      try {
        return folder.toDartString();
      } finally {
        CoTaskMemFree(folder);
      }
    });
  } on WindowsException {
    return null;
  }
}

final downloadRootProvider = Provider<String>((ref) {
  final custom = ref.watch(prefDownloadDir.provider);
  if (custom.isNotEmpty && p.isAbsolute(custom)) return custom;
  final profile = Platform.environment['USERPROFILE'];
  final base =
      _videos() ??
      (profile != null && profile.isNotEmpty
          ? p.join(profile, 'Videos')
          : ref.watch<String>(supportDirProvider));
  return p.join(base, 'SealPlayer-Downloads');
});

final _reserved = RegExp(
  r'^(con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³]) *(\.|$)',
  caseSensitive: false,
);
String safeName(String text, {int limit = 96}) {
  if (limit < 1) throw const FormatException('Download root too long');
  var name = text
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f\x7f]'), '_')
      .trim()
      .replaceAll(RegExp(r'\.{2,}'), '_');
  String shorten(String value) {
    var end = min(limit, value.length);
    if (end > 0 && value.codeUnitAt(end - 1) >> 10 == 0x36) end--;
    return value.substring(0, end).replaceFirst(RegExp(r'[ .]+$'), '');
  }

  name = shorten(name);
  if (_reserved.hasMatch(name)) name = shorten('_$name');
  return name.isEmpty ? '_' : name;
}

/// Keep room for the longest generated subtitle filename under MAX_PATH.
String taskDirectory(String root, String title, String id) {
  if (!validDownloadPath(root) || !RegExp(r'^[a-f0-9]{16}$').hasMatch(id)) {
    throw const FormatException('Invalid download location');
  }
  final limit = min(96, 259 - root.length - 1 - 17 - 64);
  return p.join(root, '${safeName(title, limit: limit)}_$id');
}

bool validDownloadPath(String path) =>
    p.isAbsolute(path) &&
    !p.isRootRelative(path) &&
    !p.windows.split(path).contains('..');

String safeExtension(String? value, String fallback) =>
    RegExp(r'^[A-Za-z0-9]{1,8}$').hasMatch(value ?? '')
    ? value!.toLowerCase()
    : fallback;

enum DownloadError {
  disk,
  space,
  fat32,
  unsupported,
  invalid,
  size,
  network,
  source,
  busy,
}

class DiskSpace {
  const DiskSpace(this.free, {this.total, this.fat32 = false, this.volume});
  final int free;
  final int? total;
  final bool fat32;
  final String? volume;
  DownloadError? check(int bytes, {int existing = 0, int? largest}) {
    if (fat32 && (largest ?? bytes) >= 1 << 32) return DownloadError.fat32;
    if (free < max(0, bytes - existing) + (512 << 20)) {
      return DownloadError.space;
    }
    return null;
  }
}

typedef DiskProbe = Future<DiskSpace> Function(String path);
final diskProbeProvider = Provider<DiskProbe>((_) => diskSpace);
final freeSpaceProvider = FutureProvider.autoDispose<DiskSpace>(
  (ref) => ref.watch(diskProbeProvider)(ref.watch(downloadRootProvider)),
);

Future<DiskSpace> diskSpace(String path) => Isolate.run(() {
  var folder = Directory(path);
  while (!folder.existsSync()) {
    if (folder.parent.path == folder.path) throw DownloadError.disk;
    folder = folder.parent;
  }
  return using((arena) {
    final free = arena<Uint64>();
    final total = arena<Uint64>();
    final dir = arena.pcwstr(folder.path);
    if (!GetDiskFreeSpaceEx(dir, free, total, null).value) {
      throw DownloadError.disk;
    }
    final fs = arena.pwstrBuffer(32);
    final volume = arena.pwstrBuffer(260);
    final mounted = GetVolumePathName(dir, volume, 260).value;
    final fat =
        mounted &&
        GetVolumeInformation(
          arena.pcwstr(volume.toDartString()),
          null,
          0,
          null,
          null,
          null,
          fs,
          32,
        ).value &&
        fs.toDartString().toUpperCase() == 'FAT32';
    return DiskSpace(
      free.value,
      total: total.value,
      fat32: fat,
      volume: mounted ? volume.toDartString() : null,
    );
  });
});
