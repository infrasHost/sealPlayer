library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

class DesktopWindowController with WindowListener, TrayListener {
  DesktopWindowController._();

  static final instance = DesktopWindowController._();

  bool _closeToTray = false;
  bool _quitting = false;
  bool _trayReady = false;

  Future<void> initialize() async {
    if (!Platform.isWindows) return;
    await windowManager.ensureInitialized();
    windowManager.addListener(this);
    trayManager.addListener(this);
    const options = WindowOptions(
      size: Size(1380, 860),
      minimumSize: Size(960, 620),
      center: true,
      backgroundColor: Color(0xFF202020),
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  Future<void> setCloseToTray(bool enabled) async {
    _closeToTray = enabled;
    if (!Platform.isWindows) return;
    await windowManager.setPreventClose(enabled);
    if (enabled) await _ensureTray();
  }

  Future<void> _ensureTray() async {
    if (_trayReady) return;
    final data = await rootBundle.load('windows/runner/resources/app_icon.ico');
    final bytes =
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    final support = await getApplicationSupportDirectory();
    final icon = File(p.join(support.path, 'sealplayer_tray.ico'));
    // Always rewrite: the old guard compared only the byte length, so swapping
    // the artwork for an ICO of the same size left the old tray icon cached.
    // This is a few KB written once per tray activation.
    await icon.writeAsBytes(bytes, flush: true);
    await trayManager.setIcon(icon.path);
    await trayManager.setToolTip('SealPlayer');
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show', label: 'Show SealPlayer'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Quit'),
        ],
      ),
    );
    _trayReady = true;
  }

  Future<void> hideForPlayback() async {
    if (Platform.isWindows) await windowManager.hide();
  }

  Future<void> restoreAfterPlayback() async {
    if (!Platform.isWindows) return;
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> quit() async {
    _quitting = true;
    if (_trayReady) await trayManager.destroy();
    if (Platform.isWindows) await windowManager.destroy();
  }

  @override
  Future<void> onWindowClose() async {
    if (_quitting || !_closeToTray) {
      await quit();
      return;
    }
    await _ensureTray();
    await windowManager.hide();
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        windowManager.show();
        windowManager.focus();
        return;
      case 'quit':
        quit();
        return;
    }
  }
}
