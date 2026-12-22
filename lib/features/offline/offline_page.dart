import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/glass_menu.dart';
import '../../core/widgets/media.dart' show SealHeader;
import '../../core/widgets/panel_segments.dart';
import '../settings/settings_widgets.dart';
import 'offline_controls.dart';
import 'offline_manager.dart';
import 'offline_paths.dart';
import 'offline_record.dart';
import 'offline_widgets.dart';

class OfflinePage extends ConsumerStatefulWidget {
  const OfflinePage({super.key, this.tasks = false});
  final bool tasks;
  @override
  ConsumerState<OfflinePage> createState() => _OfflinePageState();
}

class _OfflinePageState extends ConsumerState<OfflinePage> {
  late bool _tasks = widget.tasks;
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

  Widget _group(List<OfflineRecord> copies) {
    final row = copies.first;
    final series = row.item.seriesId;
    if (series == null) return DownloadTile(row);
    final key = (row.serverId, series);
    final expanded = _expanded.contains(key);
    copies.sort((a, b) {
      final season = (a.item.parentIndexNumber ?? 0).compareTo(
        b.item.parentIndexNumber ?? 0,
      );
      return season != 0
          ? season
          : (a.item.indexNumber ?? 0).compareTo(b.item.indexNumber ?? 0);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Button(
          onPressed: () => setState(() {
            if (expanded) {
              _expanded.remove(key);
            } else {
              _expanded.add(key);
            }
          }),
          child: Row(
            spacing: 10,
            children: [
              Icon(
                expanded ? FluentIcons.chevron_down : FluentIcons.chevron_right,
                size: 12,
              ),
              Expanded(child: Text(row.item.seriesName ?? row.item.name)),
              Flexible(
                child: Text(row.serverName, overflow: TextOverflow.ellipsis),
              ),
              Text('${copies.length}'),
            ],
          ),
        ),
        if (expanded)
          for (final (index, copy) in copies.indexed) ...[
            if (copy.item.seasonName != null &&
                (index == 0 ||
                    copies[index - 1].item.seasonId != copy.item.seasonId))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  copy.item.seasonName!,
                  style: FluentTheme.of(context).typography.bodyStrong,
                ),
              ),
            DownloadTile(copy, key: ValueKey(copy.id)),
          ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final manager = ref.read(offlineProvider.notifier);
    final rows = ref.watch(visibleDownloadsProvider);
    final pending = rows.where((r) => r.pending).length;
    final complete = rows.where((r) => r.done).toList()..sort(newestFirst);
    final active = rows.where((r) => !r.done).toList();
    final root = ref.watch(downloadRootProvider);
    final servers = {for (final row in complete) row.serverId: row.serverName};
    final server = servers.containsKey(_server) ? _server : '';
    final grouped = <(String, String?), List<OfflineRecord>>{};
    for (final row in complete) {
      if (server.isNotEmpty && row.serverId != server) continue;
      final title =
          '${row.item.seriesName ?? ''} ${row.item.displayTitle} ${row.item.name}'
              .toLowerCase();
      if (!title.contains(_query)) continue;
      final key = row.item.seriesId == null
          ? (row.id, null)
          : (row.serverId, row.item.seriesId);
      (grouped[key] ??= []).add(row);
    }
    final groups = grouped.values.toList();
    final theme = FluentTheme.of(context);
    return FluentTheme(
      data: theme.copyWith(
        scaffoldBackgroundColor: SealColors.settingsBackground,
        micaBackgroundColor: SealColors.settingsBackground,
      ),
      child: ScaffoldPage(
        padding: EdgeInsets.zero,
        header: SealHeader(
          windowBar: true,
          title: l.offlineCenter,
          trailing: OfflineBadge(
            l.offlineAvailable,
            color: SealColors.success,
            dot: true,
          ),
        ),
        content: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          children: [
            SelectableText(root),
            const SizedBox(height: 6),
            const DiskSummary(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (pending > 0)
                  FilledButton(
                    onPressed: _syncing ? null : _sync,
                    child: Text('${l.offlineSync} ($pending)'),
                  )
                else
                  Button(onPressed: null, child: Text(l.offlineSync)),
                OpenFolderButton(root),
              ],
            ),
            const SizedBox(height: 20),
            PanelSegments(
              labels: [
                '${l.offlineDone}  ${complete.length}',
                '${l.offlineActive}  ${active.length}',
              ],
              selected: _tasks ? 1 : 0,
              onChanged: (i) {
                setState(() => _tasks = i == 1);
                if (i == 0) unawaited(manager.checkFiles());
              },
            ),
            const SizedBox(height: 16),
            if (_tasks)
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  Button(
                    onPressed:
                        active.any(
                          (r) => r.running || r.status == DownloadStatus.queued,
                        )
                        ? manager.pauseAll
                        : null,
                    child: Text(l.offlinePauseAll),
                  ),
                  Button(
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
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 196,
                    child: GlassCombo<String>(
                      key: const Key('offlineServer'),
                      isExpanded: true,
                      value: server,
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
                  SizedBox(
                    width: 280,
                    child: TextBox(
                      key: const Key('offlineSearch'),
                      controller: _search,
                      placeholder: l.offlineSearch,
                      onChanged: (s) =>
                          setState(() => _query = s.trim().toLowerCase()),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),
            if (_tasks ? active.isEmpty : groups.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    _tasks
                        ? l.offlineNoTasks
                        : complete.isEmpty
                        ? l.offlineEmpty
                        : l.offlineNoResults,
                  ),
                ),
              ),
            for (var i = 0; i < (_tasks ? active.length : groups.length); i++)
              Container(
                key: ValueKey(_tasks ? active[i].id : groups[i].first.id),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xff151a21),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xff30353d)),
                ),
                child: _tasks ? DownloadTile(active[i]) : _group(groups[i]),
              ),
          ],
        ),
      ),
    );
  }
}
