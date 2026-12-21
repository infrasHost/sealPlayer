import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/app_localizations.dart';
import 'core/net/proxy.dart';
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
    ref.watch(networkSettingsProvider);
    ref.watch(beaconProvider);
    // Created at startup, so what Trakt has not received yet is sent again.
    ref.listen(traktProvider, (previous, next) {});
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
      builder: (context, child) => WindowController(child: child!),
    );
  }
}
