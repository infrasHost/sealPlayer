// Live TV: the channels of the current server, each with the programme on air now.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';

/// Not cached: the programme on air changes all the time.
final liveChannelsProvider = FutureProvider.autoDispose<List<BaseItem>>(
  (ref) async => await ref.watch(embyProvider)?.getLiveChannels() ?? const [],
  dependencies: [embyProvider],
);

final _programmeClock = StreamProvider.autoDispose<DateTime>(
  (_) => Stream.periodic(const Duration(minutes: 1), (_) => DateTime.now()),
);

class LivePage extends ConsumerWidget {
  const LivePage({super.key, required this.title});
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (ref.watch(embyProvider) == null) return const AccountUnavailable();
    ref.listen(_programmeClock, (previous, next) {
      final now = next.value;
      if (now == null || ModalRoute.isCurrentOf(context) == false) return;
      final channels = ref.read(liveChannelsProvider).value ?? const [];
      if (channels.any(
        (channel) => channel.currentProgram?.endDate?.isBefore(now) == true,
      )) {
        ref.invalidate(liveChannelsProvider);
      }
    });
    return BrowseDrilldown(
      title: title,
      child: AsyncItems(
        value: ref.watch(liveChannelsProvider),
        artwork: _channelLogo,
        placeholder: const LoadingView(wide: true),
        onRetry: () => ref.invalidate(liveChannelsProvider),
        builder: (channels) => channels.isEmpty
            ? EmptyView(message: l10n.liveEmpty, icon: FluentIcons.t_v_monitor)
            : LayoutBuilder(
                builder: (context, constraints) {
                  final inner = constraints.maxWidth - pageInset * 2;
                  final columns =
                      ((inner + SealSpace.lg) / (208 + SealSpace.lg))
                          .floor()
                          .clamp(1, 10);
                  final width =
                      (inner - SealSpace.lg * (columns - 1)) / columns;
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      pageInset,
                      0,
                      pageInset,
                      pageInset,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: SealSpace.lg,
                      mainAxisSpacing: SealSpace.lg,
                      mainAxisExtent:
                          MediaCard.heightFor(context, width, wide: true) +
                          SealSpace.md,
                    ),
                    itemCount: channels.length,
                    itemBuilder: (context, index) =>
                        _ChannelTile(channel: channels[index]),
                  );
                },
              ),
      ),
    );
  }
}

/// How far the programme that runs from [start] to [end] has got, from 0 to 1.
double programmeProgress(DateTime? start, DateTime? end, DateTime now) {
  if (start == null || end == null || !end.isAfter(start)) return 0;
  return (now.difference(start).inSeconds / end.difference(start).inSeconds)
      .clamp(0, 1)
      .toDouble();
}

EmbyImage _channelLogo(BaseItem channel) => EmbyImage(
  itemId: channel.id,
  tag: channel.primaryImageTag,
  width: 320,
  icon: FluentIcons.t_v_monitor,
  fit: BoxFit.contain,
);

class _ChannelTile extends ConsumerWidget {
  const _ChannelTile({required this.channel});
  final BaseItem channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final programme = channel.currentProgram;
    final progress = programmeProgress(
      programme?.startDate,
      programme?.endDate,
      ref.watch(_programmeClock).value ?? DateTime.now(),
    );
    return HoverButton(
      onPressed: () async {
        await context.pushMedia(playPath(channel.id));
        // What is on air has moved on while the user watched.
        if (context.mounted) ref.invalidate(liveChannelsProvider);
      },
      builder: (context, states) => FocusBorder(
        focused: states.isFocused,
        style: const FocusThemeData(
          borderRadius: BorderRadius.all(Radius.circular(SealRadius.md)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: states.isHovered
                      ? SealColors.surfaceHover
                      : SealColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(SealRadius.md),
                  border: Border.all(color: SealColors.divider),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      // Channel logos are drawn to their edges; give them air.
                      padding: const EdgeInsets.all(SealSpace.xl),
                      child: _channelLogo(channel),
                    ),
                    if (progress > 0)
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: FractionallySizedBox(
                          widthFactor: progress,
                          child: const ColoredBox(
                            color: SealColors.accent,
                            child: SizedBox(height: 3, width: double.infinity),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: MediaCard.textHeight(context) + SealSpace.md,
              child: Container(
                margin: const EdgeInsets.only(top: SealSpace.sm),
                padding: const EdgeInsets.fromLTRB(
                  SealSpace.sm,
                  SealSpace.xs,
                  SealSpace.sm,
                  SealSpace.xs,
                ),
                decoration: BoxDecoration(
                  color: SealColors.glassTint,
                  borderRadius: BorderRadius.circular(SealRadius.sm),
                  border: Border.all(color: SealColors.divider),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [?channel.channelNumber, channel.name].join('  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: SealColors.textPrimary,
                      ),
                    ),
                    if (programme != null)
                      Row(
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(
                              top: 3,
                              right: SealSpace.xs,
                            ),
                            child: SizedBox(
                              width: 5,
                              height: 5,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: SealColors.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Tooltip(
                              message: programme.name,
                              child: Text(
                                programme.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: SealColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
