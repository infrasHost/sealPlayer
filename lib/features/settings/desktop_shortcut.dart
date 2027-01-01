import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'package:win32/win32.dart';

import '../../core/storage/windows_paths.dart';

Future<void> createDesktopShortcut({String? directory}) => Isolate.run(() {
  // Let Windows own the launch entry for packaged apps.
  if (packageLocalCache != null) {
    throw UnsupportedError('Use the registered package launch entry');
  }
  final initialized = CoInitializeEx(COINIT_APARTMENTTHREADED);
  if (initialized.isError) throw WindowsException(initialized);
  try {
    using((arena) {
      String desktop() {
        final folder = SHGetKnownFolderPath(
          FOLDERID_Desktop.toNative(allocator: arena),
          KF_FLAG_DEFAULT,
          null,
        );
        try {
          return folder.toDartString();
        } finally {
          CoTaskMemFree(folder);
        }
      }

      final destination = path.join(directory ?? desktop(), 'Seal Player.lnk');
      final executable = Platform.resolvedExecutable;
      final target = arena.pcwstr(executable);
      final link = arena.com<IShellLink>(ShellLink)
        ..setPath(target)
        ..setWorkingDirectory(arena.pcwstr(path.dirname(executable)))
        ..setIconLocation(target, 0);
      arena
          .adopt(IPersistFile.from(link))
          .save(arena.pcwstr(destination), true);
    });
  } finally {
    CoUninitialize();
  }
});
