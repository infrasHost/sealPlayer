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

      final link = arena.com<IShellLink>(ShellLink);
      final String name;
      if (packageLocalCache != null) {
        name = 'Seal Player (MSIX).lnk';
        _setPackagedTarget(link, arena);
      } else {
        name = 'Seal Player.lnk';
        final executable = Platform.resolvedExecutable;
        final target = arena.pcwstr(executable);
        link
          ..setPath(target)
          ..setWorkingDirectory(arena.pcwstr(path.dirname(executable)))
          ..setIconLocation(target, 0);
      }
      final destination = path.join(directory ?? desktop(), name);
      arena
          .adopt(IPersistFile.from(link))
          .save(arena.pcwstr(destination), true);
    });
  } finally {
    CoUninitialize();
  }
});

// A package upgrade replaces the executable directory. Let the shell resolve
// the installed application and its icon through the version-independent ID.
void _setPackagedTarget(IShellLink link, Arena arena) {
  final getAppId = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(Pointer<Uint32>, Pointer<Utf16>),
        int Function(Pointer<Uint32>, Pointer<Utf16>)
      >('GetCurrentApplicationUserModelId');
  final length = arena<Uint32>()..value = 0;
  final query = WIN32_ERROR(getAppId(length, nullptr));
  if (query != ERROR_INSUFFICIENT_BUFFER) {
    throw WindowsException(query.toHRESULT());
  }
  final appId = arena.pwstrBuffer(length.value);
  final status = WIN32_ERROR(getAppId(length, appId));
  if (status.isError) throw WindowsException(status.toHRESULT());

  // Parse relative to the desktop so SetIDList receives an absolute PIDL.
  const appsFolder = '::{4234d49b-0245-4df3-b780-3893943456e1}';
  final desktop = arena.adopt(SHGetDesktopFolder()!);
  final item = arena<Pointer<ITEMIDLIST>>();
  desktop.parseDisplayName(
    HWND(nullptr),
    null,
    arena.pcwstr('$appsFolder\\${appId.toDartString()}'),
    item,
    nullptr,
  );
  if (item.value == nullptr) throw StateError('Missing AppsFolder item');
  link.setIDList(arena.using(item.value, CoTaskMemFree));
}
