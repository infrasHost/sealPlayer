import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/storage/app_storage.dart';
import '../../core/theme/tokens.dart';
import '../../player/danmaku/danmaku_overlay.dart';
import '../../player/player_prefs.dart';
import '../../player/ui/search_dialogs.dart';
import '../../player/ui/side_panels.dart';
import 'settings_widgets.dart';

class PlaybackSettings extends ConsumerWidget {
  const PlaybackSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final devices = ref.watch(audioDevicesProvider).value ?? const [];
    final device = ref.watch(prefAudioDevice.provider);
    final skipChoices = {
      'off': l10n.playerSubtitleOff,
      'button': l10n.settingsSkipButton,
      'auto': l10n.settingsSkipAuto,
    };
    final ignored = ref.watch(userMpvConfProvider).ignored;
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsVideo,
          children: [
            PrefChoice(l10n.settingsDecode, prefHwdec, {
              'auto-safe': l10n.decodeSafe,
              'd3d11va': l10n.decodeHardware,
              'd3d11va-copy': l10n.decodeCopy,
              'no': l10n.decodeSoftware,
            }, hint: l10n.decodeHint),
            PrefChoice(l10n.settingsRenderer, prefVideoOutput, {
              'gpu-next': l10n.renderModern,
              'gpu': l10n.renderCompatibility,
            }),
            Check(
              label: l10n.settingsHDR,
              hint: l10n.settingsHDRHint,
              pref: prefHdr,
            ),
            Check(
              label: l10n.settingsFast,
              hint: l10n.settingsFastHint,
              pref: prefFastDecode,
            ),
            Check(
              label: l10n.settingsStretch,
              hint: l10n.settingsStretchHint,
              pref: prefStretchSubs,
            ),
          ],
        ),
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
              label: l10n.settingsStereo,
              hint: l10n.settingsStereoHint,
              pref: prefStereo,
            ),
            Check(
              label: l10n.settingsExclusive,
              hint: l10n.settingsExclusiveHint,
              pref: prefAudioExclusive,
            ),
          ],
        ),
        SettingsSection(
          children: [
            Check(label: l10n.settingsFullscreen, pref: prefFullscreen),
            PrefChoice(l10n.playerSkipIntro, prefIntro, skipChoices),
            PrefChoice(l10n.playerSkipCredits, prefCredits, skipChoices),
            Check(label: l10n.settingsMarkers, pref: prefChapterMarks),
          ],
        ),
        SettingsSection(
          title: l10n.settingsVersions,
          children: [
            Hint(l10n.settingsVersionsHint),
            SizedBox(
              width: settingsTextWidth,
              child: PrefText(prefVersionRules, '2160p\n1080p', maxLines: 4),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.playerSecondSubtitle,
          children: [
            Check(label: l10n.settingsSecond, pref: prefSecondary),
            if (ref.watch(prefSecondary.provider))
              PrefChoice(l10n.settingsSecondLanguage, prefSecondaryLanguage, {
                '': l10n.playerSubtitleOff,
                ...subtitleLanguages,
              }),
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
          title: l10n.settingsMpvConf,
          children: [
            Hint(l10n.settingsMpvConfHint),
            SizedBox(
              width: settingsTextWidth,
              child: PrefText(
                prefMpvConf,
                'deband=yes\nscale=ewa_lanczossharp',
                maxLines: 6,
              ),
            ),
            Button(
              onPressed: () => ref.read(prefMpvConf.provider.notifier).set(''),
              child: Text(l10n.clear),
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
        SettingsSection(
          title: l10n.settingsLogs,
          children: [
            Check(
              label: l10n.settingsPlayerLog,
              hint: l10n.settingsPlayerLogHint,
              pref: prefPlayerLogging,
            ),
            const LogsButton(),
          ],
        ),
      ],
    );
  }
}

class LogsButton extends ConsumerWidget {
  const LogsButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Button(
    onPressed: () async {
      final directory = Directory('${ref.read(supportDirProvider)}/logs');
      await directory.create(recursive: true);
      await Process.run('explorer.exe', [directory.uri.toFilePath()]);
    },
    child: Text(AppLocalizations.of(context).settingsOpenLogs),
  );
}

class SubtitleSettings extends ConsumerWidget {
  const SubtitleSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final fontsDir = Directory(subtitleFontsDir(ref.watch(supportDirProvider)));
    final fontCount = fontsDir.existsSync()
        ? fontsDir.listSync().whereType<File>().length
        : 0;
    final ass = {
      'no': l10n.assOriginal,
      'scale': l10n.assScale,
      'yes': l10n.assStyle,
      'force': l10n.assForce,
      'strip': l10n.assPlain,
    };
    return SettingsColumn(
      children: [
        const SubtitlePreview(),
        SettingsSection(
          title: l10n.subStyleTitle,
          children: subtitleStyleControls(context, ref),
        ),
        SettingsSection(
          title: l10n.settingsAss,
          children: [
            PrefChoice(l10n.playerPrimarySubtitle, prefAssOverride, ass),
            PrefChoice(l10n.playerSecondSubtitle, prefSecondAssOverride, ass),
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
          title: l10n.settingsOnlineSub,
          children: [
            SecretBox(
              label: l10n.settingsOpenSubtitlesKey,
              secret: secretOpenSubtitlesKey,
            ),
            SecretBox(label: l10n.settingsAssrtToken, secret: secretAssrtToken),
            PrefChoice(
              l10n.settingsOnlineLanguage,
              prefSubtitleLanguage,
              subtitleLanguages,
            ),
            Hint(l10n.settingsSecretsHint),
          ],
        ),
      ],
    );
  }
}

class SubtitlePreview extends ConsumerWidget {
  const SubtitlePreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context).settingsSubPreview;
    final font = ref.watch(prefSubFont.provider).trim();
    final size =
        ref.watch(prefSubFontSize.provider) * ref.watch(prefSubScale.provider);
    final border = ref.watch(prefSubBorderSize.provider);
    final shadow = ref.watch(prefSubShadow.provider);
    final shadows = shadow > 0
        ? [
            Shadow(
              offset: Offset(shadow, shadow),
              color: Color(ref.watch(prefSubShadowColor.provider)),
            ),
          ]
        : null;
    final style = TextStyle(
      fontFamily: font.isEmpty ? null : font,
      fontSize: size * .65,
      fontWeight: ref.watch(prefSubBold.provider)
          ? FontWeight.bold
          : FontWeight.normal,
      height: 1.3,
    );
    return Container(
      height: 160,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(SealRadius.lg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF121923), Color(0xFF35485D), Color(0xFF141B27)],
        ),
      ),
      alignment: Alignment(
        0,
        (ref.watch(prefSubPos.provider) / 50 - 1).clamp(-1.0, 1.0),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Stack(
          children: [
            if (border > 0)
              ExcludeSemantics(
                child: Text(
                  text,
                  style: style.copyWith(
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeJoin = StrokeJoin.round
                      ..strokeWidth = border * 1.3
                      ..color = Color(ref.watch(prefSubBorderColor.provider)),
                    shadows: shadows,
                  ),
                ),
              ),
            Text(
              text,
              style: style.copyWith(
                color: Color(ref.watch(prefSubColor.provider)),
                shadows: border == 0 ? shadows : null,
              ),
            ),
          ],
        ),
      ),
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
