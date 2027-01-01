// The settings page: groups of categories on the left, the chosen category's rows on the right.
// A narrow window moves the category choice into the page.
import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/library_prefs.dart';
import '../../core/storage/pref.dart';
import '../../core/storage/windows_paths.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/smooth_scroll.dart';
import '../../player/disk_cache.dart';
import '../../player/player_prefs.dart';
import '../../player/ui/side_panels.dart';
import '../backup/backup_settings.dart';
import '../beacon/beacon_panel.dart';
import '../offline/offline_paths.dart';
import '../trakt/trakt_settings.dart';
import '../tray/window_controller.dart';
import 'about_settings.dart';
import 'danmaku_settings.dart';
import 'desktop_shortcut.dart';
import 'library_settings.dart';
import 'network_settings.dart';
import 'playback_settings.dart';
import 'settings_widgets.dart';

const _languageNames = {'zh': '中文', 'en': 'English'};

/// Below this page width the category list moves into a page-level selector.
const _narrowWidth = 680.0;

enum _Category {
  general(FluentIcons.settings),
  library(FluentIcons.library),
  offline(FluentIcons.download),
  network(FluentIcons.globe),
  beacon(FluentIcons.people),
  trakt(FluentIcons.history),
  backup(FluentIcons.cloud_upload),
  operations(FluentIcons.camera),
  playback(FluentIcons.play),
  cache(FluentIcons.database),
  subtitles(FluentIcons.closed_caption),
  danmaku(FluentIcons.comment),
  about(FluentIcons.info);

  const _Category(this.icon);
  final IconData icon;

  String label(AppLocalizations l10n) => switch (this) {
    general => l10n.settingsGeneral,
    library => l10n.navLibrary,
    offline => l10n.offlineDownloads,
    playback => l10n.settingsPlayback,
    operations => l10n.settingsOperations,
    cache => l10n.settingsPlayCache,
    subtitles => l10n.mediaSubtitles,
    danmaku => l10n.danmaku,
    network => l10n.settingsNetwork,
    beacon => l10n.watchTogether,
    trakt => l10n.settingsWatchSync,
    backup => l10n.settingsBackup,
    about => l10n.settingsAboutPlayer,
  };

  String navLabel(AppLocalizations l10n) => switch (this) {
    operations => l10n.settingsNavOperations,
    trakt => l10n.settingsNavWatchSync,
    backup => l10n.settingsNavBackup,
    playback => l10n.settingsNavPlayback,
    cache => l10n.settingsNavPlayCache,
    about => l10n.settingsNavAbout,
    _ => label(l10n),
  };

  Widget _content(int networkTab) => switch (this) {
    general => const _GeneralSettings(),
    library => const LibrarySettings(),
    offline => const _DownloadSettings(),
    operations => const _Operations(),
    playback => const PlaybackSettings(),
    cache => const _PlaybackCache(),
    danmaku => const DanmakuSettings(),
    subtitles => const SubtitleSettings(),
    network => NetworkSettings(initialTab: networkTab),
    beacon => const BeaconSettings(),
    trakt => const TraktSettings(),
    backup => const BackupSettings(),
    about => const AboutSettings(),
  };
}

/// The navigation is grouped by task; every existing category stays reachable.
enum _Group {
  general([
    _Category.general,
    _Category.library,
    _Category.offline,
    _Category.network,
    _Category.beacon,
    _Category.trakt,
    _Category.backup,
  ]),
  player([
    _Category.operations,
    _Category.playback,
    _Category.cache,
    _Category.subtitles,
    _Category.danmaku,
  ]),
  about([_Category.about]);

  const _Group(this.categories);
  final List<_Category> categories;

  String label(AppLocalizations l10n) => switch (this) {
    general => l10n.settingsGroupApplication,
    player => l10n.settingsGroupPlayback,
    about => l10n.settingsAbout,
  };
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    this.initialCategory,
    this.initialNetworkTab = 0,
  });
  final String? initialCategory;
  final int initialNetworkTab;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late _Category _category = _Category.values.firstWhere(
    (category) => category.name == widget.initialCategory,
    orElse: () => _Category.general,
  );

  void _select(_Category category) => setState(() => _category = category);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    return FluentTheme(
      data: theme.copyWith(
        scaffoldBackgroundColor: SealColors.settingsBackground,
        micaBackgroundColor: SealColors.settingsBackground,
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
                    SmoothScroll(child: _nav(l10n)),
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
          for (final category in group.categories) _navItem(category, l10n),
        ],
      ],
    ),
  );

  Widget _navItem(_Category category, AppLocalizations l10n) {
    final selected = category == _category;
    final name = category.label(l10n);
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      useMousePosition: false,
      style: const TooltipThemeData(waitDuration: Duration(milliseconds: 1200)),
      child: Builder(
        builder: (context) => HoverButton(
          onPressed: () => _select(category),
          onFocusChange: (focused) {
            if (!focused) {
              Tooltip.dismissAllToolTips();
              return;
            }
            // Let the previous row dismiss its tooltip before opening this one.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                context
                    .findAncestorStateOfType<TooltipState>()
                    ?.ensureTooltipVisible();
              }
            });
          },
          builder: (context, states) {
            final active = selected || states.isHovered;
            return Semantics(
              button: true,
              selected: selected,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 2),
                padding: const EdgeInsets.symmetric(
                  horizontal: 17,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  color: selected
                      ? const Color(0xFF343940)
                      : states.isHovered
                      ? SealColors.glassHover
                      : Colors.transparent,
                  border: Border.all(
                    color: states.isFocused
                        ? SealColors.accent
                        : selected
                        ? const Color(0x40FFFFFF)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  spacing: SealSpace.sm,
                  children: [
                    Icon(
                      category.icon,
                      size: 14,
                      color: active ? Colors.white : SealColors.textSecondary,
                    ),
                    Expanded(
                      child: Text(
                        category.navLabel(l10n),
                        semanticsLabel: name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active ? Colors.white : SealColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _narrow(AppLocalizations l10n) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          pageInset,
          SealSpace.sm,
          pageInset,
          0,
        ),
        child: GlassCombo<_Category>(
          value: _category,
          isExpanded: true,
          items: [
            for (final group in _Group.values) ...[
              ComboBoxItem(
                enabled: false,
                child: Text(
                  group.label(l10n),
                  style: const TextStyle(
                    fontSize: 12,
                    color: SealColors.textFaint,
                  ),
                ),
              ),
              for (final category in group.categories)
                ComboBoxItem(
                  value: category,
                  child: Row(
                    spacing: SealSpace.sm,
                    children: [
                      Icon(category.icon, size: 14),
                      Flexible(
                        child: Text(
                          category.label(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
          onChanged: (value) {
            if (value != null) _select(value);
          },
        ),
      ),
      Expanded(child: _content(l10n)),
    ],
  );

  Widget _content(AppLocalizations l10n) => ContentMotion(
    index: _category.index,
    child: SingleChildScrollView(
      key: ValueKey(_category),
      padding: const EdgeInsets.fromLTRB(24, SealSpace.lg, 36, pageInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_category != _Category.about) ...[
            Text(
              _category.label(l10n),
              style: FluentTheme.of(context).typography.title,
            ),
            const SizedBox(height: SealSpace.lg),
          ],
          Align(
            alignment: Alignment.topLeft,
            child: _category._content(widget.initialNetworkTab),
          ),
        ],
      ),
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
              controlWidth: settingsComboWidth,
              child: SettingsCombo<String>(
                value: ref.watch(prefLocale.provider),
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
            PrefChoice(l10n.settingsStartup, prefStartPage, {
              'home': l10n.navHome,
              'library': l10n.navLibrary,
              'favorites': l10n.navFavorites,
            }),
            SettingsRow(
              label: l10n.settingsCloseAction,
              hint: l10n.settingsCloseActionHint,
              controlWidth: settingsComboWidth,
              icon: FluentIcons.chrome_minimize,
              child: SettingsCombo<String>(
                value: ref.watch(prefCloseAction.provider),
                items: [
                  ComboBoxItem(value: 'ask', child: Text(l10n.closeActionAsk)),
                  ComboBoxItem(value: 'tray', child: Text(l10n.closeToTray)),
                  ComboBoxItem(value: 'exit', child: Text(l10n.closeExit)),
                ],
                onChanged: (value) => ref
                    .read(prefCloseAction.provider.notifier)
                    .set(value ?? 'ask'),
              ),
            ),
            if (packageLocalCache == null) const _DesktopShortcut(),
          ],
        ),
      ],
    );
  }
}

class _DesktopShortcut extends StatefulWidget {
  const _DesktopShortcut();
  @override
  State<_DesktopShortcut> createState() => _DesktopShortcutState();
}

class _DesktopShortcutState extends State<_DesktopShortcut> {
  bool _busy = false;
  bool? _success;

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _success = null;
    });
    try {
      await createDesktopShortcut();
      _success = true;
    } on Object {
      _success = false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SettingsRow(
      label: l.desktopShortcut,
      icon: FluentIcons.clone_to_desktop,
      hint: switch (_success) {
        true => l.shortcutCreated,
        false => l.shortcutFailed,
        null => null,
      },
      controlWidth: 160,
      child: Button(
        onPressed: _busy ? null : _create,
        child: Text(l.createShortcut),
      ),
    );
  }
}

class _Operations extends ConsumerWidget {
  const _Operations();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SettingsColumn(
      children: [
        SettingsSection(
          title: l10n.settingsSeek,
          children: [
            for (final (label, pref) in [
              (l10n.settingsForward, prefForward),
              (l10n.settingsRewind, prefRewind),
            ])
              PrefSlider(
                label: label,
                pref: pref,
                min: 3,
                max: 60,
                divisions: 57,
                format: (v) => l10n.settingsSeconds(v.round()),
              ),
            PrefSlider(
              label: l10n.settingsHoldRate,
              pref: prefHoldRate,
              min: 1.5,
              max: 4,
              divisions: 10,
              format: (v) => '$v×',
            ),
          ],
        ),
        SettingsSection(
          children: [
            Check(label: l10n.settingsAutoplay, pref: prefAutoplay),
            if (ref.watch(prefAutoplay.provider))
              PrefChoice(l10n.settingsCountdown, prefCountdown, {
                for (final n in [5, 10, 15]) n: l10n.settingsSeconds(n),
              }),
          ],
        ),
        SettingsSection(
          title: l10n.settingsVolume,
          children: [
            PrefSlider(
              label: l10n.settingsVolumeMax,
              pref: prefVolumeMax,
              min: 100,
              max: 150,
              divisions: 50,
              format: (v) => '${v.round()}%',
            ),
            PrefChoice(l10n.settingsVolumeStep, prefVolumeStep, {
              for (final n in [2, 5, 10]) n: '$n%',
            }),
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
              controlWidth: settingsComboWidth,
              child: SettingsCombo<String>(
                value: ref.watch(prefScreenshotFormat.provider),
                items: const [
                  ComboBoxItem(value: 'png', child: Text('PNG')),
                  ComboBoxItem(value: 'jpg', child: Text('JPG')),
                ],
                onChanged: (value) => ref
                    .read(prefScreenshotFormat.provider.notifier)
                    .set(value ?? 'png'),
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

class _DownloadSettings extends ConsumerWidget {
  const _DownloadSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return SettingsSection(
      children: [
        PrefBox(
          label: l.offlineDirectory,
          pref: prefDownloadDir,
          placeholder: ref.watch(downloadRootProvider),
          browseLabel: l.settingsBrowse,
          onBrowse: getDirectoryPath,
        ),
        Hint(l.offlineDirectoryHint),
        PrefChoice(l.offlineSlots, prefDownloadSlots, const {
          1: '1',
          2: '2',
          3: '3',
        }, hint: l.offlineSlotsHint),
        Check(label: l.offlineLimit, pref: prefDownloadLimit),
        if (ref.watch(prefDownloadLimit.provider))
          SettingsRow(
            label: l.offlineRate,
            controlWidth: settingsComboWidth,
            child: NumberBox<int>(
              value: ref.watch(prefDownloadRate.provider).clamp(1, 1000),
              min: 1,
              max: 1000,
              clearButton: false,
              onChanged: (rate) {
                if (rate != null) {
                  ref.read(prefDownloadRate.provider.notifier).set(rate);
                }
              },
            ),
          ),
        Check(label: l.offlineDefaultSubtitles, pref: prefDownloadSubtitles),
        PrefChoice(l.offlineCloseAction, prefDownloadClose, {
          'ask': l.closeActionAsk,
          'tray': l.offlineTray,
          'exit': l.offlineExit,
        }),
      ],
    );
  }
}

class _PlaybackCache extends ConsumerWidget {
  const _PlaybackCache();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return SettingsSection(
      children: [
        PrefSlider(
          label: l.settingsCacheMB,
          pref: prefCacheMB,
          min: 100,
          max: 2048,
          divisions: 1948,
          format: (v) => '${v.round()} MB',
        ),
        PrefSlider(
          label: l.settingsCacheSecs,
          pref: prefCacheSeconds,
          min: 30,
          max: 1200,
          divisions: 117,
          format: (v) => l.settingsSeconds(v.round()),
        ),
        PrefSlider(
          label: l.diskCacheLimit,
          pref: prefDiskGB,
          min: 0,
          max: 128,
          divisions: 128,
          format: (v) => v < 1 ? l.playerSubtitleOff : '${v.round()} GB',
        ),
        Hint(l.diskCacheHint),
        PrefBox(
          label: l.diskCacheDir,
          pref: prefDiskDir,
          openSubfolder: playbackCacheFolder,
          placeholder: defaultDiskRoot(ref.watch(supportDirProvider)),
          browseLabel: l.settingsBrowse,
          onBrowse: getDirectoryPath,
        ),
        _DiskUsage(key: ValueKey(ref.watch(diskDirectoryProvider))),
        Check(
          label: l.settingsPreloadNext,
          pref: prefPreloadNext,
          hint: l.preloadNextHint,
        ),
      ],
    );
  }
}

class _DiskUsage extends ConsumerStatefulWidget {
  const _DiskUsage({super.key});
  @override
  ConsumerState<_DiskUsage> createState() => _DiskUsageState();
}

class _DiskUsageState extends ConsumerState<_DiskUsage> {
  late final directory = ref.read(diskDirectoryProvider);
  late var usage = diskUsage(directory);
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder(
      future: usage,
      builder: (context, snapshot) {
        final result = snapshot.data;
        return SettingsRow(
          label: l.diskCacheUsed,
          hint: snapshot.hasError
              ? l.cacheFailed
              : result == null
              ? '…'
              : [
                  formatBytes(result.bytes),
                  if (result.skipped) l.diskCacheBusy,
                ].join(' · '),
          controlWidth: 200,
          child: Button(
            onPressed: snapshot.connectionState == ConnectionState.waiting
                ? null
                : () => setState(() {
                    usage = diskUsage(directory, clear: true);
                  }),
            child: Text(l.diskCacheClear),
          ),
        );
      },
    );
  }
}
