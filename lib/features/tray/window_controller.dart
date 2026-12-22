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
import '../servers/server_dialog.dart';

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

/// Wraps the app: answers the close button and the tray menu, and keeps the tray icon in
/// step with the setting. The icon exists only while closing goes to the tray.
class WindowController extends ConsumerStatefulWidget {
  const WindowController({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<WindowController> createState() => _WindowControllerState();
}

class _WindowControllerState extends ConsumerState<WindowController> {
  bool _asking = false;
  List<Object>? _tray;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      try {
        if (call.method == 'close') await _close();
        if (call.method == 'quit') await _quit();
      } on Object catch (error, stack) {
        // A close button that does nothing is worse than losing a stop report.
        AppLog.error('closing failed', error, stack);
        await _native('quit');
      }
    });
    unawaited(_native('setCloseHandled', true));
  }

  // No dispose: the handler lives as long as the app. After a restore the app is rebuilt, and
  // the new state's initState runs before this one is disposed, so clearing the handler here
  // would remove the new one.

  Future<void> _close() async {
    var action = ref.read(prefCloseAction.provider);
    if (action == 'ask') {
      if (_asking) return;
      final context = ref
          .read(routerProvider)
          .routerDelegate
          .navigatorKey
          .currentContext;
      if (context == null) return _quit();
      _asking = true;
      final chosen = await showDialog<String>(
        context: context,
        builder: (context) => const _CloseDialog(),
      );
      _asking = false;
      if (chosen == null) return;
      ref.read(prefCloseAction.provider.notifier).set(chosen);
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
    if (mounted) {
      await _native('hideToTray', AppLocalizations.of(context).trayHidden);
    }
  }

  Future<void> _quit() async {
    await PlaybackSession.active?.close();
    // Settings are written in the background; make sure the last ones reach the disk.
    await ref.read(stateBoxProvider).flush();
    await ref.read(networkBootProvider)?.shutdown();
    await _native('quit');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
  const _CloseDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ServerDialog(
      onClose: () => Navigator.pop(context),
      title: l10n.closeAskTitle,
      content: Text(l10n.closeAskBody),
      actions: [
        Button(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        Button(
          onPressed: () => Navigator.pop(context, 'exit'),
          child: Text(l10n.closeExit),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, 'tray'),
          child: Text(l10n.closeToTray),
        ),
      ],
    );
  }
}
