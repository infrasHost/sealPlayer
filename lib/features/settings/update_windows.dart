import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

import '../../core/storage/windows_paths.dart';

enum InstallMode { currentUser, allUsers, portable }

typedef UpdateAsset = ({
  String version,
  String url,
  int size,
  String hash,
  InstallMode mode,
});

const _uninstall =
    r'Software\Microsoft\Windows\CurrentVersion\Uninstall\'
    r'{8D3B2E5A-7C41-4F0B-9A6E-3C1D5B7E2F90}_is1';
const _marker = 'install-mode.txt';
const _manifest = 'release-files.txt';
const _player = 'SealPlayer.exe';
const _helper = 'SealPlayerUpdater.exe';
const _invalid = FormatException('Invalid update');
String get _directory => p.dirname(Platform.resolvedExecutable);

String? _registeredLocation(HKEY hive) => using((arena) {
  final buffer = arena.pwstrBuffer(32768);
  final size = arena<DWORD>()..value = 65536;
  final status = RegGetValue(
    hive,
    arena.pcwstr(_uninstall),
    arena.pcwstr('InstallLocation'),
    RRF_RT_REG_SZ | RRF_SUBKEY_WOW6464KEY,
    null,
    buffer,
    size,
  );
  if (status == ERROR_FILE_NOT_FOUND) return null;
  if (status != ERROR_SUCCESS || buffer.isEmpty) throw _invalid;
  return buffer.toDartString();
});

InstallMode? resolveInstallMode(
  String marker,
  String directory,
  String? user,
  String? machine, {
  required bool uninstaller,
}) {
  bool matches(String? path) =>
      path != null &&
      p.windows.isAbsolute(path) &&
      p.windows.equals(path, directory);
  final current = matches(user), all = matches(machine);
  if (marker == 'portable' && !current && !all && !uninstaller) {
    return InstallMode.portable;
  }
  if (marker != 'installed' || !uninstaller || current == all) return null;
  return current ? InstallMode.currentUser : InstallMode.allUsers;
}

InstallMode? detectInstallMode() {
  if (!Platform.isWindows ||
      packageLocalCache != null ||
      p.basename(Platform.resolvedExecutable).toLowerCase() !=
          _player.toLowerCase()) {
    return null;
  }
  try {
    final marker = File(p.join(_directory, _marker));
    if (!regularUpdatePath(_directory) ||
        !regularUpdatePath(marker.path) ||
        marker.lengthSync() > 32) {
      return null;
    }
    return resolveInstallMode(
      marker.readAsStringSync().trim(),
      _directory,
      _registeredLocation(HKEY_CURRENT_USER),
      _registeredLocation(HKEY_LOCAL_MACHINE),
      uninstaller: File(p.join(_directory, 'unins000.exe')).existsSync(),
    );
  } on Object {
    return null;
  }
}

bool regularUpdatePath(String path) {
  if (!Platform.isWindows) return !FileSystemEntity.isLinkSync(path);
  final attrs = using((arena) => GetFileAttributes(arena.pcwstr(path)).value);
  return attrs & FILE_ATTRIBUTE_REPARSE_POINT == 0;
}

// Hold the verified file read-only until CreateProcess has opened it, or the
// complete portable tree has been unpacked. Never run a path from metadata.
Future<void> withVerifiedUpdate(
  File file,
  UpdateAsset asset, {
  Future<void> Function(int)? then,
}) async {
  if (!regularUpdatePath(file.parent.path) ||
      !regularUpdatePath(file.path) ||
      file.lengthSync() != asset.size) {
    throw _invalid;
  }
  final guard = using(
    (arena) => CreateFile(
      arena.pcwstr(file.path),
      GENERIC_READ,
      FILE_SHARE_READ,
      null,
      OPEN_EXISTING,
      FILE_FLAG_OPEN_REPARSE_POINT,
      null,
    ).value,
  );
  if (guard == INVALID_HANDLE_VALUE) throw const FileSystemException();
  try {
    final size = await _verify(file, asset, _directory);
    await then?.call(size);
  } finally {
    CloseHandle(guard);
  }
}

Future<int> _verify(
  File file,
  UpdateAsset asset,
  String program,
) => Isolate.run(() async {
  if (file.lengthSync() != asset.size ||
      (await sha256.bind(file.openRead()).first).toString() != asset.hash) {
    throw _invalid;
  }
  if (asset.mode != InstallMode.portable) {
    _verifyVersion(file.path, asset.version, 'Seal Player Setup', setup: true);
    return 0;
  }
  // Inspect both PE version resources before declaring the ZIP ready. Extract
  // the much larger data files only after confirmation, on the program volume.
  final inspect = file.parent.createTempSync('verify-');
  try {
    return readPortableZip(
      file,
      program,
      inspect,
      asset.version,
      inspectOnly: true,
    );
  } finally {
    inspect.deleteSync(recursive: true);
  }
});

void _verifyVersion(
  String file,
  String version,
  String description, {
  bool setup = false,
}) => using((arena) {
  final name = arena.pcwstr(file);
  final length = GetFileVersionInfoSize(name, null).value;
  if (length <= 0 || length > 1 << 20) throw _invalid;
  final data = arena<Uint8>(length);
  final info = arena<Pointer<VS_FIXEDFILEINFO>>();
  final bytes = arena<Uint32>();
  if (!GetFileVersionInfo(name, length, data).value ||
      !VerQueryValue(data, arena.pcwstr(r'\'), info.cast(), bytes) ||
      bytes.value < sizeOf<VS_FIXEDFILEINFO>()) {
    throw _invalid;
  }
  final resource = info.value.ref;
  final majorMinor = resource.dwProductVersionMS;
  final patch = resource.dwProductVersionLS >> 16;
  if (resource.dwSignature != 0xFEEF04BD ||
      resource.dwFileType != VFT_APP ||
      '${majorMinor >> 16}.${majorMinor & 65535}.$patch' != version) {
    throw _invalid;
  }
  final language = setup ? '000004b0' : '040904e4';
  final text = arena<Pointer<Utf16>>();
  if (!VerQueryValue(
        data,
        arena.pcwstr('\\StringFileInfo\\$language\\FileDescription'),
        text.cast(),
        bytes,
      ) ||
      text.value.toDartString().trim() != description) {
    throw _invalid;
  }
});

// Version 1 accepts the reviewed payload only. Check every central directory
// entry before writing anything: Archive would silently coalesce duplicates.
int readPortableZip(
  File file,
  String program,
  Directory destination,
  String version, {
  required bool inspectOnly,
}) {
  final manifest = File(p.join(program, _manifest));
  if (!regularUpdatePath(manifest.path) || manifest.lengthSync() > 64 << 10) {
    throw _invalid;
  }
  final expected = manifest.readAsLinesSync();
  final remaining = expected.toSet();
  if (expected.map((name) => name.toLowerCase()).toSet().length !=
          expected.length ||
      !remaining.containsAll({
        _player,
        _helper,
        _marker,
        _manifest,
        'data/app.so',
        'data/icudtl.dat',
        'flutter_windows.dll',
        'mihomo/mihomo.exe',
        'libmpv-2.dll',
        'LICENSE',
      })) {
    throw _invalid;
  }
  final input = InputFileStream(file.path);
  try {
    final entries = <String, ZipFile>{};
    var total = 0;
    for (final header in ZipDirectory().headers(input, verify: true)) {
      // Windows PowerShell's ZipFile writes backslashes. Canonicalize before
      // checking the allowlist so both spellings consume the same entry.
      final name = header.filename.replaceAll(r'\', '/');
      final type = (header.externalFileAttributes >> 16) & 0xf000;
      total += header.uncompressedSize;
      if (!remaining.remove(name) ||
          !RegExp(r'^[A-Za-z0-9_./-]+$').hasMatch(name) ||
          name.split('/').any((part) => part.isEmpty || part.endsWith('.')) ||
          (type != 0 && type != 0x8000) ||
          header.externalFileAttributes & 0x410 != 0 ||
          header.generalPurposeBitFlag & 1 != 0 ||
          !const {0, 8}.contains(header.compressionMethod) ||
          header.uncompressedSize <= 0 ||
          total > 2 << 30 ||
          (name == _manifest || name == _marker) &&
              header.uncompressedSize > 64 << 10) {
        throw _invalid;
      }
      // archive uses the central name even when the local name differs.
      final local = input.subset(position: header.localHeaderOffset + 8);
      if (local.readUint16() != header.compressionMethod) throw _invalid;
      local.skip(16);
      final length = local.readUint16();
      local.skip(2);
      if (length != name.length ||
          ascii.decode(local.readBytes(length).toUint8List()) !=
              header.filename) {
        throw _invalid;
      }
      final entry = header.file!;
      if (entry.flags & 1 != 0) throw _invalid;
      entries[name] = entry
        ..verify = true
        ..throwOnError = true;
    }
    if (remaining.isNotEmpty) throw _invalid;
    for (final MapEntry(key: name, value: entry) in entries.entries) {
      if (inspectOnly &&
          !const {_player, _helper, _marker, _manifest}.contains(name)) {
        continue;
      }
      final out = File(p.join(destination.path, name));
      out.parent.createSync(recursive: true);
      if (!regularUpdatePath(out.parent.path) ||
          !p.equals(
            out.parent.resolveSymbolicLinksSync(),
            out.parent.absolute.path,
          )) {
        throw _invalid;
      }
      out.createSync(exclusive: true);
      final output = OutputFileStream(out.path);
      try {
        entry.decompress(output);
      } finally {
        output.closeSync();
      }
      if (out.lengthSync() != entry.uncompressedSize) throw _invalid;
    }
    if (File(p.join(destination.path, _marker)).readAsStringSync().trim() !=
            'portable' ||
        File(
              p.join(destination.path, _manifest),
            ).readAsLinesSync().join('\n') !=
            expected.join('\n')) {
      throw _invalid;
    }
    _verifyVersion(p.join(destination.path, _player), version, 'Seal Player');
    _verifyVersion(
      p.join(destination.path, _helper),
      '1.0.0',
      'Seal Player Updater',
    );
    return total;
  } finally {
    input.closeSync();
  }
}

typedef UpdateHandoff = Future<void> Function(Future<void> Function() launch);

List<String> installerArguments(InstallMode mode, String directory) => [
  mode == InstallMode.currentUser ? '/CURRENTUSER' : '/ALLUSERS',
  '/DIR=$directory',
];

Future<void> installUpdate(
  File file,
  UpdateAsset asset,
  UpdateHandoff handoff,
) async {
  if (detectInstallMode() != asset.mode) throw _invalid;
  await withVerifiedUpdate(
    file,
    asset,
    then: (size) async {
      if (asset.mode != InstallMode.portable) {
        await handoff(() async {
          if (detectInstallMode() != asset.mode) throw _invalid;
          await Process.start(
            file.path,
            installerArguments(asset.mode, _directory),
            mode: ProcessStartMode.detached,
            workingDirectory: file.parent.path,
          );
        });
        return;
      }
      final root = _directory;
      final helper = p.join(root, _helper);
      if (!regularUpdatePath(helper)) throw _invalid;
      _verifyVersion(helper, '1.0.0', 'Seal Player Updater');
      final result = await Process.run(helper, [
        '--check',
        root,
        '$size',
      ]).timeout(const Duration(seconds: 20));
      if (result.exitCode != 0) {
        throw ProcessException(_helper, [], 'check', result.exitCode);
      }
      final random = Random.secure();
      final suffix = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final stage = Directory(p.join(p.dirname(root), '.seal-update-$suffix'));
      if (!using(
        (arena) => CreateDirectory(arena.pcwstr(stage.path), null).value,
      )) {
        throw const FileSystemException();
      }
      final next = Directory(p.join(stage.path, 'new'));
      var started = false;
      try {
        final copy = await File(helper).copy(p.join(stage.path, _helper));
        await _extract(file, root, next, asset.version);
        await handoff(() async {
          if (detectInstallMode() != asset.mode) throw _invalid;
          final process = await Process.start(copy.path, [
            '--apply',
            '$pid',
            root,
            next.path,
            p.join(stage.path, 'backup'),
            asset.version,
            _player,
          ], workingDirectory: stage.path);
          started = true;
          final ready = File(p.join(stage.path, 'ready'));
          int? exit;
          unawaited(process.exitCode.then((value) => exit = value));
          final watch = Stopwatch()..start();
          while (exit == null && !await ready.exists()) {
            if (watch.elapsed.inSeconds >= 20) {
              process.kill();
              throw TimeoutException('updater');
            }
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          if (exit != null) {
            throw ProcessException(_helper, [], 'preflight', exit!);
          }
        });
      } finally {
        // From launch onwards the helper owns this directory and any backup.
        if (!started) await stage.delete(recursive: true);
      }
    },
  );
}

Future<int> _extract(
  File file,
  String program,
  Directory destination,
  String version,
) => Isolate.run(
  () =>
      readPortableZip(file, program, destination, version, inspectOnly: false),
);

Future<void> confirmPortableStartup() async {
  if (detectInstallMode() != InstallMode.portable) return;
  final helper = p.join(_directory, _helper);
  if (!regularUpdatePath(helper)) return;
  _verifyVersion(helper, '1.0.0', 'Seal Player Updater');
  await Process.run(helper, ['--started', _directory, '$pid']);
}
