import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/app_localizations.dart';
import 'core/router/router.dart';
import 'core/storage/pref.dart';
import 'core/theme/theme.dart';
import 'features/beacon/beacon.dart';
import 'features/trakt/trakt.dart';
import 'features/tray/window_controller.dart';

class SealApp extends ConsumerWidget {
  const SealApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(prefLocale.provider);
    final router = ref.watch(routerProvider);
    ref.watch(beaconProvider);
    for (final service in historyServices) {
      ref.listen(service.provider, (_, _) {});
    }
    return FluentApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: sealTheme,
      scrollBehavior: const SealScrollBehavior(),
      locale: locale.isEmpty ? null : Locale(locale),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (context, child) =>
          _FocusHighlightGuard(child: WindowController(child: child!)),
    );
  }
}

class _FocusHighlightGuard extends StatefulWidget {
  const _FocusHighlightGuard({required this.child});

  final Widget child;

  @override
  State<_FocusHighlightGuard> createState() => _FocusHighlightGuardState();
}

class _FocusHighlightGuardState extends State<_FocusHighlightGuard> {
  static final _navKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.tab,
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && _navKeys.contains(event.logicalKey)) {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse) {
          FocusManager.instance.highlightStrategy =
              FocusHighlightStrategy.alwaysTouch;
        }
      },
      child: widget.child,
    );
  }
}
