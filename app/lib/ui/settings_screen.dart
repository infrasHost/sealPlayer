library;

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app_logs.dart';
import '../app/app_preferences.dart';
import '../app/app_state.dart';
import '../app/backup.dart';
import '../app/subtitle_fonts.dart';
import '../app/build_info.dart';
import '../app/mpv_config.dart';
import '../app/playback_cache.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import '../trakt/trakt_client.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/page_header.dart';

enum _SettingsPage {
  general,
  media,
  player,
  interaction,
  network,
  trakt,
  backup,
  logs,
  about,
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  _SettingsPage _page = _SettingsPage.general;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        PageHeader(title: l10n.settings, subtitle: l10n.settingsDescription),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 900;
              final compactNav =
                  constraints.maxWidth < SealLayout.collapseBreakpoint;
              final selector = _CategorySelector(
                selected: _page,
                horizontal: stacked,
                compactNav: compactNav,
                onSelected: (value) => setState(() => _page = value),
              );
              final panel = _SettingsPanel(page: _page);
              if (stacked) {
                return Column(
                  children: [
                    selector,
                    const Divider(height: 1),
                    Expanded(child: panel)
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(width: 220, child: selector),
                  const VerticalDivider(width: 1),
                  Expanded(child: panel),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CategorySelector extends StatelessWidget {
  const _CategorySelector({
    required this.selected,
    required this.horizontal,
    required this.compactNav,
    required this.onSelected,
  });

  final _SettingsPage selected;
  final bool horizontal;
  final bool compactNav;
  final ValueChanged<_SettingsPage> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final entries = <(_SettingsPage, IconData, String)>[
      (_SettingsPage.general, Icons.tune_rounded, l10n.general),
      (_SettingsPage.media, Icons.video_library_outlined, l10n.mediaLibrary),
      (_SettingsPage.player, Icons.play_circle_outline, l10n.player),
      (_SettingsPage.interaction, Icons.touch_app_outlined, l10n.interaction),
      (_SettingsPage.network, Icons.language_rounded, l10n.network),
      (_SettingsPage.trakt, Icons.sync_alt_rounded, l10n.trakt),
      (_SettingsPage.backup, Icons.backup_outlined, l10n.backupAndRestore),
      (_SettingsPage.logs, Icons.description_outlined, l10n.logs),
      (_SettingsPage.about, Icons.info_outline_rounded, l10n.about),
    ];
    if (horizontal) {
      // The nine chips stay in a horizontal scroller (its 280ms edge
      // animation is untouched) so they never squeeze; on narrow windows a
      // "More" menu additionally exposes every category without scrolling.
      return SizedBox(
        height: 54,
        child: Row(
          children: [
            Expanded(
              child: AdaptiveHorizontalScroller(
                compactControls: true,
                builder: (context, controller) => ListView.separated(
                  controller: controller,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                  scrollDirection: Axis.horizontal,
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isSelected = selected == entry.$1;
                    return ChoiceChip(
                      avatar: Icon(entry.$2, size: 17),
                      // Non-colour redundancy for selection: a check glyph
                      // on top of the theme's semi-bold selected label
                      // (chipTheme.secondaryLabelStyle is left untouched).
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSelected)
                            Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: context.seal.onAccent,
                            ),
                          if (isSelected) const SizedBox(width: 4),
                          Text(entry.$3),
                        ],
                      ),
                      selected: isSelected,
                      showCheckmark: false,
                      onSelected: (_) => onSelected(entry.$1),
                    );
                  },
                ),
              ),
            ),
            if (compactNav)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: PopupMenuButton<_SettingsPage>(
                  tooltip: l10n.viewMore,
                  onSelected: onSelected,
                  itemBuilder: (context) => [
                    for (final entry in entries)
                      PopupMenuItem<_SettingsPage>(
                        value: entry.$1,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(entry.$2, size: 18),
                            const SizedBox(width: 10),
                            Text(entry.$3),
                            if (selected == entry.$1) ...[
                              const SizedBox(width: 10),
                              Icon(Icons.check_rounded,
                                  size: 16, color: accent),
                            ],
                          ],
                        ),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.more_horiz_rounded, size: 20),
                        const SizedBox(width: 4),
                        Text(
                          l10n.viewMore,
                          style: const TextStyle(fontSize: SealType.label),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ListTile(
              selected: selected == entry.$1,
              selectedTileColor: accent.withValues(alpha: .13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(SealRadius.card),
              ),
              // Non-colour redundancy: a leading indicator bar, a heavier
              // label and a trailing check mark all mark the selected row.
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 3,
                    height: 22,
                    decoration: BoxDecoration(
                      color: selected == entry.$1
                          ? accent
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(entry.$2, size: 20),
                ],
              ),
              title: Text(
                entry.$3,
                style: TextStyle(
                  fontSize: SealType.body,
                  fontWeight: selected == entry.$1
                      ? SealType.semiBold
                      : FontWeight.normal,
                ),
              ),
              trailing: selected == entry.$1
                  ? Icon(Icons.check_rounded, size: 18, color: accent)
                  : null,
              onTap: () => onSelected(entry.$1),
            ),
          ),
      ],
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.page});

  final _SettingsPage page;

  @override
  Widget build(BuildContext context) => switch (page) {
        _SettingsPage.general => const _GeneralSettings(),
        _SettingsPage.media => const _MediaSettings(),
        _SettingsPage.player => const _PlayerSettings(),
        _SettingsPage.interaction => const _InteractionSettings(),
        _SettingsPage.network => const _NetworkSettings(),
        _SettingsPage.trakt => const _TraktSettings(),
        _SettingsPage.backup => const _BackupSettings(),
        _SettingsPage.logs => const _LogSettings(),
        _SettingsPage.about => const _AboutSettings(),
      };
}

class _GeneralSettings extends StatelessWidget {
  const _GeneralSettings();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final l10n = AppLocalizations.of(context);
    return _SettingsList(
      children: [
        _SectionTitle(l10n.languageAndAppearance),
        _SettingsCard(
          children: [
            _DropdownSetting<AppLocaleMode>(
              title: l10n.language,
              subtitle: l10n.languageDescription,
              value: prefs.localeMode,
              values: [
                DropdownMenuItem(
                  value: AppLocaleMode.system,
                  child: Text(l10n.followSystem),
                ),
                const DropdownMenuItem(
                  value: AppLocaleMode.zh,
                  child: Text('简体中文'),
                ),
                const DropdownMenuItem(
                  value: AppLocaleMode.en,
                  child: Text('English'),
                ),
              ],
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(localeMode: value),
              ),
            ),
            const _SettingsDivider(),
            _DropdownSetting<AppThemeMode>(
              title: l10n.themeMode,
              subtitle: l10n.themeModeDescription,
              value: prefs.themeMode,
              values: [
                DropdownMenuItem(
                  value: AppThemeMode.system,
                  child: Text(l10n.followSystem),
                ),
                DropdownMenuItem(
                  value: AppThemeMode.dark,
                  child: Text(l10n.themeDark),
                ),
                DropdownMenuItem(
                  value: AppThemeMode.light,
                  child: Text(l10n.themeLight),
                ),
              ],
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(themeMode: value),
              ),
            ),
            const _SettingsDivider(),
            _AccentSetting(
              value: prefs.accentValue,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(accentValue: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.compactDensity,
              subtitle: l10n.compactDensityDescription,
              value: prefs.compactUi,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(compactUi: value),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.behavior),
        _SettingsCard(
          children: [
            _SwitchSetting(
              title: l10n.closeToTray,
              subtitle: l10n.closeToTrayDescription,
              value: prefs.closeToTray,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(closeToTray: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.checkUpdatesOnStartup,
              subtitle: l10n.checkUpdatesOnStartupDescription,
              value: prefs.checkUpdatesOnStartup,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(checkUpdatesOnStartup: value),
              ),
            ),
            const _SettingsDivider(),
            _DropdownSetting<StartupDestination>(
              title: l10n.startupPage,
              value: prefs.startupDestination,
              values: [
                DropdownMenuItem(
                  value: StartupDestination.home,
                  child: Text(l10n.home),
                ),
                DropdownMenuItem(
                  value: StartupDestination.favorites,
                  child: Text(l10n.favorites),
                ),
                DropdownMenuItem(
                  value: StartupDestination.aggregate,
                  child: Text(l10n.aggregate),
                ),
              ],
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(startupDestination: value),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MediaSettings extends StatefulWidget {
  const _MediaSettings();

  @override
  State<_MediaSettings> createState() => _MediaSettingsState();
}

class _MediaSettingsState extends State<_MediaSettings> {
  TextEditingController? _recommendFilter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _recommendFilter ??= TextEditingController(
      text: context.read<AppState>().preferences.recommendFilter,
    );
  }

  @override
  void dispose() {
    _recommendFilter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final l10n = AppLocalizations.of(context);
    return _SettingsList(
      children: [
        _SectionTitle(l10n.enabledLibraries),
        Text(
          l10n.enabledLibrariesDescription,
          style: TextStyle(
            color: context.seal.textSecondary,
            fontSize: SealType.label,
          ),
        ),
        const SizedBox(height: 9),
        _SettingsCard(
          children: app.sessions.isEmpty
              ? [
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: Text(l10n.noServers),
                  ),
                ]
              : [
                  for (var index = 0; index < app.sessions.length; index++) ...[
                    _EnabledLibrariesSetting(
                      key: ValueKey(
                        'enabled-libraries:${app.sessions[index].profile.id}',
                      ),
                      serverId: app.sessions[index].profile.id,
                    ),
                    if (index < app.sessions.length - 1)
                      const _SettingsDivider(),
                  ],
                ],
        ),
        _SectionTitle(l10n.homeModules),
        _SettingsCard(
          children: [
            _SwitchSetting(
              title: l10n.showHero,
              subtitle: l10n.showHeroDescription,
              value: !prefs.hideHero,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(hideHero: !value),
              ),
            ),
            const _SettingsDivider(),
            // Reference: 每日推荐过滤 — one rating / genre per line.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SettingLabels(
                    title: l10n.recommendFilter,
                    subtitle: l10n.recommendFilterDescription,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('recommend-filter'),
                    controller: _recommendFilter,
                    minLines: 2,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'R\nHorror',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: const ValueKey('recommend-filter-save'),
                      onPressed: () => app.updatePreferences(
                        prefs.copyWith(
                          recommendFilter: _recommendFilter!.text,
                        ),
                      ),
                      child: Text(l10n.save),
                    ),
                  ),
                ],
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.continueWatching,
              value: !prefs.hideContinueWatching,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(hideContinueWatching: !value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.libraries,
              value: !prefs.hideLibraries,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(hideLibraries: !value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.showLastPlayedDate,
              subtitle: l10n.showLastPlayedDateDescription,
              value: prefs.showLastPlayedDate,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(showLastPlayedDate: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.posterRatings,
              value: prefs.showPosterRatings,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(showPosterRatings: value),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.artworkAndCache),
        _SettingsCard(
          children: [
            _DropdownSetting<ImageQualityPreset>(
              title: l10n.imageQuality,
              value: prefs.imageQuality,
              values: [
                DropdownMenuItem(
                  value: ImageQualityPreset.low,
                  child: Text(l10n.low),
                ),
                DropdownMenuItem(
                  value: ImageQualityPreset.medium,
                  child: Text(l10n.medium),
                ),
                DropdownMenuItem(
                  value: ImageQualityPreset.high,
                  child: Text(l10n.high),
                ),
                DropdownMenuItem(
                  value: ImageQualityPreset.original,
                  child: Text(l10n.original),
                ),
              ],
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(imageQuality: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.dataCache,
              subtitle: l10n.offlineCacheDescription,
              value: prefs.dataCacheEnabled,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(dataCacheEnabled: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.imageCache,
              value: prefs.imageCacheEnabled,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(imageCacheEnabled: value),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.cacheRetention,
              valueLabel: '${prefs.dataCacheDays} ${l10n.days}',
              value: prefs.dataCacheDays.toDouble(),
              min: 1,
              max: 90,
              divisions: 89,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(
                  dataCacheDays: value.round(),
                  imageCacheDays: value.round(),
                ),
              ),
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              title: l10n.clearCache,
              subtitle: l10n.clearCacheDescription,
              buttonLabel: l10n.clearCache,
              onPressed: () async {
                await Future.wait([
                  app.clearDataCache(),
                  app.clearImageCache(),
                ]);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.cacheCleared)),
                  );
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _EnabledLibrariesSetting extends StatefulWidget {
  const _EnabledLibrariesSetting({super.key, required this.serverId});

  final String serverId;

  @override
  State<_EnabledLibrariesSetting> createState() =>
      _EnabledLibrariesSettingState();
}

class _EnabledLibrariesSettingState extends State<_EnabledLibrariesSetting> {
  late Future<List<BaseItem>> _libraries = _load();

  Future<List<BaseItem>> _load() async {
    final app = context.read<AppState>();
    final result = await app.loadServerItems(
      widget.serverId,
      cacheNamespace: 'settings|libraries',
      loader: (client) async => ItemsResult(items: await client.getUserViews()),
    );
    if (result.items.isEmpty && result.hasPartialFailure) {
      throw StateError('server unavailable');
    }
    return result.items.map((item) => item.item).toList();
  }

  void _retry() => setState(() {
        _libraries = _load();
      });

  Future<void> _toggle(BaseItem library, bool enabled) async {
    final app = context.read<AppState>();
    final session = app.sessionFor(widget.serverId);
    if (session == null) return;
    final libraries = await _libraries;
    if (!mounted) return;
    final allIds = libraries.map((item) => item.id).toSet();
    final selected = session.profile.enabledLibraryIds.isEmpty
        ? allIds.toSet()
        : session.profile.enabledLibraryIds.where(allIds.contains).toSet();
    if (enabled) {
      selected.add(library.id);
    } else {
      if (selected.length <= 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).selectAtLeastOneLibrary,
            ),
          ),
        );
        return;
      }
      selected.remove(library.id);
    }
    final normalized = selected.length == allIds.length
        ? <String>[]
        : (selected.toList()..sort());
    await app.updateProfile(
      session.profile.copyWith(enabledLibraryIds: normalized),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final l10n = AppLocalizations.of(context);
    final session = app.sessionFor(widget.serverId);
    if (session == null) return const SizedBox.shrink();
    if (session.client == null) {
      return ListTile(
        leading: const Icon(Icons.cloud_off_outlined),
        title: Text(session.profile.displayName),
        subtitle: Text(l10n.reauthRequired),
      );
    }
    return FutureBuilder<List<BaseItem>>(
      future: _libraries,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return ListTile(
            leading: const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            title: Text(session.profile.displayName),
            subtitle: Text(l10n.loading),
          );
        }
        if (snapshot.hasError) {
          return ListTile(
            leading: const Icon(Icons.cloud_off_outlined),
            title: Text(session.profile.displayName),
            subtitle: Text(l10n.loadingFailed),
            trailing: IconButton(
              tooltip: l10n.retry,
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
            ),
          );
        }
        final libraries = snapshot.data ?? const [];
        if (libraries.isEmpty) {
          return ListTile(
            leading: const Icon(Icons.video_library_outlined),
            title: Text(session.profile.displayName),
            subtitle: Text(l10n.noLibraries),
          );
        }
        final selectedIds = session.profile.enabledLibraryIds;
        return ExpansionTile(
          leading: const Icon(Icons.video_library_outlined),
          title: Text(session.profile.displayName),
          subtitle: Text(
            selectedIds.isEmpty
                ? l10n.allLibrariesEnabled
                : l10n.enabledLibraryCount(selectedIds.length),
          ),
          children: [
            for (final library in libraries)
              CheckboxListTile(
                value: selectedIds.isEmpty || selectedIds.contains(library.id),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(library.name),
                subtitle: library.collectionType == null
                    ? null
                    : Text(library.collectionType!),
                onChanged: (value) => _toggle(library, value ?? false),
              ),
          ],
        );
      },
    );
  }
}

class _PlayerSettings extends StatefulWidget {
  const _PlayerSettings();

  @override
  State<_PlayerSettings> createState() => _PlayerSettingsState();
}

class _PlayerSettingsState extends State<_PlayerSettings> {
  TextEditingController? _audioLanguage;
  TextEditingController? _subtitleLanguage;
  TextEditingController? _secondaryLanguage;
  TextEditingController? _versions;
  TextEditingController? _extraOptions;
  TextEditingController? _subtitleFont;
  TextEditingController? _subtitleColor;
  TextEditingController? _subtitleBorderColor;
  TextEditingController? _subtitleShadowColor;

  // Search + collapsible group state (P2-7). Group 0 ("播放与渲染") is the
  // only one expanded on first open; the other three keep their headers
  // visible and expand on demand.
  final TextEditingController _searchController = TextEditingController();
  final List<GlobalKey> _sectionKeys =
      List<GlobalKey>.generate(9, (_) => GlobalKey());
  final Set<int> _expandedGroups = {0};
  Timer? _searchDebounce;
  String _query = '';
  bool _showAll = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = context.read<AppState>().preferences.player;
    _audioLanguage ??=
        TextEditingController(text: player.preferredAudioLanguage);
    _subtitleLanguage ??=
        TextEditingController(text: player.preferredSubtitleLanguage);
    _secondaryLanguage ??= TextEditingController(
      text: player.preferredSecondarySubtitleLanguage,
    );
    _versions ??= TextEditingController(text: player.preferredVersions);
    _extraOptions ??= TextEditingController(text: player.extraMpvOptions);
    _subtitleFont ??= TextEditingController(text: player.subtitleStyle.font);
    _subtitleColor ??= TextEditingController(text: player.subtitleStyle.color);
    _subtitleBorderColor ??=
        TextEditingController(text: player.subtitleStyle.borderColor);
    _subtitleShadowColor ??=
        TextEditingController(text: player.subtitleStyle.shadowColor);
  }

  @override
  void didUpdateWidget(covariant _PlayerSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncStyleControllers();
  }

  /// The player can rewrite the subtitle style during playback; keep the text
  /// fields in step when that lands while this page is open.
  void _syncStyleControllers() {
    final style = context.read<AppState>().preferences.player.subtitleStyle;
    void sync(TextEditingController? c, String value) {
      if (c != null && c.text != value && !c.selection.isValid) c.text = value;
    }

    sync(_subtitleFont, style.font);
    sync(_subtitleColor, style.color);
    sync(_subtitleBorderColor, style.borderColor);
    sync(_subtitleShadowColor, style.shadowColor);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _audioLanguage?.dispose();
    _subtitleLanguage?.dispose();
    _secondaryLanguage?.dispose();
    _versions?.dispose();
    _extraOptions?.dispose();
    _subtitleFont?.dispose();
    _subtitleColor?.dispose();
    _subtitleBorderColor?.dispose();
    _subtitleShadowColor?.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _query = '');
  }

  void _toggleGroup(int g) {
    setState(() {
      _showAll = false;
      if (_expandedGroups.contains(g)) {
        _expandedGroups.remove(g);
      } else {
        _expandedGroups.add(g);
      }
    });
  }

  void _toggleShowAll() => setState(() => _showAll = !_showAll);

  /// Anchor: reveal the section's group and scroll its heading into view.
  void _jumpToSection(int section, int group) {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _showAll = false;
      _expandedGroups.add(group);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _sectionKeys[section].currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Widget _buildSearchBar(AppLocalizations l10n) => Padding(
        padding: const EdgeInsets.fromLTRB(2, SealSpace.md, 2, SealSpace.sm),
        child: TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            hintText: l10n.settingsSearchHint,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.cancel,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: _clearSearch,
                  ),
          ),
        ),
      );

  Widget _buildAnchorBar(
    AppLocalizations l10n,
    List<String> sectionTitles,
    List<List<int>> groupRanges,
  ) {
    int groupOf(int i) =>
        groupRanges.indexWhere((range) => range.contains(i));
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, SealSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < sectionTitles.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: SealSpace.sm),
                      child: ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          sectionTitles[i],
                          style: const TextStyle(fontSize: SealType.label),
                        ),
                        onPressed: () => _jumpToSection(i, groupOf(i)),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: SealSpace.sm),
          // No Tooltip here: the button already shows this exact label.
          // Duplicating it caused a long single-line tooltip to overflow in
          // narrow overlays.
          OutlinedButton.icon(
            key: const ValueKey('show-all-settings'),
            onPressed: _toggleShowAll,
            icon: Icon(
              _showAll ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
              size: 16,
            ),
            label: Text(
              _showAll ? l10n.collapseSection : l10n.showAllSettings,
              style: const TextStyle(fontSize: SealType.label),
            ),
          ),
        ],
      ),
    );
  }

  static final _colorPattern = RegExp(r'^#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})$');

  String _color(TextEditingController controller, String fallback) {
    var text = controller.text.trim().toUpperCase();
    if (_colorPattern.hasMatch(text)) {
      if (text.length == 7) text = '#FF${text.substring(1)}';
      return text;
    }
    controller.text = fallback;
    return fallback;
  }

  Future<void> _saveStyleText(PlayerPreferences player) {
    final style = player.subtitleStyle;
    return context.read<AppState>().updatePreferences(
          context.read<AppState>().preferences.copyWith(
                player: player.copyWith(
                  subtitleStyle: style.copyWith(
                    font: _subtitleFont!.text.trim(),
                    color: _color(_subtitleColor!, style.color),
                    borderColor:
                        _color(_subtitleBorderColor!, style.borderColor),
                    shadowColor:
                        _color(_subtitleShadowColor!, style.shadowColor),
                  ),
                ),
              ),
        );
  }

  Future<void> _saveText(PlayerPreferences player) =>
      context.read<AppState>().updatePreferences(
            context.read<AppState>().preferences.copyWith(
                  player: player.copyWith(
                    preferredAudioLanguage: _audioLanguage!.text.trim(),
                    preferredSubtitleLanguage: _subtitleLanguage!.text.trim(),
                    preferredSecondarySubtitleLanguage:
                        _secondaryLanguage!.text.trim(),
                    preferredVersions: _versions!.text.trim(),
                    extraMpvOptions: _extraOptions!.text,
                  ),
                ),
          );

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final player = prefs.player;
    final l10n = AppLocalizations.of(context);
    Future<void> update(PlayerPreferences next) =>
        app.updatePreferences(prefs.copyWith(player: next));
    final style = player.subtitleStyle;
    Future<void> updateStyle(SubtitleStyle next) =>
        update(player.copyWith(subtitleStyle: next));

    // Nine sub-sections, grouped into four collapsible clusters so the page
    // no longer opens as one ~630-line wall of settings. Every sub-section
    // widget below is kept verbatim; only the surrounding container changes.
    final sectionTitles = <String>[
      l10n.playbackAndRendering,
      l10n.languageAndTracks,
      l10n.directLinkPlayback,
      l10n.audioSubtitleAndCache,
      l10n.subtitleStyle,
      l10n.externalPlayers,
      l10n.onlineSubtitles,
      l10n.customMpvConfig,
      l10n.advanced,
    ];
    // Consecutive ranges in the original order, so no setting is moved.
    const groupRanges = <List<int>>[
      [0, 1, 2], // 播放与渲染 (default expanded)
      [3, 4], // 字幕与弹幕
      [5, 6], // 常规
      [7, 8], // 高级
    ];
    final groupTitles = <String>[
      l10n.settingsGroupPlayback,
      l10n.settingsGroupSubtitles,
      l10n.settingsGroupGeneral,
      l10n.settingsGroupAdvanced,
    ];
    final query = _query.trim().toLowerCase();
    bool groupMatches(int g) {
      if (query.isEmpty) return true;
      if (groupTitles[g].toLowerCase().contains(query)) return true;
      return groupRanges[g]
          .any((i) => sectionTitles[i].toLowerCase().contains(query));
    }

    bool groupExpanded(int g) =>
        _showAll || query.isNotEmpty || _expandedGroups.contains(g);

    final allWidgets = <Widget>[
        _SectionTitle(l10n.playbackAndRendering),
        _SettingsCard(
          children: [
            _DropdownSetting<HardwareDecodeMode>(
              title: l10n.hardwareDecode,
              subtitle: l10n.hardwareDecodeDescription,
              value: player.hardwareDecode,
              values: [
                const DropdownMenuItem(
                  value: HardwareDecodeMode.autoSafe,
                  // mpv value kept verbatim; the setting's subtitle explains it.
                  child: Text('auto-safe'),
                ),
                const DropdownMenuItem(
                  value: HardwareDecodeMode.autoCopySafe,
                  // mpv value kept verbatim; the setting's subtitle explains it.
                  child: Text('auto-copy-safe'),
                ),
                const DropdownMenuItem(
                  value: HardwareDecodeMode.d3d11vaCopy,
                  // mpv value kept verbatim; the setting's subtitle explains it.
                  child: Text('d3d11va-copy'),
                ),
                DropdownMenuItem(
                  value: HardwareDecodeMode.off,
                  child: Text(l10n.off),
                ),
              ],
              onChanged: (value) => update(
                player.copyWith(hardwareDecode: value),
              ),
            ),
            const _SettingsDivider(),
            _DropdownSetting<RendererPreset>(
              title: l10n.renderQuality,
              value: player.rendererPreset,
              values: [
                DropdownMenuItem(
                  value: RendererPreset.balanced,
                  child: Text(l10n.balanced),
                ),
                DropdownMenuItem(
                  value: RendererPreset.quality,
                  child: Text(l10n.quality),
                ),
                DropdownMenuItem(
                  value: RendererPreset.compatibility,
                  child: Text(l10n.compatibility),
                ),
              ],
              onChanged: (value) => update(
                player.copyWith(rendererPreset: value),
              ),
            ),
            const _SettingsDivider(),
            _DropdownSetting<DisplayPriority>(
              title: l10n.displayPriority,
              subtitle: l10n.displayPriorityDescription,
              value: player.displayPriority,
              values: [
                DropdownMenuItem(
                  value: DisplayPriority.auto,
                  child: Text(l10n.displayPriorityAuto),
                ),
                DropdownMenuItem(
                  value: DisplayPriority.dolbyVision,
                  child: Text(l10n.displayPriorityDolbyVision),
                ),
                DropdownMenuItem(
                  value: DisplayPriority.hdr,
                  child: Text(l10n.displayPriorityHdr),
                ),
                DropdownMenuItem(
                  value: DisplayPriority.sdr,
                  child: Text(l10n.displayPrioritySdr),
                ),
              ],
              onChanged: (value) => update(
                player.copyWith(displayPriority: value),
              ),
            ),
            const _SettingsDivider(),
            _DropdownSetting<HdrPassthrough>(
              title: l10n.hdrPassthrough,
              subtitle: l10n.hdrPassthroughDescription,
              value: player.hdrPassthrough,
              values: [
                DropdownMenuItem(
                  value: HdrPassthrough.auto,
                  child: Text(l10n.hdrPassthroughAuto),
                ),
                DropdownMenuItem(
                  value: HdrPassthrough.on,
                  child: Text(l10n.on),
                ),
                DropdownMenuItem(
                  value: HdrPassthrough.off,
                  child: Text(l10n.off),
                ),
              ],
              onChanged: (value) => update(
                player.copyWith(hdrPassthrough: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.doviSoftwareDecode,
              subtitle: l10n.doviSoftwareDecodeDescription,
              value: player.doviSoftwareDecode,
              onChanged: (value) => update(
                player.copyWith(doviSoftwareDecode: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.startFullscreen,
              value: player.startFullscreen,
              onChanged: (value) => update(
                player.copyWith(startFullscreen: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.hideShellDuringPlayback,
              value: player.hideShellDuringPlayback,
              onChanged: (value) => update(
                player.copyWith(hideShellDuringPlayback: value),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.languageAndTracks),
        _SettingsCard(
          children: [
            _TextSetting(
              title: l10n.preferredAudioLanguage,
              subtitle: l10n.languageCodeHint,
              controller: _audioLanguage!,
              onSubmitted: (_) => _saveText(player),
            ),
            const _SettingsDivider(),
            _TextSetting(
              title: l10n.primarySubtitleLanguage,
              subtitle: l10n.languageCodeHint,
              controller: _subtitleLanguage!,
              onSubmitted: (_) => _saveText(player),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.secondarySubtitles,
              value: player.secondarySubtitles,
              onChanged: (value) => update(
                player.copyWith(secondarySubtitles: value),
              ),
            ),
            if (player.secondarySubtitles) ...[
              const _SettingsDivider(),
              _TextSetting(
                title: l10n.secondarySubtitleLanguage,
                subtitle: l10n.languageCodeHint,
                controller: _secondaryLanguage!,
                onSubmitted: (_) => _saveText(player),
              ),
            ],
            const _SettingsDivider(),
            _TextSetting(
              title: l10n.versionPreference,
              subtitle: l10n.versionPreferenceDescription,
              controller: _versions!,
              onSubmitted: (_) => _saveText(player),
            ),
            const _SettingsDivider(),
            _DropdownSetting<IntroSkipMode>(
              title: l10n.introSkipMode,
              subtitle: l10n.introSkipModeDescription,
              value: player.introSkipMode,
              values: [
                DropdownMenuItem(
                  value: IntroSkipMode.off,
                  child: Text(l10n.introSkipOff),
                ),
                DropdownMenuItem(
                  value: IntroSkipMode.showButton,
                  child: Text(l10n.introSkipShowButton),
                ),
                DropdownMenuItem(
                  value: IntroSkipMode.autoSkip,
                  child: Text(l10n.introSkipAuto),
                ),
              ],
              onChanged: (value) => update(
                player.copyWith(introSkipMode: value),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.directLinkPlayback),
        _SettingsCard(
          children: [
            _SwitchSetting(
              key: const ValueKey('strm-direct-link'),
              title: l10n.strmDirectLinkPlay,
              subtitle: l10n.strmDirectLinkPlayDescription,
              value: player.strmDirectLinkPlay,
              onChanged: (value) => update(
                player.copyWith(strmDirectLinkPlay: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              key: const ValueKey('tv-channel-direct-link'),
              title: l10n.tvChannelDirectLinkPlay,
              subtitle: l10n.tvChannelDirectLinkPlayDescription,
              value: player.tvChannelDirectLinkPlay,
              onChanged: (value) => update(
                player.copyWith(tvChannelDirectLinkPlay: value),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.audioSubtitleAndCache),
        _SettingsCard(
          children: [
            _SliderSetting(
              title: l10n.cacheSize,
              valueLabel: '${player.cacheMegabytes} MB',
              value: player.cacheMegabytes.toDouble(),
              min: 0,
              max: 1024,
              divisions: 64,
              onChanged: (value) => update(
                player.copyWith(cacheMegabytes: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.cacheDuration,
              valueLabel: '${player.cacheSeconds} s',
              value: player.cacheSeconds.toDouble(),
              min: 0,
              max: 180,
              divisions: 36,
              onChanged: (value) => update(
                player.copyWith(cacheSeconds: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              key: const ValueKey('disk-cache'),
              title: l10n.diskCache,
              subtitle: l10n.diskCacheDescription,
              value: player.diskCacheEnabled,
              onChanged: (value) => update(
                player.copyWith(diskCacheEnabled: value),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.maxDiskCacheSize,
              valueLabel: '${player.diskCacheMegabytes} MB',
              value: player.diskCacheMegabytes.toDouble(),
              min: 64,
              max: 8192,
              divisions: 127,
              onChanged: (value) => update(
                player.copyWith(diskCacheMegabytes: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              title: l10n.clearDiskCache,
              subtitle: l10n.clearDiskCacheDescription,
              buttonLabel: l10n.clearDiskCache,
              onPressed: () async {
                await PlaybackCache.clear();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.diskCacheCleared)),
                  );
                }
              },
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.forceStereo,
              value: player.forceStereo,
              onChanged: (value) => update(
                player.copyWith(forceStereo: value),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.stretchImageSubtitles,
              value: player.stretchImageSubtitles,
              onChanged: (value) => update(
                player.copyWith(stretchImageSubtitles: value),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.subtitleSize,
              valueLabel: '${player.subtitleFontSize}',
              value: player.subtitleFontSize.toDouble(),
              min: 20,
              max: 80,
              divisions: 30,
              onChanged: (value) => update(
                player.copyWith(subtitleFontSize: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.subtitleBorder,
              valueLabel: '${player.subtitleBorderSize}',
              value: player.subtitleBorderSize.toDouble(),
              min: 0,
              max: 8,
              divisions: 8,
              onChanged: (value) => update(
                player.copyWith(subtitleBorderSize: value.round()),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.subtitleStyle),
        _SettingsCard(
          children: [
            _TextSetting(
              title: l10n.subtitleFont,
              subtitle: l10n.subtitleFontHint,
              controller: _subtitleFont!,
              onSubmitted: (_) => _saveStyleText(player),
            ),
            const _SettingsDivider(),
            const _ImportedFontsSetting(),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.subtitlePosition,
              valueLabel: '${style.position}',
              value: style.position.toDouble(),
              min: 0,
              max: 150,
              divisions: 150,
              onChanged: (value) => updateStyle(
                style.copyWith(position: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.subtitleShadowOffset,
              valueLabel: '${style.shadowOffset}',
              value: style.shadowOffset.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              onChanged: (value) => updateStyle(
                style.copyWith(shadowOffset: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.subtitleScale,
              valueLabel: '${style.scale.toStringAsFixed(1)}x',
              value: style.scale,
              min: 0.1,
              max: 3.0,
              divisions: 29,
              onChanged: (value) => updateStyle(
                style.copyWith(scale: (value * 10).round() / 10),
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              title: l10n.subtitleBold,
              value: style.bold,
              onChanged: (value) => updateStyle(style.copyWith(bold: value)),
            ),
            const _SettingsDivider(),
            _DropdownSetting<String>(
              title: l10n.subtitleAssOverride,
              subtitle: l10n.subtitleAssOverrideDescription,
              value: style.assOverride,
              values: _assOverrideItems(l10n),
              onChanged: (value) => updateStyle(
                style.copyWith(assOverride: value),
              ),
            ),
            const _SettingsDivider(),
            _TextSetting(
              title: l10n.subtitleColor,
              subtitle: l10n.colorHint,
              controller: _subtitleColor!,
              onSubmitted: (_) => _saveStyleText(player),
            ),
            const _SettingsDivider(),
            _TextSetting(
              title: l10n.subtitleBorderColor,
              subtitle: l10n.colorHint,
              controller: _subtitleBorderColor!,
              onSubmitted: (_) => _saveStyleText(player),
            ),
            const _SettingsDivider(),
            _TextSetting(
              title: l10n.subtitleShadowColor,
              subtitle: l10n.colorHint,
              controller: _subtitleShadowColor!,
              onSubmitted: (_) => _saveStyleText(player),
            ),
            if (player.secondarySubtitles) ...[
              const _SettingsDivider(),
              _SliderSetting(
                title: l10n.secondarySubtitlePosition,
                valueLabel: '${style.secondaryPosition}',
                value: style.secondaryPosition.toDouble(),
                min: 0,
                max: 150,
                divisions: 150,
                onChanged: (value) => updateStyle(
                  style.copyWith(secondaryPosition: value.round()),
                ),
              ),
              const _SettingsDivider(),
              _DropdownSetting<String>(
                title: l10n.secondarySubtitleAssOverride,
                value: style.secondaryAssOverride,
                values: _assOverrideItems(l10n),
                onChanged: (value) => updateStyle(
                  style.copyWith(secondaryAssOverride: value),
                ),
              ),
            ],
          ],
        ),
        _SectionTitle(l10n.externalPlayers),
        const _SettingsCard(children: [_ExternalPlayersSetting()]),
        _SectionTitle(l10n.onlineSubtitles),
        const _SettingsCard(children: [_OnlineSubtitleSetting()]),
        _SectionTitle(l10n.customMpvConfig),
        const _SettingsCard(children: [_MpvConfigSetting()]),
        _SectionTitle(l10n.advanced),
        _SettingsCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.customMpvOptions,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    l10n.customMpvOptionsDescription,
                    style: TextStyle(
                      color: context.seal.textSecondary,
                      fontSize: SealType.label,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _extraOptions,
                    minLines: 4,
                    maxLines: 8,
                    style: const TextStyle(
                      fontFamily: 'Cascadia Mono',
                      fontSize: SealType.label,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'deband=yes\nvideo-sync=display-resample',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.acceptedOptions(
                            parseSafeMpvOptions(_extraOptions!.text).length,
                          ),
                          style: TextStyle(
                            color: context.seal.textFaint,
                            fontSize: SealType.caption,
                          ),
                        ),
                      ),
                      FilledButton(
                        onPressed: () async {
                          await _saveText(player);
                          if (mounted) setState(() {});
                        },
                        child: Text(l10n.save),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
    ];

    return _SettingsList(
      children: [
        _buildSearchBar(l10n),
        _buildAnchorBar(l10n, sectionTitles, groupRanges),
        for (var g = 0; g < groupRanges.length; g++)
          if (groupMatches(g))
            _CollapsibleSettingsGroup(
              key: ValueKey('player-group-$g'),
              title: groupTitles[g],
              sectionCount: groupRanges[g].length,
              expanded: groupExpanded(g),
              expandLabel: l10n.expandSection,
              collapseLabel: l10n.collapseSection,
              onToggle: () => _toggleGroup(g),
              children: [
                for (var i = groupRanges[g].first;
                    i <= groupRanges[g].last;
                    i++) ...[
                  KeyedSubtree(
                    key: _sectionKeys[i],
                    child: allWidgets[i * 2],
                  ),
                  allWidgets[i * 2 + 1],
                ],
              ],
            ),
      ],
    );
  }
}

List<DropdownMenuItem<String>> _assOverrideItems(AppLocalizations l10n) => [
      DropdownMenuItem(value: 'no', child: Text(l10n.assOverrideNo)),
      DropdownMenuItem(value: 'yes', child: Text(l10n.assOverrideYes)),
      DropdownMenuItem(value: 'scale', child: Text(l10n.assOverrideScale)),
      DropdownMenuItem(value: 'force', child: Text(l10n.assOverrideForce)),
      DropdownMenuItem(value: 'strip', child: Text(l10n.assOverrideStrip)),
    ];

/// A collapsible cluster of settings sections. The header is always visible;
/// the body expands/collapses with a short easeOutCubic animation.
class _CollapsibleSettingsGroup extends StatelessWidget {
  const _CollapsibleSettingsGroup({
    super.key,
    required this.title,
    required this.sectionCount,
    required this.expanded,
    required this.expandLabel,
    required this.collapseLabel,
    required this.onToggle,
    required this.children,
  });

  final String title;
  final int sectionCount;
  final bool expanded;
  final String expandLabel;
  final String collapseLabel;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final seal = context.seal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, SealSpace.lg, 2, SealSpace.sm),
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(SealRadius.control),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SealSpace.sm,
                vertical: SealSpace.sm,
              ),
              child: Row(
                children: [
                  // Non-colour cue for the expanded state.
                  Container(
                    width: 3,
                    height: 20,
                    decoration: BoxDecoration(
                      color: expanded ? seal.accent : seal.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: SealSpace.md),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: seal.textPrimary,
                        fontSize: SealType.appBar,
                        fontWeight: SealType.bold,
                      ),
                    ),
                  ),
                  Text(
                    '$sectionCount',
                    style: TextStyle(
                      color: seal.textFaint,
                      fontSize: SealType.caption,
                    ),
                  ),
                  const SizedBox(width: SealSpace.sm),
                  Tooltip(
                    message: expanded ? collapseLabel : expandLabel,
                    child: Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: seal.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: SealSpace.sm),
      ],
    );
  }
}

class _InteractionSettings extends StatelessWidget {
  const _InteractionSettings();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final player = prefs.player;
    final l10n = AppLocalizations.of(context);
    Future<void> update(PlayerPreferences next) =>
        app.updatePreferences(prefs.copyWith(player: next));
    return _SettingsList(
      children: [
        _SectionTitle(l10n.seekControls),
        _SettingsCard(
          children: [
            _SliderSetting(
              title: l10n.seekForward,
              valueLabel: '${player.seekForwardSeconds} s',
              value: player.seekForwardSeconds.toDouble(),
              min: 5,
              max: 60,
              divisions: 11,
              onChanged: (value) => update(
                player.copyWith(seekForwardSeconds: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.seekBackward,
              valueLabel: '${player.seekBackwardSeconds} s',
              value: player.seekBackwardSeconds.toDouble(),
              min: 5,
              max: 60,
              divisions: 11,
              onChanged: (value) => update(
                player.copyWith(seekBackwardSeconds: value.round()),
              ),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              title: l10n.holdSpeed,
              subtitle: l10n.holdSpeedDescription,
              valueLabel: '${player.holdSpeed.toStringAsFixed(1)}×',
              value: player.holdSpeed,
              min: 1.5,
              max: 4,
              divisions: 10,
              onChanged: (value) => update(
                player.copyWith(holdSpeed: value),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NetworkSettings extends StatefulWidget {
  const _NetworkSettings();

  @override
  State<_NetworkSettings> createState() => _NetworkSettingsState();
}

class _NetworkSettingsState extends State<_NetworkSettings> {
  TextEditingController? _proxy;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _proxy ??= TextEditingController(
      text: context.read<AppState>().preferences.network.httpProxy,
    );
  }

  @override
  void dispose() {
    _proxy?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final network = prefs.network;
    final l10n = AppLocalizations.of(context);
    return _SettingsList(
      children: [
        _SectionTitle(l10n.proxy),
        _SettingsCard(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.httpProxy,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 5),
                  Text(
                    l10n.httpProxyDescription,
                    style: TextStyle(
                        color: context.seal.textSecondary, fontSize: SealType.label),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _proxy,
                          decoration: const InputDecoration(
                            hintText: 'http://127.0.0.1:7890',
                          ),
                          onSubmitted: (_) => _saveProxy(app, prefs),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: () => _saveProxy(app, prefs),
                        child: Text(l10n.save),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const _SettingsDivider(),
            _SwitchSetting(
              key: const ValueKey('http2'),
              title: l10n.useHttp2,
              subtitle: l10n.useHttp2Description,
              value: network.http2Enabled,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(
                  network: network.copyWith(http2Enabled: value),
                ),
              ),
            ),
          ],
        ),
        _SectionTitle(l10n.security),
        _SettingsCard(
          children: [
            _SwitchSetting(
              title: l10n.ignoreCertificate,
              subtitle: l10n.ignoreCertificateWarning,
              value: network.ignoreCertificateErrors,
              danger: true,
              onChanged: (value) async {
                if (value) {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: Text(l10n.securityWarning),
                      content: Text(l10n.ignoreCertificateConfirm),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(l10n.cancel),
                        ),
                        FilledButton.tonal(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(l10n.continueAction),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                }
                await app.updatePreferences(
                  prefs.copyWith(
                    network: network.copyWith(ignoreCertificateErrors: value),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _saveProxy(AppState app, AppPreferences prefs) async {
    var proxy = _proxy!.text.trim();
    if (proxy.isNotEmpty && !proxy.contains('://')) proxy = 'http://$proxy';
    if (proxy.isNotEmpty) {
      final uri = Uri.tryParse(proxy);
      if (uri == null || uri.scheme != 'http' || uri.host.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(AppLocalizations.of(context).invalidHttpProxy)),
          );
        }
        return;
      }
    }
    _proxy!.text = proxy;
    await app.updatePreferences(
      prefs.copyWith(network: prefs.network.copyWith(httpProxy: proxy)),
    );
  }
}

/// File dialogs behind the local backup / restore buttons; swapped out by
/// widget tests, which cannot drive the native picker.
class BackupFileDialogs {
  BackupFileDialogs();

  static BackupFileDialogs instance = BackupFileDialogs();

  Future<String?> pickSavePath(String fileName, String title) =>
      FilePicker.saveFile(
        dialogTitle: title,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );

  Future<String?> pickOpenPath(String title) async {
    final result = await FilePicker.pickFiles(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    return result?.files.single.path;
  }
}

/// Reference: 备份与还原 — local / WebDAV backup of all servers (with
/// credentials) and optionally the local settings.
class _BackupSettings extends StatefulWidget {
  const _BackupSettings();

  @override
  State<_BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends State<_BackupSettings> {
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final webDav = prefs.backupWebDav;
    final busy = _working || app.busy;
    return _SettingsList(
      children: [
        _SectionTitle(l10n.backupAndRestore),
        _SettingsCard(
          children: [
            _SwitchSetting(
              key: const ValueKey('backup-settings'),
              title: l10n.backupSettings,
              subtitle: l10n.backupSettingsDescription,
              value: prefs.backupSettings,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(backupSettings: value),
              ),
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              key: const ValueKey('backup-local'),
              title: l10n.backupToLocal,
              subtitle: l10n.backupToLocalDescription,
              buttonLabel: l10n.backup,
              onPressed: busy ? null : _backupToLocal,
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              key: const ValueKey('restore-local'),
              title: l10n.restoreFromLocal,
              subtitle: l10n.restoreFromLocalDescription,
              buttonLabel: l10n.restore,
              onPressed: busy ? null : _restoreFromLocal,
            ),
          ],
        ),
        const _SectionTitle('WebDAV'),
        _SettingsCard(
          children: [
            _ButtonSetting(
              key: const ValueKey('webdav-config'),
              title: l10n.webDavConfig,
              subtitle: webDav.isConfigured
                  ? '${webDav.serverAddress}  ·  ${webDav.filePath}'
                  : l10n.webDavConfigDescription,
              buttonLabel: l10n.edit,
              onPressed: busy ? null : _editWebDav,
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              key: const ValueKey('backup-webdav'),
              title: l10n.backupToWebDav,
              subtitle: '${l10n.backupToWebDavDescription}\n'
                  '${l10n.backupToWebDavWarning}',
              buttonLabel: l10n.backup,
              onPressed: busy || !webDav.isConfigured ? null : _backupToWebDav,
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              key: const ValueKey('restore-webdav'),
              title: l10n.restoreFromWebDav,
              subtitle: l10n.restoreFromWebDavDescription,
              buttonLabel: l10n.restore,
              onPressed:
                  busy || !webDav.isConfigured ? null : _restoreFromWebDav,
            ),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          l10n.backupPrivacyNote,
          style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
        ),
      ],
    );
  }

  Future<void> _backupToLocal() async {
    final l10n = AppLocalizations.of(context);
    final path = await BackupFileDialogs.instance.pickSavePath(
      AppBackup.fileNameFor(DateTime.now()),
      l10n.backupToLocal,
    );
    if (path == null) return;
    await _run(() => context.read<AppState>().backupToFile(path),
        success: l10n.backupSuccess, failure: l10n.backupFailed);
  }

  Future<void> _restoreFromLocal() async {
    final l10n = AppLocalizations.of(context);
    if (!await _confirmRestore()) return;
    if (!mounted) return;
    final path =
        await BackupFileDialogs.instance.pickOpenPath(l10n.restoreFromLocal);
    if (path == null || !mounted) return;
    await _run(() => context.read<AppState>().restoreFromFile(path),
        success: l10n.restoreSuccess, failure: l10n.restoreFailed);
  }

  Future<void> _backupToWebDav() async {
    final l10n = AppLocalizations.of(context);
    await _run(() => context.read<AppState>().backupToWebDav(),
        success: l10n.backupSuccess, failure: l10n.backupFailed);
  }

  Future<void> _restoreFromWebDav() async {
    final l10n = AppLocalizations.of(context);
    if (!await _confirmRestore()) return;
    if (!mounted) return;
    await _run(() => context.read<AppState>().restoreFromWebDav(),
        success: l10n.restoreSuccess, failure: l10n.restoreFailed);
  }

  /// Reference: 还原将覆盖当前已存在的服务器.
  Future<bool> _confirmRestore() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.restore),
        content: Text(l10n.restoreWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton.tonal(
            key: const ValueKey('restore-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.continueAction),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _run(
    Future<void> Function() action, {
    required String success,
    required String failure,
  }) async {
    setState(() => _working = true);
    String message;
    try {
      await action();
      message = success;
    } catch (error) {
      message = '$failure: ${_describe(error)}';
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  String _describe(Object error) => switch (error) {
        FormatException(:final message) => message,
        WebDavException(:final message) => message,
        FileSystemException(:final message) => message,
        _ => error.toString(),
      };

  Future<void> _editWebDav() async {
    final app = context.read<AppState>();
    final config = await showDialog<WebDavBackupConfig>(
      context: context,
      builder: (_) =>
          _WebDavConfigDialog(initial: app.preferences.backupWebDav),
    );
    if (config == null) return;
    await app.updatePreferences(app.preferences.copyWith(backupWebDav: config));
  }
}

/// Reference: 修改WebDAV配置 — address, user, password, file path.
class _WebDavConfigDialog extends StatefulWidget {
  const _WebDavConfigDialog({required this.initial});

  final WebDavBackupConfig initial;

  @override
  State<_WebDavConfigDialog> createState() => _WebDavConfigDialogState();
}

class _WebDavConfigDialogState extends State<_WebDavConfigDialog> {
  late final _address =
      TextEditingController(text: widget.initial.serverAddress);
  late final _username = TextEditingController(text: widget.initial.username);
  late final _password = TextEditingController(text: widget.initial.password);
  late final _filePath = TextEditingController(text: widget.initial.filePath);
  WebDavConfigError? _error;

  @override
  void dispose() {
    _address.dispose();
    _username.dispose();
    _password.dispose();
    _filePath.dispose();
    super.dispose();
  }

  WebDavBackupConfig get _config => WebDavBackupConfig(
        serverAddress: _address.text.trim(),
        username: _username.text,
        password: _password.text,
        filePath: _filePath.text.trim(),
      );

  void _submit() {
    final error = _config.validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, _config);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = _error;
    return AlertDialog(
      title: Text(l10n.webDavConfig),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('webdav-address'),
              controller: _address,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.serverAddress,
                hintText: 'https://dav.example.com/dav',
                errorText: switch (error) {
                  WebDavConfigError.missingAddress => l10n.enterServerAddress,
                  WebDavConfigError.invalidAddress =>
                    l10n.serverAddressFormatError,
                  WebDavConfigError.insecureScheme => l10n.webDavHttpsRequired,
                  _ => null,
                },
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('webdav-username'),
              controller: _username,
              decoration: InputDecoration(labelText: l10n.username),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('webdav-password'),
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(labelText: l10n.password),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('webdav-path'),
              controller: _filePath,
              decoration: InputDecoration(
                labelText: l10n.webDavFilePath,
                hintText: WebDavBackupConfig.defaultFilePath,
                errorText: error == WebDavConfigError.missingFilePath
                    ? l10n.enterWebDavFilePath
                    : null,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('webdav-save'),
          onPressed: _submit,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _LogSettings extends StatefulWidget {
  const _LogSettings();

  @override
  State<_LogSettings> createState() => _LogSettingsState();
}

class _LogSettingsState extends State<_LogSettings> {
  late final Future<Directory> _directory = AppLogs.playerDirectory();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final app = context.watch<AppState>();
    final player = app.preferences.player;
    return _SettingsList(
      children: [
        _SectionTitle(l10n.logs),
        _SettingsCard(
          children: [
            _SwitchSetting(
              title: l10n.playerLogEnabled,
              subtitle: l10n.playerLogEnabledDescription,
              value: player.mpvLogEnabled,
              onChanged: (value) => app.updatePreferences(
                app.preferences.copyWith(
                  player: player.copyWith(mpvLogEnabled: value),
                ),
              ),
            ),
            FutureBuilder<Directory>(
              future: _directory,
              builder: (context, snapshot) => _ButtonSetting(
                title: l10n.logDirectory,
                subtitle: snapshot.data?.path ?? l10n.loading,
                buttonLabel: l10n.openFolder,
                onPressed: snapshot.data == null
                    ? null
                    : () => Process.start(
                          'explorer.exe',
                          [snapshot.data!.path],
                          mode: ProcessStartMode.detached,
                        ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Text(
          l10n.playerLogPrivacyNote,
          style: TextStyle(
            color: context.seal.textSecondary,
            fontSize: SealType.label,
          ),
        ),
        const SizedBox(height: SealSpace.sm),
        Text(
          l10n.diagnosticLogNote,
          style: TextStyle(
            color: context.seal.textSecondary,
            fontSize: SealType.label,
          ),
        ),
      ],
    );
  }
}

class _AboutSettings extends StatefulWidget {
  const _AboutSettings();

  @override
  State<_AboutSettings> createState() => _AboutSettingsState();
}

class _AboutSettingsState extends State<_AboutSettings> {
  late final Future<AppBuildInfo> _buildInfo = AppBuildInfo.load();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _SettingsList(
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 52),
            child: Column(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(Icons.play_arrow_rounded,
                      size: 52, color: context.seal.onAccent),
                ),
                const SizedBox(height: 18),
                const Text(
                  'SealPlayer',
                  style: TextStyle(fontSize: SealType.title, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                FutureBuilder<AppBuildInfo>(
                  future: _buildInfo,
                  builder: (context, snapshot) => Text(
                    snapshot.data?.displayLabel ?? 'v… · …',
                    key: const ValueKey('about-build-info'),
                    style: TextStyle(color: context.seal.textSecondary),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: 460,
                  child: Text(
                    l10n.aboutDescription,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: context.seal.textSecondary, height: 1.5),
                  ),
                ),
                const SizedBox(height: 24),
                const Wrap(
                  spacing: 10,
                  children: [
                    Chip(label: Text('Flutter')),
                    Chip(label: Text('Qt 6')),
                    Chip(label: Text('libmpv')),
                    Chip(label: Text('Emby API')),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 460,
                  child: Column(
                    children: [
                      Text(
                        l10n.aboutFontCredit,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: SealType.caption,
                          color: context.seal.textSecondary,
                        ),
                      ),
                      TextButton(
                        onPressed: () => launchUrl(
                          Uri.parse('https://hyperos.mi.com/font/zh/download/'),
                        ),
                        child: Text(
                          l10n.aboutFontLicenseLink,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                const _UpdateCheckRow(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// "Check for updates" with the outcome of the last check.
class _UpdateCheckRow extends StatelessWidget {
  const _UpdateCheckRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final app = context.watch<AppState>();
    final update = app.availableUpdate;
    final String status;
    if (app.updateCheckBusy) {
      status = l10n.checkingForUpdates;
    } else if (update != null) {
      status = l10n.updateAvailable('v${update.version}');
    } else if (app.updateChecked) {
      status = l10n.upToDate;
    } else {
      status = '';
    }
    return Column(
      children: [
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('about-check-updates'),
              onPressed: app.updateCheckBusy ? null : app.checkForUpdates,
              icon: const Icon(Icons.system_update_alt_rounded, size: 18),
              label: Text(l10n.checkForUpdates),
            ),
            if (update != null)
              FilledButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(update.url),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(l10n.viewRelease),
              ),
          ],
        ),
        if (status.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            status,
            key: const ValueKey('about-update-status'),
            style: TextStyle(
              color: update != null
                  ? Theme.of(context).colorScheme.primary
                  : context.seal.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

/// Font files copied into the app's fonts folder; the player loads them via
/// mpv `sub-fonts-dir`, so any of their family names works in the font field.
/// Reference: 外部播放器 — enable switch, executable location and the
/// system-proxy switch for external mpv.
class _ExternalPlayersSetting extends StatefulWidget {
  const _ExternalPlayersSetting();

  @override
  State<_ExternalPlayersSetting> createState() =>
      _ExternalPlayersSettingState();
}

class _ExternalPlayersSettingState extends State<_ExternalPlayersSetting> {
  TextEditingController? _mpvPath;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final external = context.read<AppState>().preferences.externalPlayers;
    _mpvPath ??= TextEditingController(text: external.mpvPath);
  }

  @override
  void dispose() {
    _mpvPath?.dispose();
    super.dispose();
  }

  Future<void> _update(
    ExternalPlayerPreferences Function(ExternalPlayerPreferences) change,
  ) async {
    final app = context.read<AppState>();
    final prefs = app.preferences;
    await app.updatePreferences(
      prefs.copyWith(externalPlayers: change(prefs.externalPlayers)),
    );
  }

  Future<void> _browse(TextEditingController controller,
      ValueChanged<String> apply, String title) async {
    final result = await FilePicker.pickFiles(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: const ['exe'],
    );
    final path = result?.paths.whereType<String>().firstOrNull;
    if (path == null) return;
    controller.text = path;
    apply(path);
  }

  Widget _pathRow({
    required Key key,
    required String title,
    required TextEditingController controller,
    required String browseTitle,
    required ValueChanged<String> onChanged,
  }) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Expanded(
            child: _SettingLabels(
              title: title,
              subtitle: l10n.externalPlayerPathDescription,
            ),
          ),
          const SizedBox(width: 18),
          SizedBox(
            width: 260,
            child: TextField(
              key: key,
              controller: controller,
              onSubmitted: onChanged,
              onEditingComplete: () => onChanged(controller.text),
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n.externalPlayerPathHint,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: l10n.browse,
            icon: const Icon(Icons.folder_open_rounded, size: 19),
            onPressed: () => _browse(controller, onChanged, browseTitle),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final external = context.watch<AppState>().preferences.externalPlayers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SwitchSetting(
          key: const ValueKey('external-mpv-enabled'),
          title: l10n.enableExternalMpv,
          subtitle: l10n.enableExternalMpvDescription,
          value: external.mpvEnabled,
          onChanged: (value) => _update((e) => e.copyWith(mpvEnabled: value)),
        ),
        if (external.mpvEnabled) ...[
          const _SettingsDivider(),
          _pathRow(
            key: const ValueKey('external-mpv-path'),
            title: l10n.externalMpvPath,
            controller: _mpvPath!,
            browseTitle: l10n.selectExternalMpvPath,
            onChanged: (value) =>
                _update((e) => e.copyWith(mpvPath: value.trim())),
          ),
          const _SettingsDivider(),
          _SwitchSetting(
            key: const ValueKey('external-mpv-proxy'),
            title: l10n.externalMpvUseSystemProxy,
            subtitle: l10n.externalMpvUseSystemProxyDescription,
            value: external.mpvUseSystemProxy,
            onChanged: (value) =>
                _update((e) => e.copyWith(mpvUseSystemProxy: value)),
          ),
        ],
      ],
    );
  }
}

/// Reference: 在线字幕搜索 — the player needs the user's own OpenSubtitles API
/// key and ASSRT token; both travel in playbackOptions.onlineSubtitles.
class _OnlineSubtitleSetting extends StatefulWidget {
  const _OnlineSubtitleSetting();

  @override
  State<_OnlineSubtitleSetting> createState() => _OnlineSubtitleSettingState();
}

class _OnlineSubtitleSettingState extends State<_OnlineSubtitleSetting> {
  TextEditingController? _openSubtitles;
  TextEditingController? _assrt;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final player = context.read<AppState>().preferences.player;
    _openSubtitles ??= TextEditingController(text: player.openSubtitlesApiKey);
    _assrt ??= TextEditingController(text: player.assrtToken);
  }

  @override
  void dispose() {
    _openSubtitles?.dispose();
    _assrt?.dispose();
    super.dispose();
  }

  Future<void> _save(AppState app) async {
    final prefs = app.preferences;
    await app.updatePreferences(prefs.copyWith(
      player: prefs.player.copyWith(
        openSubtitlesApiKey: _openSubtitles!.text.trim(),
        assrtToken: _assrt!.text.trim(),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 0),
          child: Text(
            l10n.onlineSubtitlesDescription,
            style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
          ),
        ),
        _TextSetting(
          key: const ValueKey('online-subtitles-opensubtitles'),
          title: l10n.openSubtitlesApiKey,
          subtitle: l10n.openSubtitlesApiKeyDescription,
          controller: _openSubtitles!,
          obscure: true,
          onSubmitted: (_) => _save(app),
        ),
        const _SettingsDivider(),
        _TextSetting(
          key: const ValueKey('online-subtitles-assrt'),
          title: l10n.assrtToken,
          subtitle: l10n.assrtTokenDescription,
          controller: _assrt!,
          obscure: true,
          onSubmitted: (_) => _save(app),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 13),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const ValueKey('online-subtitles-save'),
              onPressed: () => _save(app),
              child: Text(l10n.save),
            ),
          ),
        ),
      ],
    );
  }
}

class _ImportedFontsSetting extends StatefulWidget {
  const _ImportedFontsSetting();

  @override
  State<_ImportedFontsSetting> createState() => _ImportedFontsSettingState();
}

class _ImportedFontsSettingState extends State<_ImportedFontsSetting> {
  late Future<List<File>> _fonts = SubtitleFonts.list();

  void _reload() => setState(() => _fonts = SubtitleFonts.list());

  Future<void> _import() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: SubtitleFonts.extensions,
      allowMultiple: true,
    );
    final paths = result?.paths.whereType<String>() ?? const <String>[];
    if (paths.isEmpty) return;
    await SubtitleFonts.import(paths);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<List<File>>(
      future: _fonts,
      builder: (context, snapshot) {
        final fonts = snapshot.data ?? const <File>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ButtonSetting(
              title: l10n.importedFonts,
              subtitle: fonts.isEmpty
                  ? l10n.importedFontsDescription
                  : l10n.importedFontsCount(fonts.length),
              buttonLabel: l10n.importFont,
              onPressed: _import,
            ),
            for (final font in fonts)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 16, right: 8),
                leading: const Icon(Icons.text_fields_rounded, size: 18),
                title: Text(
                  p.basename(font.path),
                  style: const TextStyle(fontSize: SealType.body),
                ),
                trailing: IconButton(
                  tooltip: l10n.remove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: () async {
                    await SubtitleFonts.remove(font);
                    _reload();
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SettingsList extends StatelessWidget {
  const _SettingsList({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(28, 4, 28, 48),
        children: children,
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        // Matches detail_screen.dart: 18/w600. Extra top/bottom breathing
        // room (SealSpace) keeps the larger heading from feeling cramped.
        padding: const EdgeInsets.fromLTRB(
          2,
          SealSpace.xl,
          2,
          SealSpace.md,
        ),
        child: Text(
          text,
          style: TextStyle(
            color: context.seal.textSecondary,
            fontSize: SealType.section,
            fontWeight: SealType.semiBold,
          ),
        ),
      );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: context.seal.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: context.seal.divider),
          borderRadius: BorderRadius.circular(SealRadius.card),
        ),
        child: Column(children: children),
      );
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) => const Divider(
        height: 1,
        indent: 16,
        endIndent: 16,
      );
}

class _SwitchSetting extends StatelessWidget {
  const _SwitchSetting({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.danger = false,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool danger;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        title: Text(
          title,
          style: TextStyle(
              color: danger ? context.seal.warning : context.seal.textPrimary),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style:
                    TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
              ),
        value: value,
        onChanged: onChanged,
      );
}

class _DropdownSetting<T> extends StatelessWidget {
  const _DropdownSetting({
    required this.title,
    required this.value,
    required this.values,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final T value;
  final List<DropdownMenuItem<T>> values;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: _SettingLabels(title: title, subtitle: subtitle),
            ),
            const SizedBox(width: 18),
            SizedBox(
              width: 210,
              child: DropdownButtonFormField<T>(
                initialValue: value,
                isExpanded: true,
                items: values,
                onChanged: (next) {
                  if (next != null) onChanged(next);
                },
                decoration: const InputDecoration(isDense: true),
              ),
            ),
          ],
        ),
      );
}

class _SliderSetting extends StatelessWidget {
  const _SliderSetting({
    super.key,
    required this.title,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.subtitle,
    this.divisions,
  });

  final String title;
  final String? subtitle;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(child: _SettingLabels(title: title, subtitle: subtitle)),
            SizedBox(
              width: 260,
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: value.clamp(min, max),
                      min: min,
                      max: max,
                      divisions: divisions,
                      onChanged: onChanged,
                    ),
                  ),
                  SizedBox(
                    width: 58,
                    child: Text(
                      valueLabel,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                          color: context.seal.textSecondary, fontSize: SealType.label),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _TextSetting extends StatelessWidget {
  const _TextSetting({
    super.key,
    required this.title,
    required this.controller,
    required this.onSubmitted,
    this.subtitle,
    this.obscure = false,
  });

  final String title;
  final String? subtitle;
  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final bool obscure;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Expanded(child: _SettingLabels(title: title, subtitle: subtitle)),
            const SizedBox(width: 18),
            SizedBox(
              width: 210,
              child: TextField(
                controller: controller,
                onSubmitted: onSubmitted,
                obscureText: obscure,
                decoration: const InputDecoration(isDense: true),
              ),
            ),
          ],
        ),
      );
}

class _ButtonSetting extends StatelessWidget {
  const _ButtonSetting({
    super.key,
    required this.title,
    required this.buttonLabel,
    required this.onPressed,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final String buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(child: _SettingLabels(title: title, subtitle: subtitle)),
            OutlinedButton(onPressed: onPressed, child: Text(buttonLabel)),
          ],
        ),
      );
}

class _SettingLabels extends StatelessWidget {
  const _SettingLabels({required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: SealType.bodyLarge, fontWeight: FontWeight.w500)),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
            ),
          ],
        ],
      );
}

class _AccentSetting extends StatelessWidget {
  const _AccentSetting({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  static const colors = [
    0xFFA984D6,
    0xFF8EA7E9,
    0xFFD986B8,
    0xFFE5A36C,
    0xFF69BEB7,
    0xFF83BA77,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Expanded(child: _SettingLabels(title: l10n.accentColor)),
          for (final colorValue in colors)
            Padding(
              padding: const EdgeInsets.only(left: 9),
              child: InkWell(
                onTap: () => onChanged(colorValue),
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    color: Color(colorValue),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: value == colorValue
                          ? Colors.white
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: value == colorValue
                      ? const Icon(Icons.check, size: 16, color: Colors.black)
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}


/// Trakt account sync (reference: 支持Trakt同步 / 将标记为已观看状态同步至
/// Trakt). The watched state is pushed when a played item passed the
/// threshold.
class _TraktSettings extends StatefulWidget {
  const _TraktSettings();

  @override
  State<_TraktSettings> createState() => _TraktSettingsState();
}

class _TraktSettingsState extends State<_TraktSettings> {
  TextEditingController? _clientId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final trakt = context.read<AppState>().preferences.trakt;
    _clientId ??= TextEditingController(text: trakt.clientId);
  }

  @override
  void dispose() {
    _clientId?.dispose();
    super.dispose();
  }

  Future<void> _save(AppState app) async {
    final prefs = app.preferences;
    await app.updatePreferences(prefs.copyWith(
      trakt: prefs.trakt.copyWith(clientId: _clientId!.text.trim()),
    ));
  }

  Future<void> _signIn(AppState app) async {
    final l10n = AppLocalizations.of(context);
    final trakt = app.trakt;
    if (trakt == null) return;
    await _save(app);
    if (!mounted) return;
    if (app.preferences.trakt.clientId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.traktNeedsCredentials)),
      );
      return;
    }
    try {
      final code = await trakt.beginSignIn();
      if (!mounted) return;
      final signedIn = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _TraktLoginDialog(code: code),
      );
      if (!mounted) return;
      app.refreshTraktStatus();
      if (signedIn == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.traktSignedIn)),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.traktLoginFailed}: $error')),
      );
    }
  }

  Future<void> _signOut(AppState app) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.traktSignOut),
        content: Text(l10n.traktSignOutConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.traktSignOut),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await app.trakt?.signOut();
    if (!mounted) return;
    app.refreshTraktStatus();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.traktSignedOut)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final prefs = app.preferences;
    final trakt = prefs.trakt;
    final l10n = AppLocalizations.of(context);
    final status = app.traktStatus;
    return _SettingsList(
      children: [
        _SectionTitle(l10n.traktSync),
        _SettingsCard(
          children: [
            _SwitchSetting(
              key: const ValueKey('trakt-enabled'),
              title: l10n.traktSync,
              subtitle: l10n.traktSyncDescription,
              value: trakt.enabled,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(trakt: trakt.copyWith(enabled: value)),
              ),
            ),
            const _SettingsDivider(),
            _TextSetting(
              key: const ValueKey('trakt-client-id'),
              title: l10n.traktClientId,
              subtitle: l10n.traktCredentialsDescription,
              controller: _clientId!,
              onSubmitted: (_) => _save(app),
            ),
            const _SettingsDivider(),
            _SliderSetting(
              key: const ValueKey('trakt-threshold'),
              title: l10n.traktWatchedThreshold,
              subtitle: l10n.traktWatchedThresholdDescription,
              value: trakt.watchedThreshold.toDouble(),
              valueLabel: '${trakt.watchedThreshold}%',
              min: 50,
              max: 100,
              divisions: 50,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(
                  trakt: trakt.copyWith(watchedThreshold: value.round()),
                ),
              ),
            ),
            const _SettingsDivider(),
            _ButtonSetting(
              key: const ValueKey('trakt-account'),
              title: status.connected
                  ? l10n.traktSignedInAs(status.username)
                  : l10n.traktNotSignedIn,
              buttonLabel:
                  status.connected ? l10n.traktSignOut : l10n.traktSignIn,
              onPressed: () =>
                  status.connected ? _signOut(app) : _signIn(app),
            ),
            if (status.reauthRequired)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Text(
                  l10n.traktReauthRequired,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: SealType.label,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 13),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: const ValueKey('trakt-save'),
                  onPressed: () => _save(app),
                  child: Text(l10n.save),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Asks the user to confirm the device code in a browser, then waits for the
/// token (reference: 点击登录 Trakt 账号).
class _TraktLoginDialog extends StatefulWidget {
  const _TraktLoginDialog({required this.code});

  final TraktDeviceCode code;

  @override
  State<_TraktLoginDialog> createState() => _TraktLoginDialogState();
}

class _TraktLoginDialogState extends State<_TraktLoginDialog> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _poll();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final trakt = context.read<AppState>().trakt;
    if (trakt == null) return;
    TraktPollResult result;
    try {
      result = await trakt.pollSignIn();
    } catch (_) {
      result = TraktPollResult.denied;
    }
    if (!mounted) return;
    switch (result) {
      case TraktPollResult.granted:
        Navigator.of(context).pop(true);
        return;
      case TraktPollResult.denied:
      case TraktPollResult.expired:
        Navigator.of(context).pop(false);
        return;
      case TraktPollResult.pending:
      case TraktPollResult.slowDown:
        _timer = Timer(
          Duration(seconds: widget.code.intervalSeconds),
          _poll,
        );
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.traktLoginTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.traktLoginInstructions(
              widget.code.verificationUrl,
              widget.code.userCode,
            ),
          ),
          const SizedBox(height: 12),
          SelectableText(
            widget.code.userCode,
            style: const TextStyle(
              fontSize: SealType.titleLarge,
              fontWeight: FontWeight.w600,
              letterSpacing: 4,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text(
                l10n.traktWaitingForApproval,
                style:
                    TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse(widget.code.verificationUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: Text(l10n.traktOpenBrowser),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}


/// The user's own mpv.conf (reference: 自定义 mpv.conf — 在编辑器中打开、
/// 整份注入). The whole file is handed to mpv; the structured options the
/// shell sends keep their priority and win over it.
class _MpvConfigSetting extends StatefulWidget {
  const _MpvConfigSetting();

  @override
  State<_MpvConfigSetting> createState() => _MpvConfigSettingState();
}

class _MpvConfigSettingState extends State<_MpvConfigSetting> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final content = await MpvConfigFile.read();
    if (!mounted) return;
    setState(() {
      _controller.text = content;
      _loading = false;
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    await MpvConfigFile.write(_controller.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.mpvConfigSaved)),
    );
  }

  /// Hands the file to the system editor (the reference opens mpv.conf the
  /// same way).
  Future<void> _openInEditor() async {
    final file = await MpvConfigFile.configFile();
    if (!await file.exists()) {
      await MpvConfigFile.write(_controller.text);
    }
    await Process.start('explorer.exe', [file.path]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.customMpvConfig,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 5),
          Text(
            l10n.customMpvConfigDescription,
            style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('mpv-config-editor'),
            controller: _controller,
            readOnly: _loading,
            minLines: 6,
            maxLines: 14,
            style: const TextStyle(
              fontFamily: 'Cascadia Mono',
              fontSize: SealType.label,
            ),
            decoration: const InputDecoration(
              hintText: 'volume-max=130\nvideo-sync=display-resample',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                key: const ValueKey('mpv-config-open-editor'),
                onPressed: _loading ? null : _openInEditor,
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(l10n.openInEditor),
              ),
              const SizedBox(width: 10),
              FilledButton(
                key: const ValueKey('mpv-config-save'),
                onPressed: _loading ? null : _save,
                child: Text(l10n.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
