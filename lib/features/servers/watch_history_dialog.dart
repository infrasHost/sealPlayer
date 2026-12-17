import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/watch_history.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/smooth_scroll.dart';
import 'login_page.dart' show ServerText;

Future<void> showWatchHistory(BuildContext context, Server server) =>
    showDialog<void>(
      context: context,
      builder: (_) =>
          AccountScope(accountId: server.id, child: _HistoryDialog(server)),
    );

class _HistoryDialog extends ConsumerStatefulWidget {
  const _HistoryDialog(this.server);
  final Server server;

  @override
  ConsumerState<_HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends ConsumerState<_HistoryDialog> {
  bool _busy = false;
  String? _message;

  Future<void> _sync() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final count = await ref
          .read(watchHistoryProvider.notifier)
          .sync(widget.server.id);
      if (mounted) {
        _message = count == 0
            ? context.text('没有更新的记录', 'History is up to date')
            : context.text('已更新 $count 条记录', 'Updated $count');
      }
    } on Object {
      if (mounted) {
        _message = context.text(
          '同步失败，已保留本机记录',
          'Sync failed. Local history is unchanged.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove([BaseItem? item]) async {
    final labels = AppLocalizations.of(context);
    final clear = item == null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => ContentDialog(
        title: Text(
          clear
              ? context.text(
                  '清空此账号的本机观看历史？',
                  'Clear local history for this account?',
                )
              : context.text('删除这条本机记录？', 'Delete this local entry?'),
        ),
        content: Text(
          context.text(
            '不会更改 Emby 或 Trakt。下次手动同步时，Emby 上的记录会重新导入。',
            'Emby and Trakt will stay unchanged. The next manual sync can restore entries from Emby.',
          ),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.pop(dialog),
            child: Text(labels.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              clear
                  ? context.text('清空', 'Clear')
                  : context.text('删除', 'Delete'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final history = ref.read(watchHistoryProvider.notifier);
    setState(() => _message = null);
    try {
      if (clear) {
        await history.clearAccount(widget.server.id);
      } else {
        await history.remove(widget.server.id, item.id);
      }
    } on Object {
      if (mounted) {
        setState(
          () => _message = context.text(
            '删除失败，请重试',
            'Could not delete. Try again.',
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final server = widget.server;
    final rows = ref.watch(accountHistoryProvider(server.id));
    final title = context.text('观看历史', 'Watch history');
    void close() => Navigator.pop(context);
    final grid = rows.isEmpty
        ? Center(
            child: Text(context.text('暂无本机观看记录', 'No local watch history')),
          )
        : LayoutBuilder(
            builder: (context, box) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              return SmoothScroll(
                child: GridView.builder(
                  padding: const EdgeInsets.all(SealSpace.xs),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: box.maxWidth >= 800 ? 2 : 1,
                    crossAxisSpacing: SealSpace.md,
                    mainAxisSpacing: SealSpace.md,
                    mainAxisExtent: 60 + 88 * scale.clamp(1, double.infinity),
                  ),
                  itemCount: rows.length,
                  itemBuilder: (context, index) => _HistoryCard(
                    key: ValueKey('history.${rows[index].id}'),
                    item: rows[index],
                    onRemove: _busy ? null : () => _remove(rows[index]),
                  ),
                ),
              );
            },
          );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SealSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1056, maxHeight: 744),
          child: WindowGlass(
            radius: 20,
            child: Padding(
              padding: const EdgeInsets.all(SealSpace.lg),
              child: Column(
                spacing: SealSpace.md,
                children: [
                  Row(
                    spacing: SealSpace.md,
                    children: [
                      Expanded(
                        child: Text(
                          '$title  ·  ${server.displayName} · ${server.username}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FluentTheme.of(context).typography.subtitle,
                        ),
                      ),
                      Tooltip(
                        message: labels.close,
                        child: IconButton(
                          icon: const Icon(FluentIcons.chrome_close, size: 14),
                          onPressed: close,
                        ),
                      ),
                    ],
                  ),
                  Expanded(child: grid),
                  if (_message != null)
                    Semantics(liveRegion: true, child: Text(_message!)),
                  Row(
                    spacing: SealSpace.sm,
                    children: [
                      Tooltip(
                        message: context.text(
                          '清空本机观看历史',
                          'Clear local history',
                        ),
                        child: IconButton(
                          icon: const Icon(FluentIcons.delete, size: 16),
                          onPressed: rows.isEmpty || _busy ? null : _remove,
                        ),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Button(
                            onPressed: _busy ? null : _sync,
                            child: _busy
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: ProgressRing(strokeWidth: 2),
                                  )
                                : Text(
                                    context.text('同步', 'Sync'),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                          ),
                        ),
                      ),
                      FilledButton(onPressed: close, child: Text(labels.close)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({super.key, required this.item, required this.onRemove});
  final BaseItem item;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context);
    final data = item.userData!;
    final duration = item.runTimeTicks ?? 0;
    final start = data.playbackPositionTicks;
    final progress = data.played
        ? 100.0
        : data.playedPercentage ??
              (duration > 0 ? start * 100 / duration : 0.0);
    final resume = start > 0 && (duration <= 0 || start < duration);
    final episode = item.type == 'Episode';
    final series =
        episode && item.seriesId != null && item.seriesPrimaryImageTag != null;
    final secondary = episode
        ? [
            episodeCode(item),
            if (item.seriesName != null) item.name,
          ].where((text) => text.isNotEmpty).join(' - ')
        : item.productionYear?.toString() ?? '';
    final date = DateFormat(
      'MM-dd HH:mm',
    ).format(data.lastPlayedDate!.toLocal());
    final metadata = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.sm,
      children: [
        Text(
          episode ? item.seriesName ?? item.name : item.name,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: SealColors.textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (secondary.isNotEmpty)
          Text(secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
        Row(
          spacing: SealSpace.xs,
          children: [
            const Icon(FluentIcons.calendar, size: 12),
            Flexible(
              child: Text(
                date,
                style: const TextStyle(fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        ProgressBar(
          value: progress.clamp(0, 100),
          strokeWidth: 3,
          backgroundColor: SealColors.glassBorder,
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxWidth < 330;
        return Stack(
          children: [
            Positioned.fill(
              child: HoverButton(
                onPressed: () {
                  Navigator.pop(context);
                  openItem(context, item);
                },
                builder: (context, states) => FocusBorder(
                  focused: states.isFocused,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(SealRadius.lg),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ExcludeSemantics(
                          child: EmbyImage.card(
                            item,
                            wide: true,
                            fallback: const ColoredBox(
                              color: SealColors.surfaceHigh,
                            ),
                          ),
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Color(0xFA11151A),
                                Color(0xD911151A),
                                Color(0x6411151A),
                              ],
                              stops: [0, 0.48, 1],
                            ),
                          ),
                        ),
                        if (states.isHovered)
                          const ColoredBox(color: SealColors.glassHover),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            compact ? 6 : 12,
                            12,
                            48,
                            12,
                          ),
                          child: Row(
                            spacing: compact ? 6 : 16,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  SealRadius.md,
                                ),
                                child: SizedBox(
                                  width: compact ? 54 : 82,
                                  height: compact ? 81 : 123,
                                  child: EmbyImage(
                                    itemId: series ? item.seriesId : item.id,
                                    tag: series
                                        ? item.seriesPrimaryImageTag
                                        : item.primaryImageTag,
                                    width: 180,
                                  ),
                                ),
                              ),
                              Expanded(child: metadata),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: SealSpace.sm,
              top: SealSpace.sm,
              child: Tooltip(
                message: context.text('删除本机记录', 'Delete local entry'),
                child: IconButton(
                  onPressed: onRemove,
                  icon: const Icon(FluentIcons.delete, size: 14),
                ),
              ),
            ),
            Positioned(
              right: SealSpace.sm,
              bottom: SealSpace.sm,
              child: Tooltip(
                message: resume ? labels.resume : labels.play,
                child: IconButton(
                  icon: const Icon(FluentIcons.play_solid, size: 16),
                  onPressed: () {
                    Navigator.pop(context);
                    context.pushMedia(
                      playPath(item.id, startTicks: resume ? start : 0),
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
