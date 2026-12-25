import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../features/beacon/beacon.dart';
import '../../features/network/network_panel.dart';
import '../../player/playback_session.dart';
import '../l10n/app_localizations.dart';
import '../net/network_boot.dart';
import '../net/network_profile.dart';
import '../theme/tokens.dart';
import '../widgets/glass_menu.dart';
import 'window_chrome.dart';

class NetworkButton extends ConsumerStatefulWidget {
  const NetworkButton({super.key, required this.onPressed, this.pill});
  final VoidCallback onPressed;
  final FlyoutController? pill;

  @override
  ConsumerState<NetworkButton> createState() => _NetworkButtonState();
}

class _NetworkButtonState extends ConsumerState<NetworkButton> {
  NetworkBoot? _observedBoot;
  VoidCallback? _releaseGroups;

  void _syncGroups(NetworkBoot? boot) {
    final observe =
        boot?.phase == BootPhase.ready &&
        boot?.profile?.mode == NetworkMode.subscription;
    if (identical(_observedBoot, boot) && observe == (_releaseGroups != null)) {
      return;
    }
    _releaseGroups?.call();
    _observedBoot = boot;
    _releaseGroups = observe ? boot!.observeGroups() : null;
  }

  @override
  void dispose() {
    _releaseGroups?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boot = ref.watch(networkBootProvider);
    final l = AppLocalizations.of(context);
    Widget button() {
      _syncGroups(boot);
      final mode = boot?.profile?.mode ?? NetworkMode.direct;
      final color = networkColor(boot);
      final status = boot?.busy == true
          ? l.netSwitching
          : networkStatus(l, boot);
      final label = '${l.netSwitchTitle} · $status';
      final icon = _StatusIcon(
        icon: networkIcon(mode),
        color: mode != NetworkMode.subscription && color == SealColors.success
            ? null
            : color,
      );
      if (widget.pill == null) {
        return WindowRoundButton(
          label: label,
          onPressed: widget.onPressed,
          child: icon,
        );
      }
      return WindowGlass(
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: HoverButton(
            onPressed: widget.onPressed,
            builder: (context, states) => Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              child: AnimatedContainer(
                key: const Key('networkPill'),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : SealMotion.fast,
                curve: Curves.easeOut,
                height: browseChromeHeight,
                // Keep native drag exclusions stable as the mode changes.
                width: 108,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: states.isFocused
                        ? SealColors.accent
                        : Colors.transparent,
                  ),
                  color: states.isPressed
                      ? SealColors.glassSelected
                      : states.isHovered
                      ? SealColors.glassHover
                      : Colors.transparent,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    if (boot?.busy == true &&
                        !MediaQuery.disableAnimationsOf(context))
                      const SizedBox.square(
                        dimension: 14,
                        child: ProgressRing(strokeWidth: 1.8),
                      )
                    else
                      icon,
                    Flexible(
                      child: Text(
                        networkLabel(l, mode),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    FlyoutChevron(widget.pill!),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (boot == null) return button();
    return ListenableBuilder(listenable: boot, builder: (_, _) => button());
  }
}

class BeaconButton extends StatelessWidget {
  const BeaconButton({super.key, required this.onPressed, this.player});
  final VoidCallback onPressed;
  final PlaybackSession? player;
  @override
  Widget build(BuildContext context) => BeaconStatus(
    builder: (label, color, pulse, link) {
      final l = AppLocalizations.of(context);
      final (icon, linkColor, description) = switch (link) {
        BeaconLink.inRoom => (Icons.link, SealColors.success, l.beaconLinkRoom),
        BeaconLink.idle => (
          Icons.link,
          SealColors.ratingStar,
          l.beaconLinkReady,
        ),
        BeaconLink.offline => (
          Icons.link_off,
          SealColors.star,
          l.beaconLinkDown,
        ),
      };
      return Stack(
        clipBehavior: Clip.none,
        children: [
          WindowRoundButton(
            label: player == null ? '${l.watchTogether} · $description' : label,
            onPressed: onPressed,
            child: _StatusIcon(
              icon: FluentIcons.people,
              color: player == null && color == SealColors.success
                  ? null
                  : color,
              pulse: pulse,
            ),
          ),
          if (player == null)
            Positioned(
              right: -2,
              bottom: -2,
              child: IgnorePointer(
                child: Container(
                  width: 16,
                  height: 16,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF191D23),
                    border: Border.all(
                      color: const Color(0xFF191D23),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(icon, size: 12, color: linkColor),
                ),
              ),
            ),
        ],
      );
    },
    player: player,
  );
}

class BeaconStatus extends ConsumerWidget {
  const BeaconStatus({super.key, required this.builder, this.player});
  final Widget Function(String label, Color? color, bool pulse, BeaconLink link)
  builder;
  final PlaybackSession? player;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final beacon = ref.watch(beaconProvider);
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: beacon,
      builder: (_, _) {
        final room = beacon.room;
        if (room == null) {
          final status = beacon.waiting
              ? l.roomWaitingDecision
              : beacon.signingIn
              ? l.roomAuthorizing
              : beacon.busy
              ? l.roomConnecting
              : beacon.signedIn
              ? l.roomSignedIn
              : l.roomSignedOut;
          return builder(
            '${l.watchTogether} · $status',
            beacon.busy
                ? SealColors.accent
                : beacon.notice == null
                ? null
                : SealColors.ratingStar,
            beacon.busy,
            beacon.link,
          );
        }
        return ListenableBuilder(
          listenable: room,
          builder: (_, _) {
            final session = player?.room == room ? player : null;
            final status = switch (room) {
              _ when !room.ready => l.roomReconnecting,
              _ when room.error != null || session?.roomProblem != null =>
                l.roomSyncProblem,
              _ when room.request != null => l.roomRequest,
              _ when session?.requestSent == true => l.roomSent,
              _ when session?.waitingForGroup == true => l.roomWaiting,
              _ when room.expires - room.now < 300000 => l.roomRenew,
              _ => l.roomOnline,
            };
            return builder(
              '${l.roomLive(room.code)} · $status',
              status == l.roomOnline
                  ? SealColors.success
                  : SealColors.ratingStar,
              !room.ready,
              beacon.link,
            );
          },
        );
      },
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({
    required this.icon,
    required this.color,
    this.pulse = false,
  });
  final IconData icon;
  final Color? color;
  final bool pulse;
  @override
  Widget build(BuildContext context) {
    final dot = Container(
      height: 9,
      width: 9,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(width: 1.5, color: const Color(0xFF191D23)),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, size: 17),
        if (color != null)
          Positioned(
            top: -4,
            right: -4,
            child: pulse && !MediaQuery.disableAnimationsOf(context)
                ? RepeatingAnimationBuilder<double>(
                    animatable: Tween<double>(
                      begin: .45,
                      end: 1,
                    ).chain(CurveTween(curve: Curves.easeInOut)),
                    duration: SealMotion.pulse,
                    repeatMode: RepeatMode.reverse,
                    builder: (context, value, child) =>
                        Opacity(opacity: value, child: child),
                    child: dot,
                  )
                : dot,
          ),
      ],
    );
  }
}
