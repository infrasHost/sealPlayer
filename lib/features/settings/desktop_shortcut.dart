import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;
import 'package:win32/win32.dart';

import '../../core/storage/windows_paths.dart';

Future<void> createDesktopShortcut({String? directory}) => Isolate.run(() {
  final initialized = CoInitializeEx(COINIT_APARTMENTTHREADED);
  if (initialized.isError) throw WindowsException(initialized);
  try {
    using((arena) {
      String folderPath(GUID id) {
        final folder = SHGetKnownFolderPath(
          id.toNative(allocator: arena),
          KF_FLAG_DEFAULT,
          null,
        );
        try {
          return folder.toDartString();
        } finally {
          CoTaskMemFree(folder);
        }
      }

      final link = arena.com<IShellLink>(ShellLink);
      final String name;
      if (packageLocalCache case final cache?) {
        name = 'Seal Player (MSIX).lnk';
        final appId = _applicationId(arena);
        final explorer = path.join(
          folderPath(FOLDERID_Windows),
          'explorer.exe',
        );
        // The installed package directory changes on upgrade. Explorer uses
        // the registered application ID and the icon lives with its profile.
        final icon = File(path.join(cache, 'SealPlayer.ico'));
        if (!icon.existsSync()) {
          final root = path.dirname(Platform.resolvedExecutable);
          final source = File(path.join(root, 'StoreAssets', 'SealPlayer.ico'));
          source.copySync('${icon.path}.tmp').renameSync(icon.path);
        }
        link
          ..setPath(arena.pcwstr(explorer))
          ..setArguments(arena.pcwstr('shell:AppsFolder\\$appId'))
          ..setIconLocation(arena.pcwstr(icon.path), 0);
      } else {
        name = 'Seal Player.lnk';
        final executable = Platform.resolvedExecutable;
        final target = arena.pcwstr(executable);
        link
          ..setPath(target)
          ..setWorkingDirectory(arena.pcwstr(path.dirname(executable)))
          ..setIconLocation(target, 0);
      }
      final destination = path.join(
        directory ?? folderPath(FOLDERID_Desktop),
        name,
      );
      arena
          .adopt(IPersistFile.from(link))
          .save(arena.pcwstr(destination), true);
    });
  } finally {
    CoUninitialize();
  }
});

String _applicationId(Arena arena) {
  final getAppId = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(Pointer<Uint32>, Pointer<Utf16>),
        int Function(Pointer<Uint32>, Pointer<Utf16>)
      >('GetCurrentApplicationUserModelId');
  // APPLICATION_USER_MODEL_ID_MAX_LENGTH includes the terminating null.
  final length = arena<Uint32>()..value = 130;
  final appId = arena.pwstrBuffer(length.value);
  final status = WIN32_ERROR(getAppId(length, appId));
  if (status.isError) throw WindowsException(status.toHRESULT());
  return appId.toDartString();
}
