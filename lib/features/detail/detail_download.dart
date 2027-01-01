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
import '../../player/playback_logic.dart' show chooseSource;
import '../../player/player_prefs.dart';
import '../beacon/beacon.dart' show nativeServerId;
import '../beacon/beacon_panel.dart' show showDownloadRoom;
import '../offline/offline_controls.dart';
import '../offline/offline_downloader.dart';
import '../offline/offline_manager.dart';
import '../offline/offline_paths.dart';
import '../offline/offline_record.dart';
import '../offline/offline_widgets.dart';
import '../settings/settings_widgets.dart' show OpenFolderButton;
import 'detail_page.dart' show episodesProvider, formatRuntime;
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
    final choice = await showOfflineDialog<String>(
      context: context,
      builder: (dialog) => OfflineDialog(
        title: '${l.offlineDownloads} · ${row.item.displayTitle}',
        onClose: () => Navigator.pop(dialog),
        content: row.status == DownloadStatus.missing
            ? Text(l.offlineMissing)
            : _optionCard([
                _folderLabel(l, row.dir),
                ButtonTheme(
                  data: ButtonThemeData(
                    defaultButtonStyle: offlineButtonStyle(),
                  ),
                  child: OpenFolderButton(row.dir),
                ),
              ]),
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
            Button(
              onPressed: () => Navigator.pop(dialog, 'room'),
              child: Text(l.watchTogether),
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
    if (choice == 'room') return showDownloadRoom(context, row);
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
  await showOfflineDialog<void>(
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
  final _seasonCounts = <String, int>{};
  bool get _series => widget.item.type == 'Series';

  void _select(
    Iterable<BaseItem> items,
    bool selected, {
    bool unwatchedOnly = false,
  }) {
    setState(() {
      for (final item in items) {
        if (selected && (!unwatchedOnly || item.userData?.played != true)) {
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
    final sources = widget.item.mediaSources;
    return RadioGroup<MediaSourceInfo>(
      key: const Key('offlineVersion'),
      groupValue: sources.where((s) => s.id == _source?.id).firstOrNull,
      onChanged: (value) {
        if (value != null) setState(() => _source = value);
      },
      child: _optionCard([
        Text(l.offlineChooseVersion, style: _caption),
        for (final (i, source) in sources.indexed)
          RadioButton<MediaSourceInfo>(
            value: source,
            enabled: sources.length > 1,
            content: _versionLabel(source, i),
          ),
      ]),
    );
  }

  Widget _versionLabel(MediaSourceInfo source, int index) {
    final title = sourceTitle(context, source, index);
    final video = source.mediaStreams.where((s) => s.isVideo).firstOrNull;
    final label = [
      title,
      for (final fact in [video?.codec, source.container])
        if (fact != null &&
            fact.isNotEmpty &&
            !title.toUpperCase().contains(fact.toUpperCase()))
          fact.toUpperCase(),
    ].join(' · ');
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: Tooltip(
            message: label,
            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ),
        if (!source.isStrm && (source.size ?? 0) > 0)
          Text(
            formatBytes(source.size!),
            style: const TextStyle(color: SealColors.textSecondary),
          ),
      ],
    );
  }

  Widget _resources(AppLocalizations l) {
    final streams = _source?.subtitleStreams.where((s) => s.isExternal);
    final languages = streams
        ?.map((s) => (s.displayLanguage ?? s.language ?? '').trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    final subtitleLabel = streams == null
        ? l.offlineSubtitles
        : [
            '${l.offlineSubtitles} (${streams.length})',
            if (languages != null && languages.isNotEmpty)
              languages.join(' / '),
          ].join(' · ');
    final options = [
      _checkRow(
        checked: _subtitles,
        onChanged: (v) => setState(() => _subtitles = v == true),
        child: Text(subtitleLabel),
      ),
      _checkRow(
        checked: _artwork,
        onChanged: (v) => setState(() => _artwork = v == true),
        child: Text(l.offlineArtwork),
      ),
    ];
    if (_series) return Wrap(spacing: 18, runSpacing: 8, children: options);
    return _optionCard([Text(l.offlineResources, style: _caption), ...options]);
  }

  Widget _episodes(AppLocalizations l, Map<String, OfflineRecord> existing) {
    final seriesId = widget.item.id;
    final seasons = ref.watch(seriesSeasonsProvider(seriesId));
    Widget retry(VoidCallback action) => InfoBar.error(
      title: Text(l.offlineLoadFailed),
      action: Button(style: _pill, onPressed: action, child: Text(l.retry)),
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
    if (episodes.hasValue) _seasonCounts[season.id] = all.length;
    String seasonLabel(BaseItem s) {
      final count = _seasonCounts[s.id] ?? s.childCount;
      return count == null ? s.name : '${s.name} (${l.episodeCount(count)})';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 13,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 6,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in list)
                  ToggleButton(
                    checked: s.id == season.id,
                    onChanged: (_) => setState(() => _seasonId = s.id),
                    style: ToggleButtonThemeData(
                      checkedButtonStyle: _selectedPill,
                      uncheckedButtonStyle: _pill,
                    ),
                    child: Text(seasonLabel(s)),
                  ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Button(
                  style: _pill,
                  onPressed: available.isEmpty
                      ? null
                      : () => _select(available, true, unwatchedOnly: true),
                  child: Text(l.offlineUnwatched),
                ),
                Button(
                  style: _pill,
                  onPressed: available.isEmpty
                      ? null
                      : () => _select(available, true),
                  child: Text(l.offlineSelectSeason),
                ),
                if (_selected.isNotEmpty)
                  Button(
                    style: _pill,
                    onPressed: () => _select(_selected.values.toList(), false),
                    child: Text(l.offlineClear),
                  ),
              ],
            ),
          ],
        ),
        if (episodes.hasError)
          retry(() => ref.invalidate(provider))
        else if (!episodes.hasValue)
          const ProgressBar()
        else if (all.isEmpty)
          Text(l.offlineNoEpisodes)
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 300),
            decoration: _surface(const Color(0xB30C1117)),
            clipBehavior: Clip.antiAlias,
            child: ListView.separated(
              key: ValueKey(season.id),
              primary: false,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: all.length,
              separatorBuilder: (_, _) => Container(
                height: 1,
                color: offlineLine.withValues(alpha: .55),
              ),
              itemBuilder: (context, i) {
                final item = all[i];
                final row = existing[item.id];
                final source =
                    row?.source ??
                    _resolved[item.id]?.source ??
                    (item.mediaSources.isEmpty
                        ? null
                        : chooseSource(item.mediaSources, null, rules: rules));
                return _episode(l, item, row, source);
              },
            ),
          ),
      ],
    );
  }

  Widget _episode(
    AppLocalizations l,
    BaseItem item,
    OfflineRecord? row,
    MediaSourceInfo? source,
  ) {
    final ticks =
        item.runTimeTicks ??
        source?.runTimeTicks ??
        _resolved[item.id]?.item.runTimeTicks ??
        0;
    final bytes = switch (row) {
      OfflineRecord(status: DownloadStatus.completed) => row.bytes,
      OfflineRecord(expectedBytes: > 0) => row.expectedBytes,
      _ => source?.isStrm == true ? 0 : source?.size ?? item.size ?? 0,
    };
    final details = [
      if (ticks > 0) formatRuntime(l, ticks),
      if (bytes > 0) _episodeBytes(bytes),
    ].join(' · ');
    final retry = row == null && _failed.contains(item.id);
    final check = _checkRow(
      key: ValueKey('offlineEpisode-${item.id}'),
      checked: row != null || _selected.containsKey(item.id),
      onChanged: row == null ? (value) => _select([item], value == true) : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Wrap(
        spacing: 9,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Tooltip(
            message: item.name,
            child: Text.rich(
              TextSpan(
                children: [
                  if (item.indexNumber case final n?)
                    TextSpan(
                      text: 'E${n.toString().padLeft(2, '0')} ',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  TextSpan(text: item.name),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (details.isNotEmpty) Text(details, style: _secondary),
        ],
      ),
      trailing: retry ? null : _episodeBadge(l, item, ticks, row),
    );
    if (!retry) return check;
    // HoverButton merges its descendants into one accessibility action.
    return Row(
      children: [
        Expanded(child: check),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Button(
            style: _pill,
            onPressed: () => _select([item], true),
            child: Text(
              l.retry,
              semanticsLabel: '${l.retry} · ${item.displayTitle}',
            ),
          ),
        ),
      ],
    );
  }

  OfflineBadge _episodeBadge(
    AppLocalizations l,
    BaseItem item,
    int ticks,
    OfflineRecord? row,
  ) {
    if (row != null) {
      if (row.status == DownloadStatus.completed) {
        return OfflineBadge(l.offlineEpisodeSaved, color: SealColors.success);
      }
      return OfflineBadge(
        downloadState(l, row.status),
        color: switch (row.status) {
          DownloadStatus.failed || DownloadStatus.missing => offlineDanger,
          DownloadStatus.paused => SealColors.textSecondary,
          _ => SealColors.textPrimary,
        },
      );
    }
    final data = item.userData;
    if (data?.played == true) return OfflineBadge(l.filterPlayed);
    final position = data?.playbackPositionTicks ?? 0;
    final percent =
        data?.playedPercentage ?? (ticks > 0 ? 100 * position / ticks : 0);
    return OfflineBadge(
      percent > 0
          ? l.offlineEpisodeProgress(percent.round().clamp(1, 100))
          : l.filterUnplayed,
    );
  }

  Future<void> _enqueue(List<_Selection> selections, String root) async {
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    final manager = ref.read(offlineProvider.notifier);
    try {
      // Older profiles need at most one lookup for the entire batch.
      var nativeId = widget.server.nativeId;
      if (nativeId == null) {
        final client = ref.read(accountClientProvider(widget.server.id));
        if (client != null) {
          try {
            nativeId = await nativeServerId(client, null);
          } on Object {
            // A missing public endpoint must not prevent ordinary downloads.
          }
        }
      }
      if (!mounted) return;
      await Future.wait([
        for (final choice in selections)
          manager.enqueue(
            OfflineRecord.create(
              root: root,
              serverId: widget.server.id,
              nativeId: nativeId,
              serverName: widget.server.displayName,
              item: choice.item,
              source: choice.source,
              withSubtitles: _subtitles,
              withArtwork: _artwork,
              isPrivate: widget.server.isPrivate,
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
    final enabled =
        !_saving &&
        !pending &&
        selections.isNotEmpty &&
        issue == null &&
        space.hasValue &&
        !space.isLoading;
    final free = space.hasValue
        ? l.offlineSpaceLeft(formatBytes(space.requireValue.free))
        : null;
    final selection = [
      l.offlineSelected(ids.length),
      if (!pending && bytes > 0 && sizes.every((n) => n > 0))
        l.offlineEstimate(_episodeBytes(bytes)),
    ].join(' · ');
    final start = _series
        ? '${l.offlineAddToQueue} (${l.episodeCount(ids.length)})'
        : bytes > 0
        ? '${l.offlineStart} (${formatBytes(bytes)})'
        : l.offlineStart;
    return OfflineDialog(
      title:
          '${_series ? l.offlineBatch : l.offlineDownloads} · ${widget.item.displayTitle}',
      maxWidth: _series ? 580 : 480,
      onClose: _saving ? null : () => Navigator.pop(context),
      content: AbsorbPointer(
        absorbing: _saving,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 13,
          children: [
            if (_series) _episodes(l, existing) else _versions(l),
            _resources(l),
            Container(
              decoration: _surface(const Color(0x08FFFFFF), radius: 8),
              padding: _series
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 9)
                  : const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: _series
                  ? Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        Tooltip(
                          message: l.offlineSaveTo(root),
                          child: Text(
                            [l.offlineVersionPolicy, ?free].join(' · '),
                            style: _secondary,
                          ),
                        ),
                        Text(
                          selection,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      spacing: 8,
                      children: [
                        Expanded(child: _folderLabel(l, root)),
                        if (free != null)
                          Text(
                            free,
                            style: _secondary.copyWith(
                              color: blocked == null
                                  ? SealColors.success
                                  : offlineDanger,
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      notice: issue != null || _saveFailed
          ? InfoBar.warning(title: Text(issue ?? l.offlineDisk))
          : _saving || pending
          ? ProgressBar(semanticLabel: _saving ? start : l.offlineBatch)
          : null,
      actions: [
        Button(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const Key('startDownload'),
          onPressed: enabled ? () => _enqueue(selections, root) : null,
          child: Text(start),
        ),
      ],
    );
  }
}

const _caption = TextStyle(
  color: SealColors.textFaint,
  fontWeight: FontWeight.w600,
  fontSize: 11.5,
);
const _secondary = TextStyle(color: SealColors.textSecondary, fontSize: 11.5);

String _episodeBytes(int bytes) => bytes >= 1 << 30 && bytes < 1 << 40
    ? '${(bytes / (1 << 30)).toStringAsFixed(2)} GB'
    : formatBytes(bytes);

Widget _folderLabel(AppLocalizations l, String root) => Tooltip(
  message: root,
  child: Text(
    l.offlineSaveTo(root),
    style: _secondary,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  ),
);

BoxDecoration _surface(Color color, {double radius = 10}) => BoxDecoration(
  color: color,
  border: Border.all(color: offlineLine),
  borderRadius: BorderRadius.circular(radius),
);

Widget _optionCard(List<Widget> children) => Container(
  decoration: _surface(const Color(0x0AFFFFFF)),
  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
  child: DefaultTextStyle.merge(
    style: const TextStyle(fontSize: 12.5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: children,
    ),
  ),
);

final _pill = _pillStyle(false);
final _selectedPill = _pillStyle(true);
ButtonStyle _pillStyle(bool selected) => ButtonStyle(
  padding: const WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 11, vertical: 4),
  ),
  shape: WidgetStatePropertyAll(
    StadiumBorder(
      side: BorderSide(color: selected ? const Color(0x61FFFFFF) : offlineLine),
    ),
  ),
  textStyle: WidgetStatePropertyAll(
    TextStyle(
      fontSize: 12,
      height: 1.45,
      fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
    ),
  ),
  foregroundColor: WidgetStateProperty.resolveWith(
    (s) => s.isDisabled
        ? SealColors.textFaint
        : selected || s.isHovered
        ? SealColors.textPrimary
        : SealColors.textSecondary,
  ),
  backgroundColor: WidgetStateProperty.resolveWith(
    (s) => selected
        ? const Color(0xFF434955)
        : s.isPressed
        ? SealColors.glassSelected
        : s.isHovered
        ? SealColors.glassHover
        : const Color(0x0DFFFFFF),
  ),
);

Widget _checkRow({
  Key? key,
  required bool checked,
  required ValueChanged<bool?>? onChanged,
  required Widget child,
  Widget? trailing,
  EdgeInsets padding = EdgeInsets.zero,
}) => HoverButton(
  focusEnabled: false,
  onPressed: onChanged == null ? null : () => onChanged(!checked),
  builder: (context, states) => Container(
    padding: padding,
    color: states.isHovered && !states.isDisabled
        ? const Color(0x0DFFFFFF)
        : null,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        SizedBox.square(
          dimension: 16,
          child: Checkbox(key: key, checked: checked, onChanged: onChanged),
        ),
        Flexible(
          fit: trailing == null ? FlexFit.loose : FlexFit.tight,
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 12.5,
              color: onChanged == null
                  ? SealColors.textFaint
                  : SealColors.textPrimary,
            ),
            child: child,
          ),
        ),
        ?trailing,
      ],
    ),
  ),
);
