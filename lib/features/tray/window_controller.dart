// The close button, the tray icon and quitting. The native half is windows/runner/app_window.cpp.
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/net/network_boot.dart';
import '../../core/router/router.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref.dart';
import '../../player/playback_session.dart';
import '../beacon/beacon.dart';
import '../offline/offline_controls.dart';
import '../offline/offline_manager.dart';
import '../offline/offline_paths.dart';
import '../offline/offline_record.dart';
import '../servers/server_dialog.dart';
import '../settings/update_download.dart';

const _channel = MethodChannel('sealplayer/window');

/// What the close button does: 'ask' until the user has chosen, then 'tray' or 'exit'.
final prefCloseAction = Pref<String>('closeAction', 'ask');

Future<void> _native(String method, [Object? arguments]) async {
  try {
    await _channel.invokeMethod<void>(method, arguments);
  } on MissingPluginException {
    // Not the Windows runner: widget tests, other platforms.
  }
}

bool _active(OfflineRecord row) =>
    row.running || row.status == DownloadStatus.queued;

/// The runner keeps the tray icon available while hidden, even for a one-off
/// choice to keep downloading with the ordinary close action set to exit.
class WindowController extends ConsumerStatefulWidget {
  const WindowController({super.key, required this.child});
  final Widget child;

  static Future<void> quitForUpdate(
    BuildContext context,
    Future<void> Function() launch,
  ) {
    final window = context.findAncestorStateOfType<_WindowControllerState>();
    if (window == null || window._quitting || window._closing) {
      throw StateError('Window unavailable');
    }
    return window._quit(launch: launch);
  }

  @override
  ConsumerState<WindowController> createState() => _WindowControllerState();
}

class _WindowControllerState extends ConsumerState<WindowController> {
  bool _closing = false;
  bool _quitting = false;
  Set<String>? _background;
  List<Object>? _tray;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shown') _background = null;
      if (!mounted || _quitting) return;
      if (ref.read(updateDownloadProvider.exists) &&
          ref.read(updateDownloadProvider).phase == UpdatePhase.installing) {
        return;
      }
      try {
        if (call.method == 'quit') await _quit();
        if (call.method == 'close' && !_closing) {
          _closing = true;
          try {
            await _close();
          } finally {
            _closing = false;
          }
        }
      } on Object catch (error, stack) {
        // Keep the window accessible if downloads could not be saved.
        AppLog.error('closing failed', error, stack);
        _quitting = false;
        await _native('show');
      }
    });
    unawaited(_native('setCloseHandled', true));
  }

  // No dispose: the handler lives as long as the app. After a restore the app is rebuilt, and
  // the new state's initState runs before this one is disposed, so clearing the handler here
  // would remove the new one.

  Future<void> _close() async {
    final downloading = ref.read(offlineProvider).values.any(_active);
    var action = ref.read(
      (downloading ? prefDownloadClose : prefCloseAction).provider,
    );
    if (action != 'tray' && action != 'exit') {
      final context = ref
          .read(routerProvider)
          .routerDelegate
          .navigatorKey
          .currentContext;
      if (context == null) {
        if (downloading) return;
        return _quit();
      }
      final chosen = await showDialog<String>(
        context: context,
        builder: (context) => _CloseDialog(downloading: downloading),
      );
      if (chosen == null || !mounted || _quitting) return;
      if (!downloading) {
        ref.read(prefCloseAction.provider.notifier).set(chosen);
        if (ref.read(offlineProvider).values.any(_active)) return _close();
      }
      action = chosen;
    }
    if (action != 'tray') return _quit();
    // Leaving the player page stops playback and reports the position. A menu or dialog over
    // the player is popped first, then the page itself.
    final router = ref.read(routerProvider);
    // The top route, not the configuration's address: that one stays at the page the player
    // was pushed from.
    bool playing() =>
        router.routerDelegate.currentConfiguration.lastOrNull?.matchedLocation
            .startsWith('/play/') ??
        false;
    if (playing()) {
      while (playing() && router.canPop()) {
        router.pop();
      }
      if (playing()) router.go(AppDestination.home.path);
      // The video window must be gone before the main window hides. Otherwise Windows gives it
      // the keyboard focus, and when it closes the focus is left on the hidden main window.
      await PlaybackSession.active?.close();
    }
    if (!mounted || _quitting) return;
    final l10n = AppLocalizations.of(context);
    final batch = {
      for (final e in ref.read(offlineProvider).entries)
        if (_active(e.value)) e.key,
    };
    _background = batch;
    await _native(
      'hideToTray',
      batch.isEmpty ? l10n.trayHidden : l10n.offlineHidden,
    );
  }

  Future<void> _quit({Future<void> Function()? launch}) async {
    _quitting = true;
    try {
      if (launch == null && ref.read(updateDownloadProvider.exists)) {
        ref.read(updateDownloadProvider.notifier).cancel();
      }
      await _prepareExit(updating: launch != null);
      final boot = ref.read(networkBootProvider);
      if (launch != null) {
        if (boot == null) {
          await launch();
        } else {
          await boot.launchUpdate(launch);
        }
      }
      try {
        await boot?.shutdown();
      } on Object catch (error, stack) {
        AppLog.error('network shutdown failed', error, stack);
      }
      await _native('quit');
    } catch (_) {
      _quitting = false;
      rethrow;
    }
  }

  Future<void> _prepareExit({required bool updating}) async {
    await ref.read(offlineProvider.notifier).pauseAll();
    try {
      await PlaybackSession.active?.close();
    } on Object catch (error, stack) {
      AppLog.error('stopping playback failed', error, stack);
      if (updating) rethrow;
    }
    if (updating && ref.read(beaconProvider.exists)) {
      final beacon = ref.read(beaconProvider);
      if (beacon.busy) throw StateError('Room busy');
      if (beacon.room != null) await beacon.leave();
    }
    // Settings are written in the background; make sure the last ones reach the disk.
    await ref.read(stateBoxProvider).flush();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(offlineProvider, (previous, rows) {
      final batch = _background;
      if (batch == null || previous == null || _quitting) return;
      for (final entry in rows.entries) {
        final row = entry.value;
        final old = previous[entry.key];
        if (old?.status == row.status) continue;
        if (_active(row)) {
          batch.add(entry.key);
          continue;
        }
        if (old == null || !_active(old)) continue;
        // Ignore historical failures outside this background batch.
        final allDone =
            batch.length > 1 &&
            batch.every((id) => rows[id]?.status == DownloadStatus.completed);
        final label = switch (row.status) {
          DownloadStatus.failed => l10n.offlineFailed,
          DownloadStatus.completed when allDone => l10n.offlineAllCompleted,
          DownloadStatus.completed => l10n.offlineCompleted,
          _ => null,
        };
        if (label != null) {
          unawaited(_native('notifyTray', '$label · ${row.item.displayTitle}'));
        }
      }
    });
    final tray = <Object>[
      ref.watch(prefCloseAction.provider) == 'tray',
      l10n.appTitle,
      l10n.trayShow,
      l10n.trayQuit,
    ];
    if (_tray?.join('\n') != tray.join('\n')) {
      _tray = tray;
      unawaited(_native('setTray', tray));
    }
    return widget.child;
  }
}

class _CloseDialog extends StatelessWidget {
  const _CloseDialog({required this.downloading});
  final bool downloading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void cancel() => Navigator.pop(context);
    final actions = [
      Button(onPressed: cancel, child: Text(l10n.cancel)),
      Button(
        onPressed: () => Navigator.pop(context, 'exit'),
        child: Text(downloading ? l10n.offlineExit : l10n.closeExit),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, 'tray'),
        child: Text(downloading ? l10n.offlineTray : l10n.closeToTray),
      ),
    ];
    if (downloading) {
      return OfflineDialog(
        onClose: cancel,
        title: l10n.offlineCloseTitle,
        content: Text(l10n.offlineCloseBody),
        actions: actions,
      );
    }
    return ServerDialog(
      onClose: cancel,
      title: l10n.closeAskTitle,
      content: Text(l10n.closeAskBody),
      actions: actions,
    );
  }
}
