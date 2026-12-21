import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/app_localizations.dart';
import 'core/net/proxy.dart';
import 'core/net/network_boot.dart';
import 'core/router/router.dart';
import 'core/servers/servers.dart';
import 'core/storage/pref.dart';
import 'core/theme/theme.dart';
import 'features/beacon/beacon.dart';
import 'features/settings/network_notice.dart';
import 'features/settings/network_setup.dart';
import 'features/trakt/trakt.dart';
import 'features/tray/window_controller.dart';

class SealApp extends ConsumerWidget {
  const SealApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(prefLocale.provider);
    final router = ref.watch(routerProvider);
    final signedIn = ref.watch(
      serversProvider.select((servers) => servers.isNotEmpty),
    );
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
      builder: (context, child) {
        final owner = ref.watch(networkBootProvider);
        return WindowController(
          child: owner == null
              ? child!
              : ListenableBuilder(
                  listenable: owner,
                  child: child,
                  builder: (context, body) {
                    final l = AppLocalizations.of(context);
                    return Column(
                      children: [
                        if (signedIn && owner.systemWarning)
                          Overlay.wrap(
                            clipBehavior: Clip.none,
                            child: InfoBar.warning(
                              key: const Key('systemProxyWarning'),
                              title: Text(systemProxyWarning(l)),
                              action: Button(
                                onPressed: () {
                                  final navigator = router
                                      .routerDelegate
                                      .navigatorKey
                                      .currentContext;
                                  if (navigator == null) return;
                                  owner.dismissSystemWarning();
                                  showNetworkSettingsDialog(navigator);
                                },
                                child: Text(l.netEdit),
                              ),
                              onClose: owner.dismissSystemWarning,
                            ),
                          ),
                        if (owner.announcement.isNotEmpty)
                          Overlay.wrap(
                            clipBehavior: Clip.none,
                            child: InfoBar(
                              title: Text(networkNotice(l, owner.announcement)),
                              onClose: owner.dismissAnnouncement,
                            ),
                          ),
                        Expanded(child: body!),
                      ],
                    );
                  },
                ),
        );
      },
    );
  }
}
