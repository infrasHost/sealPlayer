import 'dart:async';
import 'dart:math';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/net/network_format.dart';
import '../../core/router/router.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart' show videoStreamBadge;
import '../settings/settings_widgets.dart';
import 'offline_controls.dart';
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
        .where((r) => !r.done && r.status != DownloadStatus.failed)
        .toList();
    final error = rows
        .where(
          (r) =>
              r.status == DownloadStatus.failed ||
              r.status == DownloadStatus.missing,
        )
        .firstOrNull;
    final pending = rows.any((r) => r.pending);
    final l = AppLocalizations.of(context);
    final count = tasks.length;
    final label = [
      l.offlineDownloads,
      if (count > 0)
        '($count)'
      else if (error != null)
        downloadState(l, error.status)
      else if (pending)
        l.offlinePending,
    ].join(' ');
    return Stack(
      clipBehavior: Clip.none,
      children: [
        WindowRoundButton(
          label: label,
          onPressed: onPressed,
          child: const Icon(FluentIcons.download, size: 17),
        ),
        if (count > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: const Key('offlineRing'),
                painter: _Ring(
                  tasks.fold<double>(0, (sum, row) => sum + row.fraction) /
                      count,
                  tasks.every((row) => row.status == DownloadStatus.paused),
                ),
              ),
            ),
          ),
        if (count > 0 || error != null || pending)
          Positioned(
            right: -2,
            top: -2,
            child: IgnorePointer(
              child: Container(
                key: Key(count > 0 ? 'offlineCount' : 'offlineAlert'),
                constraints: BoxConstraints(
                  minWidth: count > 0 ? 16 : 10,
                  minHeight: count > 0 ? 16 : 10,
                ),
                decoration: BoxDecoration(
                  color: count > 0
                      ? SealColors.textPrimary
                      : error != null
                      ? offlineDanger
                      : offlinePending,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF191D23),
                    width: 1.5,
                  ),
                ),
                child: count == 0
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(
                          '$count',
                          textAlign: TextAlign.center,
                          textScaler: TextScaler.noScaling,
                          style: const TextStyle(
                            fontSize: 10,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: SealColors.backgroundDeep,
                          ),
                        ),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.fraction, this.paused);
  final double fraction;
  final bool paused;

  @override
  void paint(Canvas canvas, Size size) {
    final circle = (Offset.zero & size).deflate(1);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x24FFFFFF);
    canvas.drawOval(circle, pen);
    // A round cap alone looks like a second notification at very low progress.
    final sweep = fraction * 2 * pi;
    if (sweep * circle.width / 2 < pen.strokeWidth) return;
    pen
      ..color = paused ? SealColors.textFaint : SealColors.textPrimary
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(circle, -pi / 2, sweep, false, pen);
  }

  @override
  bool shouldRepaint(_Ring old) =>
      old.fraction != fraction || old.paused != paused;
}

class OfflineProgress extends StatelessWidget {
  const OfflineProgress(
    this.fraction, {
    super.key,
    this.color = SealColors.textPrimary,
    this.height = 4,
  });
  final double fraction, height;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: Container(
      height: height,
      width: double.infinity,
      color: const Color(0x29FFFFFF),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : SealMotion.normal,
        tween: Tween(end: fraction.clamp(0, 1)),
        builder: (_, progress, fill) => FractionallySizedBox(
          widthFactor: progress,
          heightFactor: 1,
          child: fill,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(height),
          ),
        ),
      ),
    ),
  );
}

int offlineBytes(Iterable<OfflineRecord> records) => records
    .where((r) => r.status != DownloadStatus.missing)
    .fold(0, (total, r) => total + r.bytes);

class DiskSummary extends ConsumerWidget {
  const DiskSummary({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final used = offlineBytes(ref.watch(visibleDownloadsProvider));
    final space = ref.watch(freeSpaceProvider);
    final root = space.value?.volume ?? ref.watch<String>(downloadRootProvider);
    final drive = RegExp(
      r'^[a-zA-Z]:',
    ).firstMatch(root)?.group(0)?[0].toUpperCase();
    final free = space.value == null
        ? '…'
        : formatBytes(space.requireValue.free);
    return DefaultTextStyle.merge(
      style: const TextStyle(fontSize: 11.5, color: SealColors.textSecondary),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: 8,
        children: [
          Flexible(child: Text('${l.offlineUsed} ${formatBytes(used)}')),
          Flexible(
            child: Text(
              space.hasError
                  ? l.offlineDisk
                  : drive == null
                  ? l.offlineDiskFree(free)
                  : l.offlineDriveFree(drive, free),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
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
  final approved = await showOfflineDialog<bool>(
    context: context,
    builder: (dialog) => OfflineDialog(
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
    await manager.remove(row.id, confirmed: row);
  } catch (e) {
    if (!context.mounted) return;
    await showOfflineDialog<void>(
      context: context,
      builder: (dialog) => OfflineDialog(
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
                          color: row.pending
                              ? offlinePending
                              : SealColors.success,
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

String offlineSpec(OfflineRecord row, {bool compact = false}) {
  final video = row.source.mediaStreams.where((s) => s.isVideo).firstOrNull;
  if (video == null) return '';
  final badge = videoStreamBadge(video);
  if (compact && badge.isNotEmpty) return badge;
  return [
    badge,
    ?video.codec?.toUpperCase(),
  ].where((s) => s.isNotEmpty).join(' ');
}

String offlineTitle(OfflineRecord row) {
  final item = row.item;
  final year = item.productionYear;
  return item.type == 'Movie' && year != null
      ? '${item.name} ($year)'
      : item.displayTitle;
}

String? _remaining(AppLocalizations l, Iterable<OfflineRecord> rows, int rate) {
  if (rate <= 0) return null;
  var bytes = 0;
  for (final row in rows) {
    if (!row.running && row.status != DownloadStatus.queued) continue;
    if (row.expectedBytes <= 0) return null;
    bytes += max(0, row.expectedBytes - row.bytes);
  }
  if (bytes == 0) return null;
  final seconds = (bytes / rate).ceil();
  return l.offlineTimeLeft(switch (seconds) {
    >= 3600 => l.durationHm(seconds ~/ 3600, seconds ~/ 60 % 60),
    >= 60 => l.offlineMinutesSeconds(seconds ~/ 60, seconds % 60),
    _ => l.settingsSeconds(seconds),
  });
}

// Keep the relative order of queued records: the manager starts them in
// insertion order, including when a paused transfer rejoins the queue.
List<OfflineRecord> downloadTasks(Iterable<OfflineRecord> rows) => [
  ...rows.where((r) => r.running),
  ...rows.where((r) => r.status == DownloadStatus.queued),
  ...rows.where(
    (r) =>
        r.status == DownloadStatus.paused || r.status == DownloadStatus.failed,
  ),
];

class DownloadTaskCard extends ConsumerWidget {
  const DownloadTaskCard(
    this.row, {
    super.key,
    required this.queueIndex,
    this.compact = false,
  });
  final OfflineRecord row;
  final int queueIndex;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final manager = ref.read(offlineProvider.notifier);
    final queued = row.status == DownloadStatus.queued;
    final failed = row.status == DownloadStatus.failed;
    final downloading = row.status == DownloadStatus.downloading;
    final spec = offlineSpec(row);
    final size = row.expectedBytes > 0 ? formatBytes(row.expectedBytes) : null;
    final details = [
      if (queued) l.offlineWaiting,
      if (spec.isNotEmpty) spec,
      if (queued)
        ?size
      else if (size != null)
        '${formatBytes(row.bytes)} / $size (${(100 * row.fraction).floor()}%)'
      else
        formatBytes(row.bytes),
      if (!compact) row.serverName,
    ].join(' · ');
    final status = queued
        ? l.offlineQueuePosition(queueIndex)
        : downloading && row.speed > 0
        ? [
            formatRate(row.speed),
            if (!compact) ?_remaining(l, [row], row.speed),
          ].join(' · ')
        : downloadState(l, row.status);
    final style = TextStyle(
      color: SealColors.textSecondary,
      fontSize: compact ? 11 : 12,
    );
    final controls = Row(
      spacing: 2,
      children: [
        if (!queued || !compact)
          OfflineIconButton(
            label: row.running || queued
                ? l.offlinePause
                : failed
                ? l.retry
                : l.offlineResume,
            icon: row.running || queued
                ? FluentIcons.pause
                : failed
                ? FluentIcons.refresh
                : FluentIcons.play,
            onPressed: () => row.running || queued
                ? manager.pause(row.id)
                : manager.resume(row.id),
          ),
        OfflineIconButton(
          label: l.offlineCancel,
          icon: FluentIcons.chrome_close,
          danger: true,
          onPressed: () => removeOffline(context, manager, row),
        ),
      ],
    );
    return Opacity(
      opacity: queued ? .88 : 1,
      child: Container(
        padding: compact
            ? const EdgeInsets.symmetric(vertical: 10, horizontal: 11)
            : const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0x0DFFFFFF),
          border: Border.all(color: const Color(0x17FFFFFF)),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    row.item.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 12.5 : 13.5,
                      color: SealColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                controls,
              ],
            ),
            if (!queued)
              OfflineProgress(
                row.fraction,
                color: row.running
                    ? SealColors.textPrimary
                    : SealColors.textFaint,
              ),
            Row(
              spacing: 8,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(details, style: style)),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: compact ? 100 : 200),
                  child: Text(
                    status,
                    textAlign: TextAlign.end,
                    style: style.copyWith(
                      color: failed
                          ? offlineDanger
                          : !compact && downloading
                          ? SealColors.success
                          : null,
                    ),
                  ),
                ),
              ],
            ),
            if (row.error case final error?)
              InfoBar.error(title: Text(downloadMessage(l, error))),
          ],
        ),
      ),
    );
  }
}

class OfflinePoster extends StatelessWidget {
  const OfflinePoster(this.row, {super.key, this.small = false});
  final OfflineRecord row;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(small ? 5 : 7);
    final series = row.item.seriesId != null;
    return Container(
      width: small ? 34 : 52,
      height: small ? 48 : 74,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: series
              ? const [Color(0xFF5A4B7D), Color(0xFF1F192D)]
              : const [Color(0xFF3B5877), Color(0xFF16202C)],
        ),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.file(
        row.poster,
        fit: BoxFit.cover,
        cacheWidth: 156,
        errorBuilder: (_, _, _) => Icon(
          series ? FluentIcons.library : FluentIcons.video,
          size: small ? 14 : 19,
          color: const Color(0x90FFFFFF),
        ),
      ),
    );
  }
}

class OfflinePlayAction extends StatelessWidget {
  const OfflinePlayAction(
    this.row,
    this.label, {
    super.key,
    this.compact = false,
    this.primary = true,
    this.onNavigate,
  });
  final OfflineRecord row;
  final String label;
  final bool compact, primary;
  final ValueChanged<VoidCallback>? onNavigate;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    void play() => router?.push(offlinePlayPath(row.id));
    void open() => onNavigate == null ? play() : onNavigate!(play);
    final style = offlineButtonStyle(
      primary: primary,
      horizontal: compact ? 10 : 14,
      vertical: compact ? (primary ? 5 : 4) : 7,
      fontSize: compact ? 11.5 : 12.5,
    );
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Icon(FluentIcons.play_solid, size: compact ? 10 : 11),
        Text(label),
      ],
    );
    return primary
        ? FilledButton(style: style, onPressed: open, child: child)
        : Button(style: style, onPressed: open, child: child);
  }
}

class _Recent extends StatelessWidget {
  const _Recent(this.row, this.onNavigate);
  final OfflineRecord row;
  final ValueChanged<VoidCallback> onNavigate;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final spec = offlineSpec(row, compact: row.subtitles.isNotEmpty);
    final details = [
      if (spec.isNotEmpty) spec,
      formatBytes(row.bytes),
      if (row.subtitles.isNotEmpty)
        l.offlineSubtitleCount(row.subtitles.length),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
      child: Row(
        spacing: 9,
        children: [
          OfflinePoster(row, small: true),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  offlineTitle(row),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: SealColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          OfflinePlayAction(row, l.play, compact: true, onNavigate: onNavigate),
        ],
      ),
    );
  }
}

class OfflineEmpty extends StatelessWidget {
  const OfflineEmpty(
    this.title, {
    super.key,
    this.icon = FluentIcons.download,
    this.action,
  });
  final String title;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0x0DFFFFFF),
            border: Border.all(color: SealColors.glassBorder),
          ),
          child: Icon(icon, size: 21, color: SealColors.textSecondary),
        ),
        Text(
          title,
          style: const TextStyle(
            color: SealColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        action ??
            Text(
              AppLocalizations.of(context).offlineEmptyHint,
              style: const TextStyle(
                color: SealColors.textSecondary,
                fontSize: 12.5,
                height: 1.55,
              ),
              textAlign: TextAlign.center,
            ),
      ],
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
    final tasks = downloadTasks(rows);
    final running = tasks.where((r) => r.running);
    final runningCount = running.length;
    final missing = rows.any((r) => r.status == DownloadStatus.missing);
    final active = tasks
        .where((r) => r.running || r.status == DownloadStatus.queued)
        .length;
    final speed = running.fold<int>(0, (sum, r) => sum + r.speed);
    final time = _remaining(l, tasks, speed);
    const section = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: SealColors.textFaint,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 8,
          children: [
            Text(
              l.offlineDownloads,
              style: const TextStyle(
                fontSize: 14,
                color: SealColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: running.isNotEmpty
                    ? OfflineBadge(
                        '↓ ${formatRate(speed)}',
                        color: SealColors.success,
                      )
                    : tasks.any((r) => r.status == DownloadStatus.paused)
                    ? OfflineBadge(l.offlinePaused)
                    : null,
              ),
            ),
            OfflineIconButton(
              icon: FluentIcons.chrome_close,
              label: l.close,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (missing)
                  InfoBar.warning(title: Text(l.offlineMissing))
                else if (tasks.isEmpty && recent.isEmpty)
                  OfflineEmpty(l.offlineEmpty),
                if (tasks.isNotEmpty)
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          active == tasks.length
                              ? l.offlineRunning(active)
                              : l.offlineTasks(tasks.length),
                          style: section,
                        ),
                      ),
                      if (time != null)
                        Text(
                          time,
                          style: section.copyWith(
                            color: SealColors.textSecondary,
                          ),
                          textAlign: TextAlign.end,
                        ),
                    ],
                  ),
                for (final (index, row) in tasks.indexed)
                  DownloadTaskCard(
                    row,
                    key: ValueKey(row.id),
                    queueIndex: index - runningCount + 1,
                    compact: true,
                  ),
                if (recent.isNotEmpty) Text(l.offlineRecent, style: section),
                for (final row in recent.take((4 - tasks.length).clamp(1, 3)))
                  _Recent(row, onNavigate),
              ],
            ),
          ),
        ),
        const SizedBox(height: 1, child: ColoredBox(color: offlineLine)),
        const DiskSummary(),
        Button(
          key: const Key('openOffline'),
          onPressed: openCenter,
          style: offlineButtonStyle(
            fontSize: 13,
            vertical: 8,
            horizontal: 14,
            radius: 10,
          ),
          child: Row(
            spacing: 6,
            children: [
              const Icon(FluentIcons.library, size: 13),
              Expanded(child: Text(l.offlineOpen, textAlign: TextAlign.start)),
              const Icon(FluentIcons.chevron_right, size: 11),
            ],
          ),
        ),
      ],
    );
  }
}

int newestFirst(OfflineRecord a, OfflineRecord b) =>
    (b.completedAt ?? b.createdAt).compareTo(a.completedAt ?? a.createdAt);
