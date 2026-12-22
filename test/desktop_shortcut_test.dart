@TestOn('windows')
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sealplayer2/features/settings/desktop_shortcut.dart';
import 'package:win32/win32.dart';

void main() {
  test(
    'the native desktop link opens this executable, including when recreated',
    () async {
      final dir = await Directory.systemTemp.createTemp('Seal 快捷方式 ');
      addTearDown(() => dir.delete(recursive: true));
      await createDesktopShortcut(directory: dir.path);
      await createDesktopShortcut(directory: dir.path);
      final filename = dir.listSync().single.path;
      expect(path.basename(filename), 'Seal Player.lnk');
      final target = await Isolate.run(() {
        final result = CoInitializeEx(COINIT_APARTMENTTHREADED);
        if (result.isError) throw WindowsException(result);
        try {
          return using((arena) {
            final link = arena.com<IShellLink>(ShellLink);
            arena
                .adopt(IPersistFile.from(link))
                .load(arena.pcwstr(filename), STGM_READ);
            final buffer = PWSTR(arena<Uint16>(32768).cast());
            link.getPath(buffer, 32768, nullptr, 0);
            return buffer.toDartString();
          });
        } finally {
          CoUninitialize();
        }
      });
      expect(path.equals(target, Platform.resolvedExecutable), isTrue);
      await expectLater(
        createDesktopShortcut(directory: filename),
        throwsA(anything),
      );
    },
  );
}
