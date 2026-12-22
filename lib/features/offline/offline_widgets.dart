import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../servers/server_dialog.dart';
import '../settings/settings_widgets.dart';
import 'offline_manager.dart';
import 'offline_paths.dart';
import 'offline_record.dart';

String downloadMessage(AppLocalizations l, DownloadError error) =>
    switch (error) {
      DownloadError.disk => l.offlineDisk,
      DownloadError.space => l.offlineSpace,
      DownloadError.fat32 => l.offlineFat,
      DownloadError.unsupported => l.offlineUnsupported,
      DownloadError.invalid => l.offlineInvalid,
      DownloadError.size => l.offlineSizeError,
      DownloadError.network => l.offlineNetwork,
      DownloadError.source => l.offlineSource,
      DownloadError.busy => l.offlineBusy,
    };

String downloadState(AppLocalizations l, DownloadStatus status) =>
    switch (status) {
      DownloadStatus.queued => l.offlineQueued,
      DownloadStatus.downloading => l.offlineActive,
      DownloadStatus.reconnecting => l.offlineConnecting,
      DownloadStatus.paused => l.offlinePaused,
      DownloadStatus.verifying => l.offlineVerifying,
      DownloadStatus.failed => l.offlineFailed,
      DownloadStatus.completed => l.offlineDone,
      DownloadStatus.missing => l.offlineMissing,
    };

class OfflineButton extends ConsumerWidget {
  const OfflineButton({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(visibleDownloadsProvider);
    final tasks = rows
        .where((r) => r.running || r.status == DownloadStatus.queued)
        .toList();
    final alert = rows.any(
      (r) => r.status == DownloadStatus.failed || r.pending,
    );
    final label = AppLocalizations.of(context).offlineDownloads;
    return WindowRoundButton(
      label: tasks.isEmpty ? label : '$label (${tasks.length})',
      onPressed: onPressed,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const SizedBox.square(
            dimension: 36,
            child: Icon(FluentIcons.download, size: 17),
          ),
          if (tasks.isNotEmpty)
            SizedBox.square(
              dimension: 30,
              child: ProgressRing(
                strokeWidth: 2,
                value:
                    100 *
                    tasks.fold<double>(0, (a, r) => a + r.fraction) /
                    tasks.length,
              ),
            ),
          if (tasks.isNotEmpty || alert)
            Positioned(
              right: 1,
              top: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minHeight: 8, minWidth: 8),
                decoration: BoxDecoration(
                  color: SealColors.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: tasks.isEmpty
                    ? null
                    : Text(
                        '${tasks.length}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: SealColors.backgroundDeep,
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

class DiskSummary extends ConsumerWidget {
  const DiskSummary({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final used = ref
        .watch(visibleDownloadsProvider)
        .where((r) => r.status != DownloadStatus.missing)
        .fold<int>(0, (total, r) => total + r.bytes);
    final space = ref.watch(freeSpaceProvider);
    final free = space.hasError
        ? l.offlineDisk
        : space.value == null
        ? '…'
        : formatBytes(space.requireValue.free);
    return Text(
      '${l.offlineUsed} ${formatBytes(used)}   ·   ${l.offlineFree} $free',
      style: const TextStyle(color: SealColors.textSecondary),
    );
  }
}

Future<void> removeOffline(
  BuildContext context,
  OfflineManager manager,
  OfflineRecord row,
) async {
  final l = AppLocalizations.of(context);
  final missing = row.status == DownloadStatus.missing;
  final action = missing
      ? l.offlineRemove
      : row.done
      ? l.offlineDelete
      : l.offlineCancel;
  final approved = await showDialog<bool>(
    context: context,
    builder: (dialog) => ServerDialog(
      title: action,
      onClose: () => Navigator.pop(dialog),
      content: Text(
        [
          row.item.displayTitle,
          if (!missing)
            row.done ? l.offlineConfirmDelete : l.offlineConfirmCancel,
        ].join('\n'),
      ),
      actions: [
        Button(onPressed: () => Navigator.pop(dialog), child: Text(l.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(action),
        ),
      ],
    ),
  );
  if (approved != true) return;
  try {
    await manager.remove(row.id);
  } catch (e) {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => ServerDialog(
        title: action,
        onClose: () => Navigator.pop(dialog),
        content: Text(
          downloadMessage(l, e is DownloadError ? e : DownloadError.disk),
        ),
        actions: [
          Button(onPressed: () => Navigator.pop(dialog), child: Text(l.back)),
        ],
      ),
    );
  }
}

class DownloadTile extends ConsumerWidget {
  const DownloadTile(
    this.row, {
    super.key,
    this.compact = false,
    this.onNavigate,
  });
  final OfflineRecord row;
  final bool compact;
  final ValueChanged<VoidCallback>? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final manager = ref.read(offlineProvider.notifier);
    final missing = row.status == DownloadStatus.missing;
    final active = row.running || row.status == DownloadStatus.queued;
    final height = row.source.mediaStreams
        .where((s) => s.isVideo)
        .firstOrNull
        ?.height;
    final runtime = row.source.runTimeTicks ?? row.item.runTimeTicks ?? 0;
    final seen = row.localPlayed
        ? 1.0
        : runtime > 0
        ? (row.localPositionTicks / runtime).clamp(0.0, 1.0)
        : 0.0;
    final details = [
      if (!row.done || missing) downloadState(l, row.status),
      if (row.done) ...[
        row.serverName,
        if (height != null) '${height}p',
        ?row.source.container?.toUpperCase(),
        formatBytes(row.bytes),
      ] else ...[
        '${formatBytes(row.bytes)} / ${row.expectedBytes > 0 ? formatBytes(row.expectedBytes) : l.offlineUnknown}',
        if (row.status == DownloadStatus.downloading) formatRate(row.speed),
      ],
    ];
    final router = GoRouter.maybeOf(context);
    void play() => router?.push(offlinePlayPath(row.id));
    Widget action(String label, IconData icon, VoidCallback pressed) => Tooltip(
      message: label,
      child: IconButton(icon: Icon(icon, size: 16), onPressed: pressed),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 10,
            children: [
              if (row.done && !compact)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 68,
                    height: 96,
                    child: Image.file(
                      row.poster,
                      fit: BoxFit.cover,
                      cacheWidth: 180,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: SealColors.surface,
                        child: Icon(FluentIcons.video),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 5,
                  children: [
                    Text(
                      row.item.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: FluentTheme.of(context).typography.bodyStrong,
                    ),
                    Text(
                      details.join(' · '),
                      style: const TextStyle(
                        fontSize: 12,
                        color: SealColors.textSecondary,
                      ),
                    ),
                    if (!missing)
                      ProgressBar(
                        value: 100 * (row.done ? seen : row.fraction),
                      ),
                    if (row.done && !compact)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OfflineBadge(
                          row.pending ? l.offlinePending : l.offlineSynced,
                          positive: !row.pending,
                        ),
                      ),
                  ],
                ),
              ),
              if (row.status == DownloadStatus.completed)
                action(l.offlinePlay, FluentIcons.play, () {
                  if (onNavigate == null) {
                    play();
                  } else {
                    onNavigate!(play);
                  }
                }),
              if (!row.done)
                action(
                  active
                      ? l.offlinePause
                      : row.status == DownloadStatus.failed
                      ? l.retry
                      : l.offlineResume,
                  active ? FluentIcons.pause : FluentIcons.play,
                  () {
                    if (active) {
                      unawaited(manager.pause(row.id));
                    } else {
                      unawaited(manager.resume(row.id));
                    }
                  },
                ),
              if (!row.done || !compact)
                action(
                  missing
                      ? l.offlineRemove
                      : row.done
                      ? l.offlineDelete
                      : l.offlineCancel,
                  row.done ? FluentIcons.delete : FluentIcons.cancel,
                  () => removeOffline(context, manager, row),
                ),
            ],
          ),
          if (row.error case final error? when !missing)
            InfoBar.error(title: Text(downloadMessage(l, error))),
          if (row.done && !compact && !missing)
            Align(
              alignment: Alignment.centerRight,
              child: OpenFolderButton(row.dir),
            ),
        ],
      ),
    );
  }
}

class OfflineBadge extends StatelessWidget {
  const OfflineBadge(this.label, {super.key, this.positive = true});
  final String label;
  final bool positive;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: SealColors.glassHover,
      borderRadius: BorderRadius.circular(14),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 12,
        color: positive ? SealColors.success : SealColors.textPrimary,
      ),
    ),
  );
}

class OfflinePanel extends ConsumerWidget {
  const OfflinePanel({
    super.key,
    required this.onNavigate,
    required this.openCenter,
  });
  final ValueChanged<VoidCallback> onNavigate;
  final VoidCallback openCenter;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(visibleDownloadsProvider);
    final l = AppLocalizations.of(context);
    final recent =
        rows.where((r) => r.status == DownloadStatus.completed).toList()
          ..sort(newestFirst);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l.offlineDownloads,
                style: FluentTheme.of(context).typography.bodyStrong,
              ),
            ),
            PanelCloseButton(onPressed: () => Navigator.pop(context)),
          ],
        ),
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rows.isEmpty) Text(l.offlineEmpty),
                for (final row in rows.where((r) => !r.done))
                  DownloadTile(row, compact: true),
                if (recent.isNotEmpty)
                  Text(
                    l.offlineRecent,
                    style: FluentTheme.of(context).typography.caption,
                  ),
                for (final row in recent.take(3))
                  DownloadTile(row, compact: true, onNavigate: onNavigate),
              ],
            ),
          ),
        ),
        const Divider(),
        const DiskSummary(),
        Button(
          key: const Key('openOffline'),
          onPressed: openCenter,
          child: Row(
            children: [
              Expanded(child: Text(l.offlineOpen)),
              const Icon(FluentIcons.chevron_right, size: 12),
            ],
          ),
        ),
      ],
    );
  }
}

int newestFirst(OfflineRecord a, OfflineRecord b) =>
    (b.completedAt ?? b.createdAt).compareTo(a.completedAt ?? a.createdAt);
