library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../app/app_preferences.dart';
import '../app/app_state.dart';
import '../app/build_info.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/page_header.dart';

enum _SettingsPage { general, media, player, interaction, network, logs, about }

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
              final selector = _CategorySelector(
                selected: _page,
                horizontal: stacked,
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
    required this.onSelected,
  });

  final _SettingsPage selected;
  final bool horizontal;
  final ValueChanged<_SettingsPage> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = <(_SettingsPage, IconData, String)>[
      (_SettingsPage.general, Icons.tune_rounded, l10n.general),
      (_SettingsPage.media, Icons.video_library_outlined, l10n.mediaLibrary),
      (_SettingsPage.player, Icons.play_circle_outline, l10n.player),
      (_SettingsPage.interaction, Icons.touch_app_outlined, l10n.interaction),
      (_SettingsPage.network, Icons.language_rounded, l10n.network),
      (_SettingsPage.logs, Icons.description_outlined, l10n.logs),
      (_SettingsPage.about, Icons.info_outline_rounded, l10n.about),
    ];
    if (horizontal) {
      return SizedBox(
        height: 54,
        child: AdaptiveHorizontalScroller(
          compactControls: true,
          builder: (context, controller) => ListView.separated(
            controller: controller,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            scrollDirection: Axis.horizontal,
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final entry = entries[index];
              return ChoiceChip(
                avatar: Icon(entry.$2, size: 17),
                label: Text(entry.$3),
                selected: selected == entry.$1,
                showCheckmark: false,
                onSelected: (_) => onSelected(entry.$1),
              );
            },
          ),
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
              selectedTileColor:
                  Theme.of(context).colorScheme.primary.withValues(alpha: .13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(SealRadius.card),
              ),
              leading: Icon(entry.$2, size: 20),
              title: Text(entry.$3, style: const TextStyle(fontSize: 13)),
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

class _MediaSettings extends StatelessWidget {
  const _MediaSettings();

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
          style: const TextStyle(
            color: SealColors.textSecondary,
            fontSize: 12,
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
              value: !prefs.hideHero,
              onChanged: (value) => app.updatePreferences(
                prefs.copyWith(hideHero: !value),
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
  }

  @override
  void dispose() {
    _audioLanguage?.dispose();
    _subtitleLanguage?.dispose();
    _secondaryLanguage?.dispose();
    _versions?.dispose();
    _extraOptions?.dispose();
    super.dispose();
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
    return _SettingsList(
      children: [
        _SectionTitle(l10n.playbackAndRendering),
        _SettingsCard(
          children: [
            _DropdownSetting<HardwareDecodeMode>(
              title: l10n.hardwareDecode,
              subtitle: l10n.hardwareDecodeDescription,
              value: player.hardwareDecode,
              values: const [
                DropdownMenuItem(
                  value: HardwareDecodeMode.autoSafe,
                  child: Text('auto-safe'),
                ),
                DropdownMenuItem(
                  value: HardwareDecodeMode.autoCopySafe,
                  child: Text('auto-copy-safe'),
                ),
                DropdownMenuItem(
                  value: HardwareDecodeMode.d3d11vaCopy,
                  child: Text('d3d11va-copy'),
                ),
                DropdownMenuItem(
                  value: HardwareDecodeMode.off,
                  child: Text('Off'),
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
            _SwitchSetting(
              title: l10n.autoSkipIntro,
              subtitle: l10n.autoSkipIntroDescription,
              value: player.skipIntro,
              onChanged: (value) => update(player.copyWith(skipIntro: value)),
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
                    style: const TextStyle(
                      color: SealColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _extraOptions,
                    minLines: 4,
                    maxLines: 8,
                    style: const TextStyle(
                      fontFamily: 'Cascadia Mono',
                      fontSize: 12,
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
                          style: const TextStyle(
                            color: SealColors.textFaint,
                            fontSize: 11,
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
                    style: const TextStyle(
                        color: SealColors.textSecondary, fontSize: 12),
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

class _LogSettings extends StatefulWidget {
  const _LogSettings();

  @override
  State<_LogSettings> createState() => _LogSettingsState();
}

class _LogSettingsState extends State<_LogSettings> {
  Future<Directory> get _directory async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'logs'));
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _SettingsList(
      children: [
        _SectionTitle(l10n.logs),
        _SettingsCard(
          children: [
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
                  child: const Icon(Icons.play_arrow_rounded,
                      size: 52, color: Colors.black),
                ),
                const SizedBox(height: 18),
                const Text(
                  'SealPlayer',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                FutureBuilder<AppBuildInfo>(
                  future: _buildInfo,
                  builder: (context, snapshot) => Text(
                    snapshot.data?.displayLabel ?? 'v… · …',
                    key: const ValueKey('about-build-info'),
                    style: const TextStyle(color: SealColors.textSecondary),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: 460,
                  child: Text(
                    l10n.aboutDescription,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: SealColors.textSecondary, height: 1.5),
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
              ],
            ),
          ),
        ),
      ],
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
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 9),
        child: Text(
          text,
          style: const TextStyle(
            color: SealColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: SealColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: SealColors.divider),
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
              color: danger ? SealColors.warning : SealColors.textPrimary),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: const TextStyle(
                    color: SealColors.textSecondary, fontSize: 12),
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
                      style: const TextStyle(
                          color: SealColors.textSecondary, fontSize: 12),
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
    required this.title,
    required this.controller,
    required this.onSubmitted,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;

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
                decoration: const InputDecoration(isDense: true),
              ),
            ),
          ],
        ),
      );
}

class _ButtonSetting extends StatelessWidget {
  const _ButtonSetting({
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
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: const TextStyle(
                  color: SealColors.textSecondary, fontSize: 12),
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
