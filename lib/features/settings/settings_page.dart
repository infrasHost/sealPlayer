// The settings page: categories on the left, the chosen category's sections on the right.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/image_cache.dart';
import '../../core/widgets/media.dart';
import '../../player/player_prefs.dart';
import '../backup/backup_settings.dart';
import '../trakt/trakt_settings.dart';
import '../tray/window_controller.dart';
import 'network_settings.dart';
import 'playback_settings.dart';
import 'settings_widgets.dart';

const _languageNames = {'zh': '中文', 'en': 'English'};

enum _Category {
  general(FluentIcons.settings),
  playback(FluentIcons.play),
  subtitles(FluentIcons.closed_caption),
  network(FluentIcons.globe),
  trakt(FluentIcons.history),
  backup(FluentIcons.cloud_upload),
  about(FluentIcons.info);

  const _Category(this.icon);
  final IconData icon;

  String label(AppLocalizations l10n) => switch (this) {
        general => l10n.settingsGeneral,
        playback => l10n.settingsPlayback,
        subtitles => l10n.settingsSubtitlesDanmaku,
        network => l10n.settingsNetwork,
        trakt => l10n.settingsTrakt,
        backup => l10n.settingsBackup,
        about => l10n.settingsAbout,
      };

  Widget get _content => switch (this) {
        general => const _GeneralSettings(),
        playback => const PlaybackSettings(),
        subtitles => const SubtitleSettings(),
        network => const NetworkSettings(),
        trakt => const TraktSettings(),
        backup => const BackupSettings(),
        about => const _About(),
      };
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  var _category = _Category.general;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: SealHeader(title: l10n.navSettings),
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 208,
            child: ListView(
              padding: const EdgeInsets.only(left: pageInset - SealSpace.sm, bottom: pageInset),
              children: [
                for (final category in _Category.values)
                  ListTile.selectable(
                    leading: Icon(category.icon, size: 16),
                    title: Text(category.label(l10n)),
                    selected: category == _category,
                    onSelectionChange: (selected) => setState(() => _category = category),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              // A new category starts at its top.
              key: ValueKey(_category),
              padding: const EdgeInsets.fromLTRB(SealSpace.xl, SealSpace.xs, pageInset, pageInset),
              child: Align(alignment: Alignment.topLeft, child: _category._content),
            ),
          ),
        ],
      ),
    );
  }
}

class _GeneralSettings extends ConsumerWidget {
  const _GeneralSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsLanguage,
          children: [
            ComboBox<String>(
              value: ref.watch(prefLocale.provider),
              items: [
                ComboBoxItem(value: '', child: Text(l10n.settingsLanguageSystem)),
                for (final entry in _languageNames.entries) ComboBoxItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) => ref.read(prefLocale.provider.notifier).set(value ?? ''),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.settingsCloseAction,
          children: [
            ComboBox<String>(
              value: ref.watch(prefCloseAction.provider),
              items: [
                ComboBoxItem(value: 'ask', child: Text(l10n.closeActionAsk)),
                ComboBoxItem(value: 'tray', child: Text(l10n.closeToTray)),
                ComboBoxItem(value: 'exit', child: Text(l10n.closeExit)),
              ],
              onChanged: (value) => ref.read(prefCloseAction.provider.notifier).set(value ?? 'ask'),
            ),
            Hint(l10n.settingsCloseActionHint),
          ],
        ),
        SettingsSection(
          title: l10n.settingsScreenshots,
          children: [
            PrefBox(
              label: l10n.settingsScreenshotDir,
              pref: prefScreenshotDir,
              placeholder: defaultScreenshotDir(),
              browseLabel: l10n.settingsBrowse,
              onBrowse: getDirectoryPath,
            ),
            InfoLabel(
              label: l10n.settingsScreenshotFormat,
              child: ComboBox<String>(
                value: ref.watch(prefScreenshotFormat.provider),
                items: const [
                  ComboBoxItem(value: 'png', child: Text('PNG')),
                  ComboBoxItem(value: 'jpg', child: Text('JPG')),
                ],
                onChanged: (value) => ref.read(prefScreenshotFormat.provider.notifier).set(value ?? 'png'),
              ),
            ),
            Checkbox(
              checked: ref.watch(prefScreenshotSubtitles.provider),
              onChanged: (value) => ref.read(prefScreenshotSubtitles.provider.notifier).set(value ?? true),
              content: Text(l10n.settingsScreenshotSubtitles),
            ),
          ],
        ),
      ],
    );
  }
}

class _About extends ConsumerStatefulWidget {
  const _About();

  @override
  ConsumerState<_About> createState() => _AboutState();
}

class _AboutState extends ConsumerState<_About> {
  bool _cleared = false;

  Future<void> _clearCache() async {
    await ref.read(cacheBoxProvider).clear();
    await imageCacheManager.emptyCache();
    PaintingBinding.instance.imageCache.clear();
    if (mounted) setState(() => _cleared = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mpv = ref.watch(mpvVersionProvider).value ?? '';
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.appTitle,
          children: [
            Text(l10n.aboutVersion(appVersion)),
            if (mpv.isNotEmpty) Text(l10n.aboutPlayer(mpv), style: const TextStyle(color: SealColors.textSecondary)),
          ],
        ),
        SettingsSection(
          title: l10n.settingsLogs,
          children: [
            Hint(l10n.settingsLogsHint),
            Button(
              onPressed: () => Process.run('explorer.exe', [p.join(ref.read(supportDirProvider), 'logs')]),
              child: Text(l10n.settingsOpenFolder),
            ),
          ],
        ),
        SettingsSection(
          title: l10n.settingsCache,          children: [
            Hint(l10n.settingsCacheHint),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.md,
              children: [
                Button(onPressed: _clearCache, child: Text(l10n.settingsClearCache)),
                if (_cleared) Text(l10n.settingsCacheCleared, style: const TextStyle(color: SealColors.success)),
              ],
            ),
          ],
        ),
        SettingsSection(
          title: l10n.settingsLicenses,
          children: [
            Hint(l10n.settingsLicensesHint),
            Button(onPressed: () => context.push(licensesPath), child: Text(l10n.settingsViewLicenses)),
          ],
        ),
      ],
    );
  }
}
