// Detail page for a movie, an episode or a series (which adds season tabs and episodes).
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/emby/models/media_stream.dart';
import '../../core/emby/ticks.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../trakt/trakt.dart';

final itemProvider = FutureProvider.autoDispose.family<BaseItem, String>(
  (ref, id) => ref.watch(embyProvider)!.getItem(id),
);

final _seasonsProvider = FutureProvider.autoDispose.family<List<BaseItem>, String>(
  (ref, seriesId) async => (await ref.watch(embyProvider)!.getSeasons(seriesId)).items,
);

final episodesProvider = FutureProvider.autoDispose.family<List<BaseItem>, ({String seriesId, String seasonId})>(
  (ref, season) async =>
      (await ref.watch(embyProvider)!.getEpisodes(season.seriesId, seasonId: season.seasonId)).items,
);

final _similarProvider = FutureProvider.autoDispose.family<List<BaseItem>, String>(
  (ref, id) async => (await ref.watch(embyProvider)!.getSimilar(id, limit: 16)).items,
);

/// The episode a series' play button starts: the next unwatched one, else the first.
final nextUpProvider = FutureProvider.autoDispose.family<BaseItem?, String>((ref, seriesId) async {
  final client = ref.watch(embyProvider)!;
  final next = (await client.getNextUp(seriesId: seriesId, limit: 1)).items.firstOrNull;
  return next ?? (await client.getEpisodes(seriesId)).items.firstOrNull;
});

String formatRuntime(AppLocalizations l10n, int ticks) {
  final minutes = ticksToDuration(ticks).inMinutes;
  return minutes >= 60 ? l10n.durationHm(minutes ~/ 60, minutes % 60) : l10n.durationM(minutes.clamp(1, 59));
}

class DetailPage extends ConsumerWidget {
  const DetailPage({super.key, required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(itemProvider(itemId));
    if (!item.hasValue) {
      return Stack(
        children: [
          item.hasError
              ? ErrorView(error: item.error!, onRetry: () => ref.invalidate(itemProvider(itemId)))
              : const LoadingView(),
          Positioned(top: SealSpace.lg, left: SealSpace.lg, child: BackButton(onPressed: context.pop)),
        ],
      );
    }
    return _Detail(item: item.requireValue);
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.item});
  final BaseItem item;

  Future<void> _toggle(WidgetRef ref, Future<void> Function() change) async {
    await change();
    ref.invalidate(itemProvider(item.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    final client = ref.watch(embyProvider)!;
    final isSeries = item.type == 'Series';
    final isEpisode = item.type == 'Episode';
    final data = item.userData;
    final toPlay = isSeries ? ref.watch(nextUpProvider(item.id)).value : item;
    final resumeTicks = toPlay?.userData?.playbackPositionTicks ?? 0;
    final meta = [
      if (isEpisode) episodeCode(item),
      if (item.productionYear != null) '${item.productionYear}',
      if (item.runTimeTicks != null) formatRuntime(l10n, item.runTimeTicks!),
      if (item.officialRating?.isNotEmpty ?? false) item.officialRating!,
      if (item.communityRating != null) '★ ${item.communityRating!.toStringAsFixed(1)}',
    ].join('  ·  ');
    final similar = ref.watch(_similarProvider(item.id)).value ?? const [];
    final backdropHeight = (MediaQuery.sizeOf(context).height * .58).clamp(340.0, 520.0);

    final header = SizedBox(
      height: backdropHeight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.hasBackdrop)
            EmbyImage(
              itemId: item.id,
              tag: item.backdropImageTag,
              type: 'Backdrop',
              width: 1920,
              alignment: Alignment.topCenter,
            )
          else if (item.parentBackdropItemId != null)
            // Episodes borrow the series backdrop; the server resolves it without a tag.
            EmbyImage(
              itemId: item.parentBackdropItemId,
              tag: '',
              type: 'Backdrop',
              width: 1920,
              alignment: Alignment.topCenter,
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x59202020), Color(0xB3202020), SealColors.background],
                stops: [0, .55, 1],
              ),
            ),
          ),
          Positioned(top: SealSpace.lg, left: SealSpace.lg, child: BackButton(onPressed: context.pop)),
          Padding(
            padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, SealSpace.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (!isEpisode) ...[
                  SizedBox(
                    width: 168,
                    height: 252,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 24, offset: Offset(0, 8))],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(SealRadius.md),
                        child: EmbyImage(itemId: item.id, tag: item.primaryImageTag),
                      ),
                    ),
                  ),
                  const SizedBox(width: SealSpace.xl),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isEpisode && item.seriesId != null)
                        HyperlinkButton(
                          style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
                          onPressed: () => context.push(itemPath(item.seriesId!)),
                          child: Text(item.seriesName ?? ''),
                        ),
                      Text(
                        item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: typography.title?.copyWith(height: 1.2),
                      ),
                      const SizedBox(height: SealSpace.sm),
                      if (meta.isNotEmpty) Text(meta, style: const TextStyle(color: SealColors.textSecondary)),
                      if (item.genres.isNotEmpty) ...[
                        const SizedBox(height: SealSpace.xs),
                        Text(
                          item.genres.take(4).join(' / '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: SealColors.textSecondary),
                        ),
                      ],
                      const SizedBox(height: SealSpace.lg),
                      Row(
                        spacing: SealSpace.sm,
                        children: [
                          FilledButton(
                            onPressed: toPlay == null
                                ? null
                                : () => context.push(playPath(toPlay.id, startTicks: resumeTicks)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: SealSpace.sm, vertical: 2),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: SealSpace.sm,
                                children: [
                                  const Icon(FluentIcons.play_solid, size: 12),
                                  Text([
                                    resumeTicks > 0 ? l10n.resume : l10n.play,
                                    if (isSeries && toPlay != null) episodeCode(toPlay),
                                  ].join(' ')),
                                ],
                              ),
                            ),
                          ),
                          if (toPlay != null && resumeTicks > 0)
                            Button(
                              onPressed: () => context.push(playPath(toPlay.id)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(l10n.playFromStart),
                              ),
                            ),
                          Tooltip(
                            message: (data?.isFavorite ?? false) ? l10n.favoriteRemove : l10n.favoriteAdd,
                            child: IconButton(
                              icon: Icon(
                                (data?.isFavorite ?? false) ? FluentIcons.heart_fill : FluentIcons.heart,
                                size: 16,
                                color: (data?.isFavorite ?? false) ? SealColors.star : null,
                              ),
                              onPressed: () => _toggle(
                                ref,
                                () => client.setFavorite(item.id, !(data?.isFavorite ?? false)),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: (data?.played ?? false) ? l10n.markUnplayed : l10n.markPlayed,
                            child: IconButton(
                              icon: Icon(
                                FluentIcons.check_mark,
                                size: 16,
                                color: (data?.played ?? false) ? SealColors.accent : null,
                              ),
                              onPressed: () {
                                final played = !(data?.played ?? false);
                                if (played) ref.read(traktProvider.notifier).watched(item);
                                _toggle(ref, () => client.setPlayed(item.id, played));
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: SealSpace.xxl),
      children: [
        header,
        if (item.overview?.isNotEmpty ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(pageInset, SealSpace.lg, pageInset, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: SelectableText(item.overview!, style: const TextStyle(height: 1.65)),
              ),
            ),
          ),
        if (isSeries) _Seasons(seriesId: item.id),
        if (item.mediaSources.isNotEmpty) ...[
          SectionTitle(l10n.sectionMediaInfo),
          for (final source in item.mediaSources)
            _MediaInfo(source: source, showName: item.mediaSources.length > 1),
        ],
        MediaRow(title: l10n.sectionCast, items: [for (final person in item.people) person.toBaseItem()]),
        MediaRow(title: l10n.sectionSimilar, items: similar),
      ],
    );
  }
}

class _Seasons extends ConsumerStatefulWidget {
  const _Seasons({required this.seriesId});
  final String seriesId;

  @override
  ConsumerState<_Seasons> createState() => _SeasonsState();
}

class _SeasonsState extends ConsumerState<_Seasons> {
  String? _seasonId;

  @override
  Widget build(BuildContext context) {
    final seasons = ref.watch(_seasonsProvider(widget.seriesId)).value;
    if (seasons == null || seasons.isEmpty) return const SizedBox(height: SealSpace.xl);
    // Opens on the first season that still has something to watch.
    final seasonId = _seasonId ??
        (seasons.where((s) => (s.userData?.unplayedItemCount ?? 0) > 0).firstOrNull ?? seasons.first).id;
    final provider = episodesProvider((seriesId: widget.seriesId, seasonId: seasonId));
    final episodes = ref.watch(provider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(pageInset, SealSpace.xxl, pageInset, SealSpace.md),
          child: Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [
              for (final season in seasons)
                ToggleButton(
                  checked: season.id == seasonId,
                  onChanged: (_) => setState(() => _seasonId = season.id),
                  child: Text(season.name),
                ),
            ],
          ),
        ),
        if (episodes.hasValue)
          for (final episode in episodes.requireValue) _EpisodeTile(episode: episode)
        else
          SizedBox(
            height: 160,
            child: episodes.hasError
                ? ErrorView(error: episodes.error!, onRetry: () => ref.invalidate(provider))
                : const LoadingView(),
          ),
      ],
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({required this.episode});
  final BaseItem episode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final data = episode.userData;
    final progress = (data?.playedPercentage ?? 0) / 100;
    return HoverButton(
      onPressed: () => context.push(itemPath(episode.id)),
      builder: (context, states) => FocusBorder(
        focused: states.isFocused,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: pageInset - SealSpace.sm),
          padding: const EdgeInsets.all(SealSpace.sm),
          decoration: BoxDecoration(
            color: states.isHovered ? SealColors.surfaceHigh : null,
            borderRadius: BorderRadius.circular(SealRadius.md),
          ),
          child: Row(
            spacing: SealSpace.lg,
            children: [
              SizedBox(
                width: 192,
                height: 108,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(SealRadius.sm),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      EmbyImage(itemId: episode.id, tag: episode.primaryImageTag, width: 480),
                      if (progress > 0 && progress < 1)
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: SealSpace.xs,
                  children: [
                    Text(
                      [if (episode.indexNumber != null) '${episode.indexNumber}.', episode.name].join(' '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FluentTheme.of(context).typography.bodyStrong,
                    ),
                    Text(
                      [
                        if (episode.runTimeTicks != null) formatRuntime(l10n, episode.runTimeTicks!),
                        if (data?.played ?? false) l10n.filterPlayed,
                      ].join('  ·  '),
                      style: const TextStyle(fontSize: 12, color: SealColors.textSecondary),
                    ),
                    if (episode.overview?.isNotEmpty ?? false)
                      Text(
                        episode.overview!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: SealColors.textSecondary, height: 1.5),
                      ),
                  ],
                ),
              ),
              Tooltip(
                message: l10n.play,
                child: IconButton(
                  icon: const Icon(FluentIcons.play_solid, size: 14),
                  onPressed: () => context.push(
                    playPath(episode.id, startTicks: data?.playbackPositionTicks ?? 0),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The facts about one version of the file: container, size, bitrate and every stream.
class _MediaInfo extends StatelessWidget {
  const _MediaInfo({required this.source, required this.showName});
  final MediaSourceInfo source;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String streams(bool Function(MediaStream stream) test) => [
          for (final stream in source.mediaStreams)
            if (test(stream)) stream.displayTitle ?? stream.label,
        ].join('\n');
    final rows = {
      l10n.mediaFile: [
        if (source.container != null) source.container!.toUpperCase(),
        if (source.size != null) '${(source.size! / (1 << 30)).toStringAsFixed(2)} GB',
        if (source.bitrate != null) '${(source.bitrate! / 1e6).toStringAsFixed(1)} Mbps',
      ].join('  ·  '),
      l10n.mediaVideo: streams((s) => s.isVideo),
      l10n.mediaAudio: streams((s) => s.isAudio),
      l10n.mediaSubtitles: streams((s) => s.isSubtitle),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(pageInset, 0, pageInset, SealSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.sm,
        children: [
          if (showName && source.name != null)
            Text(source.name!, style: FluentTheme.of(context).typography.bodyStrong),
          for (final row in rows.entries)
            if (row.value.isNotEmpty)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 88,
                    child: Text(row.key, style: const TextStyle(color: SealColors.textSecondary)),
                  ),
                  Expanded(child: SelectableText(row.value, style: const TextStyle(height: 1.5))),
                ],
              ),
        ],
      ),
    );
  }
}
