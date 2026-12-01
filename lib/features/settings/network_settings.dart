// Settings: the app's proxy and the certificate check for Emby servers.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/proxy.dart';
import '../../core/theme/tokens.dart';
import 'settings_widgets.dart';

class NetworkSettings extends ConsumerWidget {
  const NetworkSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final mode = ref.watch(prefProxyMode.provider);
    final address = ref.watch(prefProxyAddress.provider);
    final system = mode == 'system' ? systemProxy() : null;
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsProxy,
          children: [
            RadioGroup<String>(
              groupValue: mode,
              onChanged: (value) => ref.read(prefProxyMode.provider.notifier).set(value ?? 'system'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: SealSpace.sm,
                children: [
                  RadioButton<String>(value: 'direct', content: Text(l10n.proxyDirect)),
                  RadioButton<String>(value: 'system', content: Text(l10n.proxySystem)),
                  RadioButton<String>(value: 'manual', content: Text(l10n.proxyManual)),
                ],
              ),
            ),
            if (mode == 'system')
              Hint(system == null ? l10n.proxySystemNone : l10n.proxySystemFound(system.server)),
            if (mode == 'manual') ...[
              PrefBox(label: l10n.proxyAddress, pref: prefProxyAddress, placeholder: '127.0.0.1:7890'),
              if (address.trim().isNotEmpty && parseProxyAddress(address) == null)
                SizedBox(
                  width: settingsTextWidth,
                  child: InfoBar(title: Text(l10n.proxyAddressInvalid), severity: InfoBarSeverity.warning),
                ),
            ],
            if (mode != 'direct') ...[
              Check(label: l10n.proxyEmby, hint: l10n.proxyEmbyHint, pref: prefProxyEmby),
              Check(label: l10n.proxyOthers, hint: l10n.proxyOthersHint, pref: prefProxyOthers),
              Hint(l10n.proxyHint),
            ],
          ],
        ),
      ],
    );
  }
}
