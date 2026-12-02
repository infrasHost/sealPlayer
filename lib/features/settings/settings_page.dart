// The settings page: groups of categories on the left, the chosen category's rows on the right.
// A narrow window moves the category choice into the page.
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

/// Below this page width the category list moves into a page-level selector.
const _narrowWidth = 680.0;

/// One shade for the whole page, as in the reference layout.
const _pageColor = Color(0xFF0C1117);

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

/// The navigation is grouped by task; every existing category stays reachable.
enum _Group {
  general([
    _Category.general,
    _Category.network,
    _Category.trakt,
    _Category.backup,
  ]),
  player([_Category.playback, _Category.subtitles]),
  about([_Category.about]);

  const _Group(this.categories);
  final List<_Category> categories;

  String label(AppLocalizations l10n) => switch (this) {
    general => l10n.settingsGeneral,
    player => l10n.settingsPlayback,
    about => l10n.settingsAbout,
  };
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  var _category = _Category.general;

  void _select(_Category category) => setState(() => _category = category);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    return FluentTheme(
      data: theme.copyWith(
        scaffoldBackgroundColor: _pageColor,
        micaBackgroundColor: _pageColor,
        buttonTheme: theme.buttonTheme.merge(
          const ButtonThemeData(
            defaultButtonStyle: ButtonStyle(
              shape: WidgetStatePropertyAll(StadiumBorder()),
            ),
          ),
        ),
      ),
      child: ScaffoldPage(
        padding: EdgeInsets.zero,
        header: SealHeader(windowBar: true, title: l10n.navSettings),
        content: LayoutBuilder(
          builder: (context, box) => box.maxWidth < _narrowWidth
              ? _narrow(l10n)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _nav(l10n),
                    Expanded(child: _content(l10n)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _nav(AppLocalizations l10n) => SizedBox(
    width: 240,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(32, SealSpace.sm, 4, pageInset),
      children: [
        for (final group in _Group.values) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(
              SealSpace.sm,
              group == _Group.general ? SealSpace.sm : SealSpace.xl,
              SealSpace.sm,
              SealSpace.xs,
            ),
            child: Text(
              group.label(l10n),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: SealColors.textFaint,
              ),
            ),
          ),
          for (final category in group.categories)
            HoverButton(
              onPressed: () => _select(category),
              builder: (context, states) => Semantics(
                button: true,
                selected: category == _category,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 17,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    color: category == _category
                        ? const Color(0xFF343940)
                        : Colors.transparent,
                    border: Border.all(
                      color: states.isFocused
                          ? SealColors.accent
                          : category == _category
                          ? const Color(0x40FFFFFF)
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    category.label(l10n),
                    style: TextStyle(
                      color: category == _category || states.isHovered
                          ? Colors.white
                          : SealColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    ),
  );

  Widget _narrow(AppLocalizations l10n) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          pageInset,
          SealSpace.sm,
          pageInset,
          0,
        ),
        child: ComboBox<_Category>(
          value: _category,
          isExpanded: true,
          items: [
            for (final category in _Group.values.expand(
              (group) => group.categories,
            ))
              ComboBoxItem(
                value: category,
                child: Row(
                  spacing: SealSpace.sm,
                  children: [
                    Icon(category.icon, size: 14),
                    Text(category.label(l10n)),
                  ],
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) _select(value);
          },
        ),
      ),
      Expanded(child: _content(l10n)),
    ],
  );

  Widget _content(AppLocalizations l10n) => SingleChildScrollView(
    // A new category starts at its top.
    key: ValueKey(_category),
    padding: const EdgeInsets.fromLTRB(24, SealSpace.lg, 36, pageInset),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _category.label(l10n),
          style: FluentTheme.of(context).typography.title,
        ),
        const SizedBox(height: SealSpace.lg),
        Align(alignment: Alignment.topLeft, child: _category._content),
      ],
    ),
  );
}

class _GeneralSettings extends ConsumerWidget {
  const _GeneralSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          children: [
            SettingsRow(
              label: l10n.settingsLanguage,
              icon: FluentIcons.globe,
              controlWidth: 200,
              child: SizedBox(
                height: 40,
                width: double.infinity,
                child: ComboBox<String>(
                  value: ref.watch(prefLocale.provider),
                  isExpanded: true,
                  items: [
                    ComboBoxItem(
                      value: '',
                      child: Text(l10n.settingsLanguageSystem),
                    ),
                    for (final entry in _languageNames.entries)
                      ComboBoxItem(value: entry.key, child: Text(entry.value)),
                  ],
                  onChanged: (value) =>
                      ref.read(prefLocale.provider.notifier).set(value ?? ''),
                ),
              ),
            ),
          ],
        ),
        SettingsSection(
          children: [
            SettingsRow(
              label: l10n.settingsCloseAction,
              hint: l10n.settingsCloseActionHint,
              controlWidth: 200,
              icon: FluentIcons.chrome_minimize,
              child: SizedBox(
                height: 40,
                width: double.infinity,
                child: ComboBox<String>(
                  value: ref.watch(prefCloseAction.provider),
                  isExpanded: true,
                  items: [
                    ComboBoxItem(
                      value: 'ask',
                      child: Text(l10n.closeActionAsk),
                    ),
                    ComboBoxItem(value: 'tray', child: Text(l10n.closeToTray)),
                    ComboBoxItem(value: 'exit', child: Text(l10n.closeExit)),
                  ],
                  onChanged: (value) => ref
                      .read(prefCloseAction.provider.notifier)
                      .set(value ?? 'ask'),
                ),
              ),
            ),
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
            SettingsRow(
              label: l10n.settingsScreenshotFormat,
              icon: FluentIcons.camera,
              controlWidth: 160,
              child: SizedBox(
                height: 40,
                width: double.infinity,
                child: ComboBox<String>(
                  value: ref.watch(prefScreenshotFormat.provider),
                  isExpanded: true,
                  items: const [
                    ComboBoxItem(value: 'png', child: Text('PNG')),
                    ComboBoxItem(value: 'jpg', child: Text('JPG')),
                  ],
                  onChanged: (value) => ref
                      .read(prefScreenshotFormat.provider.notifier)
                      .set(value ?? 'png'),
                ),
              ),
            ),
            Check(
              label: l10n.settingsScreenshotSubtitles,
              pref: prefScreenshotSubtitles,
              icon: FluentIcons.closed_caption,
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
            if (mpv.isNotEmpty)
              Text(
                l10n.aboutPlayer(mpv),
                style: const TextStyle(color: SealColors.textSecondary),
              ),
          ],
        ),
        SettingsSection(
          children: [
            SettingsRow(
              label: l10n.settingsLogs,
              hint: l10n.settingsLogsHint,
              icon: FluentIcons.folder_open,
              controlWidth: 160,
              child: Button(
                onPressed: () => Process.run('explorer.exe', [
                  p.join(ref.read(supportDirProvider), 'logs'),
                ]),
                child: Text(l10n.settingsOpenFolder),
              ),
            ),
          ],
        ),
        SettingsSection(
          children: [
            SettingsRow(
              label: l10n.settingsCache,
              hint: l10n.settingsCacheHint,
              icon: FluentIcons.delete,
              controlWidth: 300,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: SealSpace.md,
                runSpacing: SealSpace.sm,
                children: [
                  Button(
                    onPressed: _clearCache,
                    child: Text(l10n.settingsClearCache),
                  ),
                  if (_cleared)
                    Text(
                      l10n.settingsCacheCleared,
                      style: const TextStyle(color: SealColors.success),
                    ),
                ],
              ),
            ),
          ],
        ),
        SettingsSection(
          children: [
            SettingsRow(
              label: l10n.settingsLicenses,
              hint: l10n.settingsLicensesHint,
              icon: FluentIcons.document,
              controlWidth: 220,
              child: Button(
                onPressed: () => context.push(licensesPath),
                child: Text(l10n.settingsViewLicenses),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
