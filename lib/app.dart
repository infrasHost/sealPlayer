import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/app_localizations.dart';
import 'core/net/proxy.dart';
import 'core/net/network_boot.dart';
import 'core/router/router.dart';
import 'core/storage/pref.dart';
import 'core/theme/theme.dart';
import 'features/settings/network_notice.dart';
import 'features/trakt/trakt.dart';
import 'features/tray/window_controller.dart';

class SealApp extends ConsumerWidget {
  const SealApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(prefLocale.provider);
    ref.watch(networkSettingsProvider);
    // Created at startup, so what Trakt has not received yet is sent again.
    ref.listen(traktProvider, (previous, next) {});
    return FluentApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: sealTheme,
      locale: locale.isEmpty ? null : Locale(locale),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: ref.watch(routerProvider),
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
                        if (owner.announcement.isNotEmpty)
                          InfoBar(
                            title: Text(networkNotice(l, owner.announcement)),
                            onClose: owner.dismissAnnouncement,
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
