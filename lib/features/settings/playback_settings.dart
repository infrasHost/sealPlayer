// Settings for playback: audio output, live TV, subtitle fonts and custom mpv options; and the
// keys of the online subtitle and danmaku services.
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/storage/app_storage.dart';
import '../../player/danmaku/danmaku_overlay.dart';
import '../../player/player_prefs.dart';
import '../../player/ui/search_dialogs.dart';
import 'settings_widgets.dart';

class PlaybackSettings extends ConsumerWidget {
  const PlaybackSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final devices = ref.watch(audioDevicesProvider).value ?? const [];
    final device = ref.watch(prefAudioDevice.provider);
    final fontsDir = Directory(subtitleFontsDir(ref.watch(supportDirProvider)));
    final fontCount = fontsDir.existsSync()
        ? fontsDir.listSync().whereType<File>().length
        : 0;
    final ignored = ref.watch(userMpvConfProvider).ignored;
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsAudio,
          children: [
            SettingsRow(
              label: l10n.settingsAudioDevice,
              controlWidth: settingsComboWidth,
              child: SettingsCombo<String>(
                value: device,
                items: [
                  ComboBoxItem(
                    value: 'auto',
                    child: Text(l10n.settingsAudioDeviceAuto),
                  ),
                  for (final d in devices)
                    if (d.name != 'auto')
                      ComboBoxItem(value: d.name, child: Text(d.description)),
                  // A saved device that is unplugged now stays selectable, so it is not lost.
                  if (device != 'auto' && !devices.any((d) => d.name == device))
                    ComboBoxItem(value: device, child: Text(device)),
                ],
                onChanged: (value) => ref
                    .read(prefAudioDevice.provider.notifier)
                    .set(value ?? 'auto'),
              ),
            ),
            Check(
              label: l10n.settingsPassthrough,
              hint: l10n.settingsPassthroughHint,
              pref: prefAudioPassthrough,
            ),
            Check(
              label: l10n.settingsExclusive,
              hint: l10n.settingsExclusiveHint,
              pref: prefAudioExclusive,
            ),
          ],
        ),
        SettingsSection(
          title: l10n.settingsLive,
          children: [
            Check(
              label: l10n.settingsLiveDirect,
              hint: l10n.settingsLiveDirectHint,
              pref: prefLiveDirect,
            ),
          ],
        ),
        SettingsSection(
          title: l10n.settingsFonts,
          children: [
            Hint(l10n.settingsFontsHint(fontCount)),
            Button(
              onPressed: () {
                fontsDir.createSync(recursive: true);
                Process.run('explorer.exe', [fontsDir.path]);
              },
              child: Text(l10n.settingsOpenFolder),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.settingsMpvConf,
          children: [
            Hint(l10n.settingsMpvConfHint),
            SizedBox(
              width: settingsTextWidth,
              child: TextFormBox(
                initialValue: ref.read(prefMpvConf.provider),
                placeholder: 'deband=yes\nscale=ewa_lanczossharp',
                minLines: 5,
                maxLines: 12,
                style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                onChanged: (value) =>
                    ref.read(prefMpvConf.provider.notifier).set(value),
              ),
            ),
            if (ignored.isNotEmpty)
              SettingsSub(
                SizedBox(
                  width: settingsTextWidth,
                  child: InfoBar(
                    title: Text(
                      l10n.settingsMpvConfIgnored(ignored.join(', ')),
                    ),
                    severity: InfoBarSeverity.warning,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class SubtitleSettings extends StatelessWidget {
  const SubtitleSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsOnlineSub,
          children: [
            SecretBox(
              label: l10n.settingsOpenSubtitlesKey,
              secret: secretOpenSubtitlesKey,
            ),
            SecretBox(label: l10n.settingsAssrtToken, secret: secretAssrtToken),
          ],
        ),
      ],
    );
  }
}

class DanmakuSettings extends StatelessWidget {
  const DanmakuSettings({super.key});
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsDanmaku,
          children: [
            SecretBox(
              label: l10n.settingsDandanAppId,
              secret: secretDandanplayAppId,
              hidden: false,
            ),
            SecretBox(
              label: l10n.settingsDandanAppSecret,
              secret: secretDandanplayAppSecret,
            ),
            Hint(l10n.settingsSecretsHint),
          ],
        ),
      ],
    );
  }
}
