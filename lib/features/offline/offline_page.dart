import 'dart:async';
import 'dart:math' show max;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart' show BackButton;
import '../beacon/beacon_panel.dart' show showDownloadRoom;
import '../settings/settings_widgets.dart';
import 'offline_controls.dart';
import 'offline_manager.dart';
import 'offline_paths.dart';
import 'offline_record.dart';
import 'offline_widgets.dart';

const _secondary = TextStyle(fontSize: 12, color: SealColors.textSecondary);

BoxDecoration _card(double radius, {Color color = offlineCard}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: offlineLine),
    );

class OfflinePage extends ConsumerStatefulWidget {
  const OfflinePage({super.key, this.tasks = false});
  final bool tasks;
  @override
  ConsumerState<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends ConsumerState<OfflinePage> {
  late bool _tasks = widget.tasks;
  bool _showHidden = false;
  String _query = '', _server = '';
  bool _syncing = false;
  final _expanded = <(String, String)>{};
  final _search = TextEditingController();
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(offlineProvider.notifier).checkFiles());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    try {
      await ref.read(offlineProvider.notifier).sync();
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _clear({bool resetServer = false}) => setState(() {
    _search.clear();
    _query = '';
    if (resetServer) _server = '';
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final rows = _showHidden
        ? ref.watch(offlineProvider).values
        : ref.watch(visibleDownloadsProvider);
    final pending = rows.where((r) => r.pending).length;
    final complete = rows.where((r) => r.done).toList()..sort(newestFirst);
    final active = downloadTasks(rows);
    final running = active.where((r) => r.running).length;
    final servers = {for (final row in complete) row.serverId: row.serverName};
    final server = servers.containsKey(_server) ? _server : '';
    final grouped = <(String, String?), List<OfflineRecord>>{};
    final titles = <(String, String?)>{};
    for (final row in complete) {
      final key = row.item.seriesId == null
          ? (row.id, null)
          : (row.serverId, row.item.seriesId);
      titles.add(key);
      if (server.isNotEmpty && row.serverId != server) continue;
      final title =
          '${row.item.seriesName ?? ''} ${row.item.displayTitle} ${row.item.name}';
      if (!title.toLowerCase().contains(_query)) continue;
      (grouped[key] ??= []).add(row);
    }
    final groups = grouped.values.toList();
    final summary = complete.isEmpty
        ? '0'
        : l.offlineSummary(titles.length, complete.length);
    final empty = _tasks ? active.isEmpty : groups.isEmpty;
    final filtered = !_tasks && complete.isNotEmpty;
    return ColoredBox(
      color: SealColors.settingsBackground,
      child: Column(
        children: [
          _Header(pending: pending, onSync: _syncing ? null : _sync),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _tabs(
                                  '${l.offlineDone} ($summary)',
                                  '${l.offlineActive} (${active.length})',
                                ),
                                _hiddenToggle(l),
                              ],
                            ),
                            if (!_tasks) _filters(l, server, servers),
                          ],
                        ),
                        _Storage(rows),
                        if (_tasks && !empty) _QueueActions(active),
                      ],
                    ),
                  ),
                ),
                if (empty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: OfflineEmpty(
                        _tasks
                            ? l.offlineNoTasks
                            : filtered
                            ? l.offlineNoResults
                            : l.offlineEmpty,
                        icon: filtered
                            ? FluentIcons.search
                            : FluentIcons.download,
                        action: filtered
                            ? Button(
                                style: offlineButtonStyle(),
                                onPressed: () => _clear(resetServer: true),
                                child: Text(l.offlineClearFilters),
                              )
                            : null,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    sliver: SliverList.separated(
                      itemCount: _tasks ? active.length : groups.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        if (_tasks) {
                          return DownloadTaskCard(
                            active[i],
                            key: ValueKey(active[i].id),
                            queueIndex: i - running + 1,
                          );
                        }
                        final first = groups[i].first;
                        final key = (
                          first.serverId,
                          first.item.seriesId ?? first.id,
                        );
                        final expanded = _expanded.contains(key);
                        return _MediaCard(
                          key: ValueKey(key),
                          copies: groups[i],
                          expanded: expanded,
                          toggle: () => setState(() {
                            if (expanded) {
                              _expanded.remove(key);
                            } else {
                              _expanded.add(key);
                            }
                          }),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs(String done, String active) {
    final compact = MediaQuery.sizeOf(context).width < 420;
    Widget tab(String label, bool tasks) {
      final selected = _tasks == tasks;
      return Flexible(
        flex: tasks ? 2 : 3,
        child: Semantics(
          selected: selected,
          button: true,
          child: HoverButton(
            onPressed: () {
              setState(() => _tasks = tasks);
              if (!tasks) {
                unawaited(ref.read(offlineProvider.notifier).checkFiles());
              }
            },
            builder: (_, states) => Container(
              height: 32,
              padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: selected
                    ? const Color(0xFF434955)
                    : states.isHovered
                    ? SealColors.glassHover
                    : null,
                border: states.isFocused
                    ? Border.all(color: SealColors.accent)
                    : selected
                    ? Border.all(color: const Color(0x54FFFFFF))
                    : null,
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 13.5,
                    height: 1.2,
                    color: selected ? Colors.white : SealColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const Key('offlineTabs'),
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: SealColors.glassTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: SealColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [tab(done, false), tab(active, true)],
      ),
    );
  }

  Widget _hiddenToggle(AppLocalizations l) {
    final label = _showHidden ? l.offlineHideHidden : l.offlineShowHidden;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        toggled: _showHidden,
        label: label,
        child: HoverButton(
          key: const Key('offlineToggleHidden'),
          onPressed: () => setState(() => _showHidden = !_showHidden),
          builder: (_, states) => Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _showHidden
                  ? const Color(0xFF434955)
                  : states.isHovered
                  ? SealColors.glassHover
                  : SealColors.glassTint,
              border: Border.all(
                color: states.isFocused
                    ? SealColors.accent
                    : _showHidden
                    ? const Color(0x54FFFFFF)
                    : SealColors.glassBorder,
              ),
            ),
            child: Icon(
              _showHidden ? FluentIcons.view : FluentIcons.hide,
              size: 15,
              color: _showHidden ? Colors.white : SealColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters(
    AppLocalizations l,
    String server,
    Map<String, String> servers,
  ) => SizedBox(
    width: 400,
    height: max(40, MediaQuery.textScalerOf(context).scale(20) + 12),
    child: Row(
      spacing: 10,
      children: [
        Expanded(
          flex: 5,
          child: TextBox(
            key: const Key('offlineSearch'),
            controller: _search,
            placeholder: l.offlineSearch,
            style: const TextStyle(fontSize: 14, color: SealColors.textPrimary),
            placeholderStyle: const TextStyle(
              fontSize: 14,
              color: SealColors.textFaint,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            prefix: const Padding(
              padding: EdgeInsets.only(left: 14),
              child: Icon(
                FluentIcons.search,
                size: 14,
                color: SealColors.textFaint,
              ),
            ),
            suffix: _search.text.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: OfflineIconButton(
                      key: const Key('offlineClearSearch'),
                      icon: FluentIcons.chrome_close,
                      label: l.clear,
                      onPressed: _clear,
                    ),
                  ),
            decoration: WidgetStateProperty.resolveWith(
              (states) => BoxDecoration(
                color: SealColors.glassTint,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: states.isFocused
                      ? SealColors.accent
                      : states.isHovered
                      ? const Color(0x66FFFFFF)
                      : SealColors.glassBorder,
                ),
              ),
            ),
            foregroundDecoration: const WidgetStatePropertyAll(
              BoxDecoration(border: Border()),
            ),
            onChanged: (s) => setState(() => _query = s.trim().toLowerCase()),
          ),
        ),
        Expanded(
          flex: 3,
          child: SizedBox.expand(
            child: ButtonTheme(
              data: ButtonThemeData(
                defaultButtonStyle: offlineButtonStyle(
                  radius: 20,
                  fontSize: 14,
                  vertical: 0,
                ),
              ),
              child: GlassCombo<String>(
                key: const Key('offlineServer'),
                value: server,
                isExpanded: true,
                items: [
                  ComboBoxItem(value: '', child: Text(l.offlineAll)),
                  for (final s in servers.entries)
                    ComboBoxItem(
                      value: s.key,
                      child: Text(
                        s.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) => setState(() => _server = id ?? ''),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Header extends ConsumerWidget {
  const _Header({required this.pending, required this.onSync});
  final int pending;
  final VoidCallback? onSync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final root = ref.watch(downloadRootProvider);
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    final stacked = width < 370 + 210 * scale;
    final icons = width < 440 + 540 * scale;
    Widget action(String label, IconData icon, VoidCallback? onPressed) => icons
        ? OfflineIconButton(icon: icon, label: label, onPressed: onPressed)
        : Button(
            style: offlineButtonStyle(),
            onPressed: onPressed,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [Icon(icon, size: 13), Text(label)],
            ),
          );
    final actions = ChromeControl(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (pending > 0)
            action('${l.offlineSync} ($pending)', FluentIcons.sync, onSync),
          OpenFolderButton(
            root,
            builder: (open) =>
                action(l.offlineOpenFolder, FluentIcons.folder_open, open),
          ),
          action(
            l.offlineSettings,
            FluentIcons.settings,
            () => context.push('/settings?tab=offline'),
          ),
        ],
      ),
    );
    final badge = OfflineBadge(
      l.offlineAvailable,
      color: SealColors.success,
      dot: true,
    );
    return WindowChromeDragArea(
      child: Container(
        padding: EdgeInsets.fromLTRB(
          stacked ? 12 : 20,
          SealSpace.md,
          SealSpace.browseInset(width),
          SealSpace.lg,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: offlineLine)),
        ),
        child: Column(
          spacing: 6,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: browseChromeHeight),
              child: Row(
                spacing: 10,
                children: [
                  if (context.canPop())
                    ChromeControl(child: BackButton(onPressed: context.pop)),
                  Expanded(
                    child: Row(
                      spacing: 10,
                      children: [
                        Flexible(
                          child: Text(
                            l.offlineCenter,
                            style: const TextStyle(
                              fontSize: 18,
                              color: SealColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!stacked) badge,
                      ],
                    ),
                  ),
                  if (!stacked) actions,
                  const ChromeControl(
                    child: SizedBox(
                      width: browseChromeButtonsWidth,
                      height: browseChromeHeight,
                    ),
                  ),
                ],
              ),
            ),
            if (stacked)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: badge),
                  actions,
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Storage extends ConsumerWidget {
  const _Storage(this.rows);
  final Iterable<OfflineRecord> rows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final root = ref.watch(downloadRootProvider);
    final space = ref.watch(freeSpaceProvider);
    final total = space.value?.total ?? 0;
    // Older files can live on another drive after changing the download root.
    final volume = space.value?.volume ?? p.rootPrefix(root);
    final used = offlineBytes(rows.where((r) => p.isWithin(volume, r.dir)));
    final usedLabel = Text(
      l.offlineStorage(formatBytes(used)),
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 12.5,
        color: SealColors.textPrimary,
      ),
    );
    final path = Tooltip(
      message: root,
      child: Text(
        root,
        style: _secondary,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final bar = OfflineProgress(
      total > 0 ? used / total : 0,
      key: const Key('offlineStorage'),
      height: 6,
    );
    final free = Text(
      space.hasError
          ? l.offlineDisk
          : l.offlineDiskFree(
              space.value == null ? '…' : formatBytes(space.requireValue.free),
            ),
      style: space.hasError
          ? _secondary.copyWith(color: offlineDanger)
          : _secondary,
      textAlign: TextAlign.end,
    );
    return Container(
      decoration: _card(11),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      child: LayoutBuilder(
        builder: (_, bounds) {
          if (bounds.maxWidth < MediaQuery.textScalerOf(context).scale(580) ||
              space.hasError) {
            return Column(
              spacing: 6,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [usedLabel, free],
                  ),
                ),
                bar,
                path,
              ],
            );
          }
          return Row(
            spacing: 14,
            children: [
              usedLabel,
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bounds.maxWidth * .36),
                child: path,
              ),
              Expanded(child: bar),
              free,
            ],
          );
        },
      ),
    );
  }
}

class _QueueActions extends ConsumerWidget {
  const _QueueActions(this.active);
  final List<OfflineRecord> active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final manager = ref.read(offlineProvider.notifier);
    final slots = ref.watch(prefDownloadSlots.provider);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(l.offlineQueueHint(slots), style: _secondary),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Button(
              style: offlineButtonStyle(),
              onPressed:
                  active.any(
                    (r) => r.running || r.status == DownloadStatus.queued,
                  )
                  ? manager.pauseAll
                  : null,
              child: Text(l.offlinePauseAll),
            ),
            Button(
              style: offlineButtonStyle(),
              onPressed:
                  active.any(
                    (r) =>
                        r.status == DownloadStatus.paused ||
                        r.status == DownloadStatus.failed,
                  )
                  ? () => manager.resumeAll(active)
                  : null,
              child: Text(l.offlineResumeAll),
            ),
          ],
        ),
      ],
    );
  }
}

int _episodeOrder(OfflineRecord a, OfflineRecord b) {
  final season = (a.item.parentIndexNumber ?? 0).compareTo(
    b.item.parentIndexNumber ?? 0,
  );
  return season != 0
      ? season
      : (a.item.indexNumber ?? 0).compareTo(b.item.indexNumber ?? 0);
}

String _episodeNumber(OfflineRecord row) {
  final n = row.item.indexNumber;
  return n == null ? '' : 'E${n.toString().padLeft(2, '0')}';
}

String _position(OfflineRecord row) =>
    Duration(seconds: row.localPositionTicks ~/ 10000000)
        .toString()
        .split('.')
        .first
        .padLeft(8, '0');

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    super.key,
    required this.copies,
    required this.expanded,
    required this.toggle,
  });
  final List<OfflineRecord> copies;
  final bool expanded;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final series = copies.first.item.seriesId != null;
    final episodes = series ? (copies.toList()..sort(_episodeOrder)) : copies;
    final playable = episodes.where(
      (r) => r.status == DownloadStatus.completed,
    );
    final unfinished = playable.where((r) => !r.localPlayed);
    final started = unfinished.where((r) => r.localPositionTicks > 0).toList()
      ..sort(
        (a, b) => (b.progressUpdatedAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.progressUpdatedAt?.millisecondsSinceEpoch ?? 0,
        ),
      );
    final resume = started.firstOrNull;
    final row =
        resume ??
        unfinished.firstOrNull ??
        playable.firstOrNull ??
        copies.first;
    final missing = row.status == DownloadStatus.missing;
    final pending = row.pending
        ? row
        : copies.where((r) => r.pending).firstOrNull;
    final time = row.source.runTimeTicks ?? row.item.runTimeTicks ?? 0;
    final progress = row.localPlayed
        ? 1.0
        : time > 0
        ? (row.localPositionTicks / time).clamp(0.0, 1.0)
        : 0.0;
    final spec = offlineSpec(row);
    final audio = row.source.mediaStreams.where((s) => s.isAudio).length;
    final meta = [
      l.offlineFrom(row.serverName),
      if (series) ...[
        ?row.item.seasonName,
        if (!expanded) l.offlineManageSeries,
      ] else ...[
        if (audio > 0) l.offlineAudio(audio),
        if (row.subtitles.isNotEmpty)
          l.offlineSubtitleCount(row.subtitles.length),
        if (row.localPlayed)
          l.offlineWatched
        else if (progress > 0)
          l.offlineEpisodeProgress((progress * 100).floor().toString()),
      ],
    ];
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 5,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              series ? row.item.seriesName ?? row.item.name : offlineTitle(row),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                color: SealColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (series)
              _chip(l.offlineSeries(playable.length))
            else if (spec.isNotEmpty)
              _chip(spec),
            if (!missing) _chip(formatBytes(offlineBytes(copies))),
            if (copies.any((r) => r.status == DownloadStatus.missing))
              _chip(l.offlineMissing, offlineDanger),
            if (pending != null)
              _chip(
                [
                  l.offlinePending,
                  if (series && pending.item.indexNumber != null)
                    _episodeNumber(pending),
                  if (pending.localPlayed)
                    l.offlineWatched
                  else if (pending.localPositionTicks > 0)
                    _position(pending),
                ].join(' · '),
                offlinePending,
              )
            else if (!missing)
              _chip(l.offlineSynced, SealColors.success),
          ],
        ),
        Text(
          meta.join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: _secondary,
        ),
        if (!missing && !series)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: OfflineProgress(
              progress,
              color: row.localPlayed
                  ? SealColors.success
                  : SealColors.textPrimary,
            ),
          ),
      ],
    );
    final actions = Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!missing)
          OfflinePlayAction(
            row,
            series && resume != null
                ? '${l.offlineContinue} ${_episodeNumber(row)}'.trimRight()
                : l.offlineLocalPlay,
          ),
        if (series)
          Button(
            style: offlineButtonStyle(horizontal: 10),
            onPressed: toggle,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                Text(expanded ? l.offlineCollapse : l.offlineExpand),
                Icon(
                  expanded ? FluentIcons.chevron_up : FluentIcons.chevron_down,
                  size: 10,
                ),
              ],
            ),
          )
        else
          _FileActions(row),
      ],
    );
    final narrow =
        MediaQuery.sizeOf(context).width <
        320 + MediaQuery.textScalerOf(context).scale(290);
    final card = Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: _card(12),
      child: Row(
        spacing: 14,
        children: [
          OfflinePoster(row),
          Expanded(
            child: narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [info, actions],
                  )
                : info,
          ),
          if (!narrow) actions,
        ],
      ),
    );
    if (!series) return card;
    return Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: toggle,
            excludeFromSemantics: true,
            child: card,
          ),
        ),
        if (expanded)
          Container(
            margin: const EdgeInsets.only(left: 24),
            decoration: _card(10, color: const Color(0xA6151A21)),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              spacing: 6,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, episode) in episodes.indexed) ...[
                  if (episode.item.seasonName != null &&
                      (i == 0 ||
                          episode.item.seasonId !=
                              episodes[i - 1].item.seasonId))
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(episode.item.seasonName!, style: _secondary),
                    ),
                  _EpisodeRow(
                    episode,
                    key: ValueKey(episode.id),
                    resume: episode == resume,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _chip(String label, [Color? color]) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      color: color?.withValues(alpha: .14) ?? const Color(0x14FFFFFF),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: color ?? SealColors.textSecondary,
        fontSize: 10.5,
      ),
    ),
  );
}

class _EpisodeRow extends StatefulWidget {
  const _EpisodeRow(this.row, {super.key, required this.resume});
  final OfflineRecord row;
  final bool resume;

  @override
  State<_EpisodeRow> createState() => _EpisodeRowState();
}

class _EpisodeRowState extends State<_EpisodeRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final l = AppLocalizations.of(context);
    final spec = offlineSpec(row);
    final missing = row.status == DownloadStatus.missing;
    final season = row.item.parentIndexNumber;
    final code = [
      if (season != null) 'S${season.toString().padLeft(2, '0')}',
      _episodeNumber(row),
    ].join();
    final details = [
      if (spec.isNotEmpty) spec,
      if (missing) l.offlineMissing else formatBytes(row.bytes),
      if (row.localPlayed)
        l.offlineWatched
      else if (row.localPositionTicks > 0)
        l.offlineWatchedTo(_position(row)),
      if (row.pending) l.offlinePending,
    ].join(' · ');
    final info = Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$code ${row.item.name}'.trimLeft(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            color: SealColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          details,
          style: _secondary.copyWith(
            fontSize: 11.5,
            color: missing ? offlineDanger : null,
          ),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        if (!missing)
          OfflinePlayAction(
            row,
            widget.resume ? l.offlineContinue : l.play,
            primary: widget.resume,
            compact: true,
          ),
        _FileActions(row),
      ],
    );
    final narrow = MediaQuery.sizeOf(context).width < 520;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        decoration: BoxDecoration(
          color: _hovered ? const Color(0x0DFFFFFF) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [info, actions],
              )
            : Row(
                spacing: 10,
                children: [
                  Expanded(child: info),
                  actions,
                ],
              ),
      ),
    );
  }
}

class _FileActions extends ConsumerStatefulWidget {
  const _FileActions(this.row);
  final OfflineRecord row;

  @override
  ConsumerState<_FileActions> createState() => _FileActionsState();
}

class _FileActionsState extends ConsumerState<_FileActions> {
  final _menu = FlyoutController();

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final row = widget.row;
    void remove() =>
        removeOffline(context, ref.read(offlineProvider.notifier), row);
    if (row.status == DownloadStatus.missing) {
      return OfflineIconButton(
        icon: FluentIcons.delete,
        label: l.offlineRemove,
        danger: true,
        onPressed: remove,
      );
    }
    return OpenFolderButton(
      row.dir,
      builder: (open) => FlyoutTarget(
        controller: _menu,
        child: OfflineIconButton(
          icon: FluentIcons.more,
          label: l.serverMore,
          onPressed: () => _menu.showChoices([
            MenuFlyoutItem(
              leading: const Icon(FluentIcons.people),
              text: Text(l.watchTogether),
              onPressed: () => showDownloadRoom(context, row),
            ),
            MenuFlyoutItem(
              leading: const Icon(FluentIcons.folder_open),
              text: Text(l.settingsOpenFolder),
              onPressed: open,
            ),
            const MenuFlyoutSeparator(),
            MenuFlyoutItem(
              leading: const Icon(FluentIcons.delete, color: offlineDanger),
              text: Text(l.offlineDelete),
              onPressed: remove,
            ),
          ], compact: true),
        ),
      ),
    );
  }
}
