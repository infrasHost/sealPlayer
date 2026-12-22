import 'dart:async';
import 'dart:math';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/log/app_log.dart';
import '../../core/net/network_format.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart' show episodeCode;
import '../../player/playback_logic.dart' show chooseSource;
import '../../player/player_prefs.dart';
import '../offline/offline_downloader.dart';
import '../offline/offline_manager.dart';
import '../offline/offline_paths.dart';
import '../offline/offline_record.dart';
import '../offline/offline_widgets.dart';
import '../servers/server_dialog.dart';
import '../settings/settings_widgets.dart' show OpenFolderButton;
import 'detail_page.dart' show episodesProvider;
import 'detail_playback.dart' show sourceTitle;
import 'detail_series.dart' show seriesSeasonsProvider;

OfflineRecord? _copy(WidgetRef ref, BaseItem item, MediaSourceInfo source) {
  final server = ref.watch(currentServerProvider);
  if (server == null) return null;
  final key = downloadId(server.id, item.id, source.id);
  return ref.watch(offlineProvider.select((rows) => rows[key]));
}

bool hasOfflineCopy(WidgetRef ref, BaseItem item, MediaSourceInfo source) =>
    _copy(ref, item, source)?.status == DownloadStatus.completed;

class OfflinePlayButton extends ConsumerWidget {
  const OfflinePlayButton({
    super.key,
    required this.item,
    required this.source,
  });
  final BaseItem item;
  final MediaSourceInfo source;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = _copy(ref, item, source);
    return Button(
      onPressed: row == null
          ? null
          : () => context.push(offlinePlayPath(row.id)),
      child: Text(AppLocalizations.of(context).offlinePlay),
    );
  }
}

class DetailDownloadButton extends ConsumerWidget {
  const DetailDownloadButton({super.key, required this.item, this.source});
  final BaseItem item;
  final MediaSourceInfo? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final series = item.type == 'Series';
    final row = source == null ? null : _copy(ref, item, source!);
    final label = series
        ? l.offlineBatch
        : row == null
        ? l.offlineDownloads
        : downloadState(l, row.status);
    final progress =
        row != null && !row.done && row.status != DownloadStatus.failed;
    return Tooltip(
      message: progress ? '$label · ${(row.fraction * 100).round()}%' : label,
      child: WindowGlass(
        child: IconButton(
          key: const Key('detailDownload'),
          icon: switch (row?.status) {
            DownloadStatus.completed => const Icon(
              FluentIcons.status_circle_checkmark,
              size: 17,
              color: SealColors.success,
            ),
            DownloadStatus.failed ||
            DownloadStatus.missing => const Icon(FluentIcons.warning, size: 16),
            null => const Icon(FluentIcons.download, size: 16),
            _ => SizedBox.square(
              dimension: 22,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProgressRing(value: row!.fraction * 100, strokeWidth: 2),
                  Icon(
                    row.status == DownloadStatus.paused
                        ? FluentIcons.pause
                        : FluentIcons.download,
                    size: 10,
                  ),
                ],
              ),
            ),
          },
          onPressed: !series && source == null
              ? null
              : () {
                  if (row == null) {
                    showDownloads(context, ref, item, source: source);
                  } else if (!row.done) {
                    context.push('$offlinePath?tasks=1');
                  } else {
                    _actions(context, ref, row);
                  }
                },
        ),
      ),
    );
  }

  Future<void> _actions(
    BuildContext context,
    WidgetRef ref,
    OfflineRecord row,
  ) async {
    final l = AppLocalizations.of(context);
    final manager = ref.read(offlineProvider.notifier);
    final choice = await showDialog<String>(
      context: context,
      builder: (dialog) => ServerDialog(
        title: row.item.displayTitle,
        onClose: () => Navigator.pop(dialog),
        content: row.status == DownloadStatus.missing
            ? Text(l.offlineMissing)
            : OpenFolderButton(row.dir),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog, 'delete'),
            child: Text(
              row.status == DownloadStatus.missing
                  ? l.offlineRemove
                  : l.offlineDelete,
            ),
          ),
          if (row.status == DownloadStatus.completed)
            FilledButton(
              onPressed: () => Navigator.pop(dialog, 'play'),
              child: Text(l.offlinePlay),
            ),
        ],
      ),
    );
    if (!context.mounted) return;
    if (choice == 'play') context.push(offlinePlayPath(row.id));
    if (choice == 'delete') await removeOffline(context, manager, row);
  }
}

Future<void> showDownloads(
  BuildContext context,
  WidgetRef ref,
  BaseItem item, {
  MediaSourceInfo? source,
  BaseItem? season,
}) async {
  final server = ref.read(currentServerProvider);
  if (server == null) return;
  // The root navigator can sit above an account-specific detail page.
  final container = ProviderScope.containerOf(context, listen: false);
  ref.invalidate(freeSpaceProvider);
  await showDialog<void>(
    context: context,
    builder: (_) => UncontrolledProviderScope(
      container: container,
      child: _DownloadDialog(
        item: item,
        server: server,
        source: source,
        season: season,
      ),
    ),
  );
}

class _DownloadDialog extends ConsumerStatefulWidget {
  const _DownloadDialog({
    required this.server,
    required this.item,
    required this.source,
    required this.season,
  });
  final Server server;
  final BaseItem item;
  final MediaSourceInfo? source;
  final BaseItem? season;
  @override
  ConsumerState<_DownloadDialog> createState() => _DownloadDialogState();
}

typedef _Selection = ({BaseItem item, MediaSourceInfo source});

class _DownloadDialogState extends ConsumerState<_DownloadDialog> {
  late var _source = widget.source;
  late var _seasonId = widget.season?.id;
  late bool _subtitles = ref.read(prefDownloadSubtitles.provider);
  bool _artwork = true;
  bool _saving = false;
  bool _saveFailed = false;
  final _selected = <String, BaseItem>{};
  final _resolved = <String, _Selection>{};
  final _loading = <String>{};
  final _failed = <String>{};
  bool get _series => widget.item.type == 'Series';

  void _select(Iterable<BaseItem> items, bool selected) {
    setState(() {
      for (final item in items) {
        if (selected) {
          _selected[item.id] = item;
        } else {
          _selected.remove(item.id);
        }
        _failed.remove(item.id);
      }
    });
    _resolve();
  }

  void _resolve() {
    for (final item in _selected.values) {
      if (_loading.length >= 3) break;
      if (_resolved.containsKey(item.id) ||
          _failed.contains(item.id) ||
          !_loading.add(item.id)) {
        continue;
      }
      // A cached episode can resolve synchronously. Yield before refilling its slot.
      unawaited(Future.microtask(() => _load(item)));
    }
  }

  Future<void> _load(BaseItem episode) async {
    try {
      if (!mounted || !_selected.containsKey(episode.id)) return;
      final client = ref.read(embyProvider)!;
      var item = episode;
      // List rows may lack chapters and provider IDs. Keep the season context
      // even when the server omits it on a single-item response.
      if (episode.chapters.isEmpty) {
        try {
          final details = await client.getItem(episode.id);
          if (details.id == episode.id) {
            item = BaseItem.fromJson({
              ...episode.toJson(),
              ...details.toJson(),
              if (details.mediaSources.isEmpty)
                'MediaSources': [
                  for (final s in episode.mediaSources) s.toJson(),
                ],
            });
          }
        } catch (e) {
          AppLog.error('Episode metadata unavailable', e);
        }
      }
      if (!mounted || !_selected.containsKey(item.id)) return;
      final sources = item.mediaSources.isEmpty
          ? await client.previewSources(item.id)
          : item.mediaSources;
      if (!mounted) return;
      final supported = sources.where((s) => !unsupportedSource(s)).toList();
      final chosen = chooseSource(
        supported.isEmpty ? sources : supported,
        null,
        rules: ref.read(prefVersionRules.provider),
      );
      _resolved[item.id] = (item: item, source: chosen);
    } catch (e) {
      AppLog.error('Episode selection failed', e);
      _failed.add(episode.id);
    } finally {
      if (mounted) {
        setState(() {
          _loading.remove(episode.id);
        });
        _resolve();
      }
    }
  }

  Widget _versions(AppLocalizations l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          widget.item.displayTitle,
          style: FluentTheme.of(context).typography.bodyStrong,
        ),
        Text(l.playerVersion),
        GlassCombo<MediaSourceInfo>(
          key: const Key('offlineVersion'),
          value: widget.item.mediaSources
              .where((s) => s.id == _source?.id)
              .firstOrNull,
          isExpanded: true,
          items: [
            for (final (i, s) in widget.item.mediaSources.indexed)
              ComboBoxItem(
                value: s,
                child: Text(
                  sourceTitle(context, s, i),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (choice) {
            if (choice != null) setState(() => _source = choice);
          },
        ),
      ],
    );
  }

  Widget _episodes(AppLocalizations l, Map<String, OfflineRecord> existing) {
    final seriesId = widget.item.id;
    final seasons = ref.watch(seriesSeasonsProvider(seriesId));
    Widget retry(VoidCallback action) => InfoBar.error(
      title: Text(l.offlineLoadFailed),
      action: Button(onPressed: action, child: Text(l.retry)),
    );
    if (seasons.hasError) {
      return retry(() => ref.invalidate(seriesSeasonsProvider(seriesId)));
    }
    if (!seasons.hasValue) return const ProgressBar();
    final list = seasons.requireValue;
    if (list.isEmpty) return Text(l.offlineNoEpisodes);
    final season =
        list.where((s) => s.id == _seasonId).firstOrNull ?? list.first;
    final provider = episodesProvider((
      seriesId: seriesId,
      seasonId: season.id,
    ));
    final episodes = ref.watch(provider);
    final all = episodes.value ?? const <BaseItem>[];
    final available = all.where((e) => !existing.containsKey(e.id));
    final rules = ref.watch(prefVersionRules.provider);
    String size(BaseItem item) {
      final chosen =
          _resolved[item.id]?.source ??
          (item.mediaSources.isEmpty
              ? null
              : chooseSource(item.mediaSources, null, rules: rules));
      final bytes = chosen?.isStrm == true ? null : chosen?.size ?? item.size;
      return bytes == null || bytes <= 0
          ? l.offlineUnknown
          : formatBytes(bytes);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in list)
              ToggleButton(
                checked: s.id == season.id,
                onChanged: (_) => setState(() => _seasonId = s.id),
                style: const ToggleButtonThemeData(
                  checkedButtonStyle: ButtonStyle(
                    shape: WidgetStatePropertyAll(StadiumBorder()),
                  ),
                  uncheckedButtonStyle: ButtonStyle(
                    shape: WidgetStatePropertyAll(StadiumBorder()),
                  ),
                ),
                child: Text(s.name),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Button(
              onPressed: available.isEmpty
                  ? null
                  : () => _select(
                      available.where((e) => e.userData?.played != true),
                      true,
                    ),
              child: Text(l.offlineUnwatched),
            ),
            Button(
              onPressed: available.isEmpty
                  ? null
                  : () => _select(available, true),
              child: Text(l.offlineSelectSeason),
            ),
            Button(
              onPressed: _selected.isEmpty
                  ? null
                  : () => _select(_selected.values.toList(), false),
              child: Text(l.offlineClear),
            ),
          ],
        ),
        if (episodes.hasError)
          retry(() => ref.invalidate(provider))
        else if (!episodes.hasValue)
          const ProgressBar()
        else if (all.isEmpty)
          Text(l.offlineNoEpisodes),
        for (final item in all)
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: Checkbox(
                  key: ValueKey('offlineEpisode-${item.id}'),
                  checked:
                      existing.containsKey(item.id) ||
                      _selected.containsKey(item.id),
                  onChanged: existing.containsKey(item.id)
                      ? null
                      : (value) => _select([item], value == true),
                  content: Text(
                    '${episodeCode(item)}  ${item.name}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (existing[item.id] case final row?)
                Text(downloadState(l, row.status))
              else if (_failed.contains(item.id))
                Button(
                  onPressed: () => _select([item], true),
                  child: Text(l.retry),
                )
              else
                Text(
                  size(item),
                  style: const TextStyle(color: SealColors.textSecondary),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _enqueue(List<_Selection> selections, String root) async {
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    final manager = ref.read(offlineProvider.notifier);
    try {
      await Future.wait([
        for (final choice in selections)
          manager.enqueue(
            OfflineRecord.create(
              root: root,
              serverId: widget.server.id,
              serverName: widget.server.displayName,
              item: choice.item,
              source: choice.source,
              withSubtitles: _subtitles,
              withArtwork: _artwork,
            ),
          ),
      ]);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      AppLog.error('Cannot queue downloads', error);
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final rows = ref.watch(offlineProvider);
    final existing = {
      for (final r in rows.values)
        if (r.serverId == widget.server.id) r.item.id: r,
    };
    final ids = _selected.keys
        .where((id) => !existing.containsKey(id))
        .toList();
    final selections = <_Selection>[
      if (_series)
        for (final id in ids) ?_resolved[id],
      if (!_series) (item: widget.item, source: _source!),
    ];
    final space = ref.watch(freeSpaceProvider);
    final root = ref.watch(downloadRootProvider);
    final sizes = selections
        .map((e) => e.source.isStrm ? 0 : e.source.size ?? 0)
        .toList();
    final bytes = sizes.fold<int>(0, (a, b) => a + b);
    final estimate = bytes == 0
        ? l.offlineUnknown
        : [
            formatBytes(bytes),
            if (sizes.contains(0)) l.offlinePartial,
          ].join(' · ');
    final blocked = space.value?.check(bytes, largest: sizes.fold<int>(0, max));
    final duplicate = _series
        ? null
        : rows[downloadId(widget.server.id, widget.item.id, _source!.id)];
    final pending = _series && selections.length < ids.length;
    final failed = ids.any(_failed.contains);
    String? issue;
    if (duplicate != null) {
      issue = downloadState(l, duplicate.status);
    } else if (widget.item.type == 'TvChannel' ||
        selections.any((e) => unsupportedSource(e.source))) {
      issue = l.offlineUnsupported;
    } else if (ref.watch(currentServerProvider)?.id != widget.server.id) {
      issue = l.offlineSource;
    } else if (failed) {
      issue = l.offlineLoadFailed;
    } else if (space.hasError) {
      issue = l.offlineDisk;
    } else if (blocked != null) {
      issue = downloadMessage(l, blocked);
    }
    try {
      taskDirectory(root, 'x', '0000000000000000');
    } on FormatException {
      issue = l.offlineLongPath;
    }
    final count = _source?.subtitleStreams.where((s) => s.isExternal).length;
    final enabled =
        !_saving &&
        !pending &&
        selections.isNotEmpty &&
        issue == null &&
        space.hasValue &&
        !space.isLoading;
    return ServerDialog(
      title: _series ? l.offlineBatch : l.offlineDownloads,
      maxWidth: _series ? 700 : 520,
      onClose: _saving ? null : () => Navigator.pop(context),
      content: AbsorbPointer(
        absorbing: _saving,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (_series) _episodes(l, existing) else _versions(l),
            const Divider(),
            Checkbox(
              checked: _subtitles,
              onChanged: (v) => setState(() => _subtitles = v == true),
              content: Text(
                count == null
                    ? l.offlineSubtitles
                    : '${l.offlineSubtitles} ($count)',
              ),
            ),
            Checkbox(
              checked: _artwork,
              onChanged: (v) => setState(() => _artwork = v == true),
              content: Text(l.offlineArtwork),
            ),
            Text(root, style: const TextStyle(color: SealColors.textSecondary)),
          ],
        ),
      ),
      notice: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (_series) Text(l.offlineSelected(ids.length)),
          Text(
            '${l.offlineEstimate}  $estimate   ·   ${l.offlineFree}  ${space.hasValue ? formatBytes(space.requireValue.free) : l.offlineUnknown}',
          ),
          if (issue != null)
            InfoBar.warning(title: Text(issue))
          else if (_saveFailed)
            InfoBar.warning(title: Text(l.offlineDisk))
          else if (pending)
            Text(l.offlinePreparing),
          if (_saving) const ProgressBar(),
        ],
      ),
      actions: [
        Button(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('startDownload'),
          onPressed: enabled ? () => _enqueue(selections, root) : null,
          child: Text(l.offlineStart),
        ),
      ],
    );
  }
}
