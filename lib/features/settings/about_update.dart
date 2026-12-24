part of 'about_settings.dart';

const _caption = TextStyle(fontSize: 12, color: SealColors.textSecondary);

class _UpdateRow extends ConsumerWidget {
  const _UpdateRow(this.release, this.check, this.open);
  final AvailableUpdate release;
  final VoidCallback check, open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final download = ref.watch(updateDownloadProvider);
    final asset = release.asset;
    final phase = download.phase;
    final initial =
        phase == UpdatePhase.available || phase == UpdatePhase.cancelled;
    Future<void> update() async {
      if (asset == null || ref.read(updateDownloadProvider).busy) return;
      if (!download.downloaded) {
        await ref.read(updateDownloadProvider.notifier).download();
      }
      if (!context.mounted ||
          !ref.read(updateDownloadProvider).downloaded ||
          ref.read(availableUpdateProvider).asData?.value?.asset != asset ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      Tooltip.dismissAllToolTips();
      await showDialog<void>(
        context: context,
        barrierColor: const Color(0x80000000),
        transitionBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        dismissWithEsc: false,
        builder: (_) => _UpdateDialog(asset),
      );
    }

    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: SealSpace.sm,
      runSpacing: SealSpace.sm,
      children: [
        if (phase == UpdatePhase.downloading)
          Button(
            onPressed: ref.read(updateDownloadProvider.notifier).cancel,
            child: Text(l.offlineCancel),
          )
        else if (download.busy)
          const SizedBox.square(
            dimension: 18,
            child: ProgressRing(strokeWidth: 2),
          )
        else ...[
          if (asset != null)
            FilledButton(
              onPressed: update,
              child: Text(
                initial || download.downloaded ? l.updateNow : l.retry,
              ),
            ),
          if (phase != UpdatePhase.ready)
            Button(onPressed: check, child: Text(l.aboutCheck)),
        ],
      ],
    );
    final status = initial || asset == null
        ? _available(l, phase, ref.watch(installModeProvider))
        : _DownloadProgress(asset, download, open);
    return Container(
      constraints: const BoxConstraints(minHeight: 74),
      padding: const EdgeInsets.symmetric(vertical: SealSpace.sm),
      alignment: Alignment.center,
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth <
              550 * MediaQuery.textScalerOf(context).scale(14) / 14) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: SealSpace.md,
              children: [status, actions],
            );
          }
          return Row(
            spacing: SealSpace.lg,
            children: [
              Expanded(child: status),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _available(AppLocalizations l, UpdatePhase phase, InstallMode? mode) {
    final parts = l.aboutAvailable(release.version, '\uFFFC').split('\uFFFC');
    final hint = switch (phase) {
      UpdatePhase.cancelled => l.updateCancelled,
      _ when mode == null => l.updateUnknownInstall,
      _ when release.asset == null => l.updateNoAsset,
      _ => l.updateAvailableHint,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 7,
        children: [
          Row(
            spacing: SealSpace.sm,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(BorderSide(color: _warning)),
                ),
                child: Icon(
                  FluentIcons.status_circle_exclamation,
                  size: 16,
                  color: _warning,
                ),
              ),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: parts.first),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: _link(l.aboutReleasePage, open),
                      ),
                      TextSpan(text: parts.last),
                    ],
                  ),
                  style: const TextStyle(color: SealColors.textPrimary),
                ),
              ),
            ],
          ),
          Text(hint, style: _caption.copyWith(fontSize: 13)),
        ],
      ),
    );
  }
}

class _DownloadProgress extends StatelessWidget {
  const _DownloadProgress(this.asset, this.download, this.open);
  final UpdateAsset asset;
  final UpdateDownload download;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final percent = 100 * download.received / asset.size;
    final rate = download.speed;
    final seconds = rate > 0
        ? ((asset.size - download.received) / rate).ceil()
        : 0;
    final remaining = seconds == 0
        ? l.updateEstimating
        : l.offlineTimeLeft(switch (seconds) {
            >= 3600 => l.durationHm(seconds ~/ 3600, seconds ~/ 60 % 60),
            >= 60 => l.offlineMinutesSeconds(seconds ~/ 60, seconds % 60),
            _ => l.settingsSeconds(seconds),
          });
    final active = download.phase == UpdatePhase.downloading;
    final ready = download.downloaded;
    final note = switch (download.phase) {
      UpdatePhase.downloading => '${percent.floor()}% · $remaining',
      UpdatePhase.verifying => l.updateVerifying,
      UpdatePhase.installing => l.updateInstalling,
      UpdatePhase.ready => l.updateSaved,
      UpdatePhase.storage => l.updateStorage,
      UpdatePhase.invalid => l.updateInvalid,
      UpdatePhase.networkChanged => l.updateNetworkChanged,
      UpdatePhase.blocked => l.updateBlocked,
      UpdatePhase.busy => l.updateBusy,
      UpdatePhase.launchFailed => l.updateLaunchFailed,
      _ => l.updateFailed,
    };
    final size =
        '${formatBytes(download.received)} / ${formatBytes(asset.size)}';
    final error = !download.busy && download.phase != UpdatePhase.ready;
    final heading = ready
        ? l.updateDownloaded(asset.version)
        : active
        ? l.updateDownload(asset.version)
        : 'Seal Player ${asset.version}';
    final progress = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: SealSpace.md,
          runSpacing: SealSpace.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              ready ? '✓ $heading' : heading,
              style: TextStyle(
                color: ready ? SealColors.success : SealColors.textPrimary,
              ),
            ),
            Text(
              active ? '${formatRate(rate)} · $size' : size,
              style: _caption,
            ),
          ],
        ),
        const SizedBox(height: SealSpace.md),
        ProgressBar(
          value: percent,
          strokeWidth: 6,
          activeColor: SealColors.textPrimary,
          backgroundColor: settingsHairline,
          semanticLabel: heading,
        ),
        const SizedBox(height: 7),
        if (error)
          Wrap(
            spacing: SealSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                note,
                style: const TextStyle(fontSize: 13, color: Color(0xFFEF9A9A)),
              ),
              _link(l.aboutReleasePage, open),
            ],
          )
        else
          Text(note, style: _caption),
      ],
    );
    if (!active) return Semantics(liveRegion: true, child: progress);
    return Tooltip(
      message: l.updateProxy,
      useMousePosition: false,
      style: TooltipThemeData(
        waitDuration: SealMotion.emphasis,
        preferBelow: true,
        verticalOffset: MediaQuery.textScalerOf(context).scale(42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        maxWidth: 290,
        decoration: BoxDecoration(
          color: const Color(0xFF252B36),
          border: Border.all(color: const Color(0xFF59616C)),
          borderRadius: BorderRadius.circular(SealRadius.md),
          boxShadow: kElevationToShadow[4],
        ),
      ),
      child: Builder(
        builder: (context) => Focus(
          onFocusChange: (focused) {
            if (!focused) {
              Tooltip.dismissAllToolTips();
              return;
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                context
                    .findAncestorStateOfType<TooltipState>()
                    ?.ensureTooltipVisible();
              }
            });
          },
          child: Builder(
            builder: (context) => FocusBorder(
              focused: Focus.of(context).hasFocus,
              child: progress,
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateDialog extends ConsumerWidget {
  const _UpdateDialog(this.asset);
  final UpdateAsset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final portable = asset.mode == InstallMode.portable;
    final busy =
        ref.watch(updateDownloadProvider).phase == UpdatePhase.installing;
    final downloads =
        ref.watch(offlineProvider.exists) &&
        ref
            .watch(offlineProvider)
            .values
            .any((row) => row.running || row.status == DownloadStatus.queued);
    final room = ref.watch(beaconProvider.exists)
        ? ref.watch(beaconProvider)
        : null;
    final boot = ref.watch(networkBootProvider);
    Future<void> install() async {
      if (ref.read(updateDownloadProvider).busy) return;
      await ref
          .read(updateDownloadProvider.notifier)
          .install((launch) => WindowController.quitForUpdate(context, launch));
      if (context.mounted) Navigator.pop(context);
    }

    const warning = TextStyle(color: _warning, fontSize: 12, height: 1.5);
    return Actions(
      actions: {
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) {
            if (!busy) Navigator.pop(context);
            return null;
          },
        ),
      },
      child: Padding(
        padding: const EdgeInsets.all(SealSpace.xl),
        child: ListenableBuilder(
          listenable: Listenable.merge([room, boot]),
          builder: (context, _) {
            final waiting =
                room?.busy == true ||
                boot?.busy == true ||
                boot?.phase == BootPhase.starting;
            return ContentDialog(
              constraints: const BoxConstraints(maxWidth: 480),
              style: ContentDialogThemeData(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 24, 24, 0),
                bodyPadding: EdgeInsetsDirectional.zero,
                titlePadding: const EdgeInsetsDirectional.only(
                  bottom: SealSpace.md,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF20252E),
                  border: Border.all(color: const Color(0xFF454C58)),
                  borderRadius: BorderRadius.circular(SealRadius.lg),
                  boxShadow: kElevationToShadow[8],
                ),
                titleStyle: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: SealColors.textPrimary,
                ),
                bodyStyle: const TextStyle(
                  fontSize: 14,
                  color: SealColors.textSecondary,
                  height: 1.65,
                ),
                actionsPadding: const EdgeInsetsDirectional.fromSTEB(
                  24,
                  22,
                  24,
                  24,
                ),
                actionsDecoration: const BoxDecoration(),
                actionThemeData: sealButtons,
              ),
              title: Wrap(
                spacing: SealSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(l.updateReady),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF59616C)),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      portable ? l.updatePortable : l.updateInstalled,
                      style: const TextStyle(
                        fontSize: 11,
                        color: SealColors.textSecondary,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: SealSpace.sm,
                  children: [
                    Text(
                      portable
                          ? l.updatePortablePrompt(asset.version)
                          : l.updateSetupPrompt(asset.version),
                    ),
                    Text(
                      portable ? l.updatePortableDetail : l.updateSetupDetail,
                    ),
                    if (portable) Text(l.updatePortableWarning, style: warning),
                    if (PlaybackSession.active != null)
                      Text(l.updateActivePlayback, style: warning),
                    if (downloads)
                      Text(l.updateActiveDownloads, style: warning),
                    if (room?.room != null)
                      Text(l.updateActiveRoom, style: warning),
                    if (waiting && !busy) Text(l.updateBusy, style: warning),
                  ],
                ),
              ),
              actions: [
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  children: [
                    Button(
                      autofocus: true,
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: Text(l.updateLater),
                    ),
                    FilledButton(
                      onPressed: busy || waiting ? null : install,
                      child: Text(busy ? l.updateInstalling : l.updateNow),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
