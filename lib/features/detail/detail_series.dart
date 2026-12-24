// Series overview and season drill-in: the selected episode's season rail,
// season poster cards, and the episode list of one season with jump-to-episode.
import '../../core/widgets/content_placeholder.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter/rendering.dart' show RenderSliverFixedExtentList;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/section_rail.dart';
import '../servers/server_dialog.dart';
import 'detail_download.dart';
import 'detail_page.dart' show episodesProvider, formatRuntime, nextUpProvider;

/// Seasons of one series, shared by the overview cards.
final seriesSeasonsProvider = FutureProvider.autoDispose
    .family<List<BaseItem>, String>(
      (ref, seriesId) async =>
          (await ref.watch(embyProvider)?.getSeasons(seriesId))?.items ??
          const [],
      dependencies: [embyProvider],
    );

/// The most recently unfinished episode of [seriesId], from the server's
/// resume list (which is newest first).
final seriesResumeProvider = FutureProvider.autoDispose
    .family<BaseItem?, String>((ref, seriesId) async {
      final client = ref.watch(embyProvider);
      if (client == null) return null;
      final items = (await client.getResumeItems(
        parentId: seriesId,
        includeItemTypes: const ['Episode'],
      )).items;
      return items
          .where(
            (episode) =>
                episode.seriesId == null || episode.seriesId == seriesId,
          )
          .where(
            (episode) => (episode.userData?.playbackPositionTicks ?? 0) > 0,
          )
          .firstOrNull;
    }, dependencies: [embyProvider]);

typedef _StartTarget = ({BaseItem season, BaseItem? episode});

bool _isSpecialSeason(BaseItem season) {
  final name = season.name.toLowerCase();
  return season.indexNumber == 0 ||
      name.contains('special') ||
      name == '特别篇' ||
      name == '特别季';
}

/// Where an overview starts: the most recently unfinished episode, else the
/// next-up episode when there is viewing history, else the first regular
/// season and episode (Specials are skipped).
final initialTargetProvider = FutureProvider.autoDispose
    .family<_StartTarget?, String>(
      (ref, seriesId) async {
        final seasons = await ref.watch(seriesSeasonsProvider(seriesId).future);
        BaseItem? start;
        try {
          start = await ref.watch(seriesResumeProvider(seriesId).future);
          start ??= await ref.watch(nextUpProvider(seriesId).future);
        } catch (_) {
          // Without history the regular first episode below is still a fine start.
        }
        final found = start;
        if (found != null) {
          final season = seasons
              .where((season) => season.id == found.seasonId)
              .firstOrNull;
          if (season != null) return (season: season, episode: found);
        }
        final season =
            seasons.where((season) => !_isSpecialSeason(season)).firstOrNull ??
            seasons.firstOrNull;
        if (season == null) return null;
        return (season: season, episode: null);
      },
      dependencies: [
        seriesSeasonsProvider,
        seriesResumeProvider,
        nextUpProvider,
      ],
    );

/// Lets the page's own back button return to the overview before leaving the
/// series. The widget also intercepts the system back itself; a page only needs
/// this for its visible back control.
class SeriesDetailController extends ChangeNotifier {
  _SeriesDetailState? _state;
  BaseItem? _selection;

  /// Whether a season is open, i.e. [back] would go to the overview.
  bool get isSeasonOpen => _state?._season != null;

  /// The episode the overview's play button targets.
  BaseItem? get selection => _selection;

  void _changed() => notifyListeners();

  void _setSelection(BaseItem? episode) {
    if (identical(_selection, episode)) return;
    _selection = episode;
    _changed();
  }

  /// Returns to the season overview. False when already on the overview.
  bool back() {
    final state = _state;
    if (state == null || state._season == null) return false;
    state._backToOverview();
    return true;
  }
}

/// The whole series-specific part of the detail page. Overview shows the
/// selected season's episode rail and one poster card per season; opening a
/// season replaces them with its episodes and a back control.
class SeriesDetail extends ConsumerStatefulWidget {
  const SeriesDetail({
    super.key,
    required this.series,
    required this.controller,
  });

  final BaseItem series;
  final SeriesDetailController controller;

  @override
  ConsumerState<SeriesDetail> createState() => _SeriesDetailState();
}

class _SeriesDetailState extends ConsumerState<SeriesDetail> {
  static const _railCardWidth = 264.0;

  BaseItem? _season;
  BaseItem? _chosenSeason;
  bool _manualSelection = false;
  String? _highlightedId;
  String? _lastSelectedId;
  List<BaseItem>? _railEpisodes;
  final _episodeList = GlobalKey();
  final _railScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
    widget.controller.addListener(_selectionChanged);
  }

  @override
  void didUpdateWidget(SeriesDetail old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller._state = null;
      old.controller.removeListener(_selectionChanged);
      widget.controller._state = this;
      widget.controller.addListener(_selectionChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_selectionChanged);
    if (widget.controller._state == this) widget.controller._state = null;
    _railScroll.dispose();
    super.dispose();
  }

  void _selectionChanged() {
    if (!mounted) return;
    final id = widget.controller.selection?.id;
    final changed = id != _lastSelectedId;
    _lastSelectedId = id;
    setState(() {});
    if (changed) _revealSelection();
  }

  void _openSeason(BaseItem season) {
    final same = _chosenSeason?.id == season.id;
    setState(() {
      _season = season;
      _chosenSeason = season;
      _highlightedId = null;
    });
    if (!same) {
      _manualSelection = true;
      widget.controller._setSelection(null);
    }
    widget.controller._changed();
  }

  void _backToOverview() {
    setState(() {
      _season = null;
      _highlightedId = null;
    });
    widget.controller._changed();
  }

  void _select(BaseItem episode) {
    _manualSelection = true;
    widget.controller._setSelection(episode);
  }

  /// Scrolls the rail so the selected episode is on screen.
  void _revealSelection() {
    final id = widget.controller.selection?.id;
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_railScroll.hasClients) return;
      final episodes = _railEpisodes;
      if (episodes == null) return;
      final index = episodes.indexWhere((episode) => episode.id == id);
      if (index < 0) return;
      final position = _railScroll.position;
      final start = pageInset + index * (_railCardWidth + SealSpace.lg);
      final end = start + _railCardWidth;
      if (start >= position.pixels &&
          end <= position.pixels + position.viewportDimension) {
        return;
      }
      final target = (start - (position.viewportDimension - _railCardWidth) / 2)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      if (MediaQuery.disableAnimationsOf(context) ||
          (target - position.pixels).abs() > position.viewportDimension * 2) {
        _railScroll.jumpTo(target);
      } else {
        _railScroll.animateTo(
          target,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  /// Keeps the selection a member of the loaded list, and refreshes it to the
  /// newest copy so the header and the rail can never point at different data.
  void _ensureSelection(BaseItem season, List<BaseItem> episodes) {
    final selected = widget.controller.selection;
    final fresh = episodes
        .where((episode) => episode.id == selected?.id)
        .firstOrNull;
    final keepProgress =
        fresh != null &&
        fresh.userData?.played != true &&
        (fresh.userData?.playbackPositionTicks ?? 0) == 0 &&
        (selected?.userData?.playbackPositionTicks ?? 0) > 0;
    final firstRegular = episodes
        .where((episode) => episode.indexNumber != 0)
        .firstOrNull;
    final target = keepProgress
        ? selected
        : fresh ?? firstRegular ?? episodes.firstOrNull;
    if (identical(target, selected)) {
      _revealSelection();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _chosenSeason?.id != season.id ||
          _railEpisodes != episodes ||
          !identical(widget.controller.selection, selected)) {
        return;
      }
      widget.controller._setSelection(target);
    });
  }

  /// "Jump to episode": asks for a number, scrolls to it and flags the row.
  Future<void> _jumpToEpisode(List<BaseItem> episodes) async {
    final number = await showDialog<int>(
      context: context,
      builder: (_) => const _JumpToEpisodeDialog(),
    );
    if (number == null || !mounted || _season == null) return;
    final index = episodes.indexWhere(
      (episode) => episode.indexNumber == number,
    );
    if (index < 0) {
      showDialog<void>(
        context: context,
        builder: (context) => ServerDialog(
          title: AppLocalizations.of(context).jumpToEpisode,
          onClose: () => Navigator.pop(context),
          content: Text(AppLocalizations.of(context).episodeMissing(number)),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context).ok),
            ),
          ],
        ),
      );
      return;
    }
    final list =
        _episodeList.currentContext?.findRenderObject()
            as RenderSliverFixedExtentList?;
    if (list == null) return;
    setState(() => _highlightedId = episodes[index].id);
    final position = Scrollable.of(context).position;
    final top =
        list.constraints.precedingScrollExtent + index * list.itemExtent;
    final offset = (top - (position.viewportDimension - list.itemExtent) * .2)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context) ||
        (offset - position.pixels).abs() > position.viewportDimension * 2) {
      position.jumpTo(offset);
    } else {
      await position.animateTo(
        offset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final seasons = ref.watch(seriesSeasonsProvider(widget.series.id));
    final season = _season;
    final episodes = season == null
        ? null
        : ref.watch(
            episodesProvider((seriesId: widget.series.id, seasonId: season.id)),
          );
    return PopScope(
      canPop: season == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && season != null) _backToOverview();
      },
      child: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: season == null
                ? _overview(context, seasons)
                : _seasonHeader(context, season, episodes!),
          ),
          if (episodes?.value case final items? when items.isNotEmpty)
            SliverFixedExtentList.builder(
              key: _episodeList,
              itemExtent:
                  MediaQuery.textScalerOf(
                    context,
                  ).scale(108).clamp(108.0, double.infinity) +
                  28,
              itemCount: items.length,
              itemBuilder: (context, index) {
                final episode = items[index];
                return _EpisodeTile(
                  key: ValueKey(episode.id),
                  episode: episode,
                  series: widget.series,
                  highlighted: episode.id == _highlightedId,
                  onPressed: () => context.pushMedia(
                    itemPath(episode.id),
                    extra: episode,
                    returnToSeries: widget.series.id,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _overview(BuildContext context, AsyncValue<List<BaseItem>> seasons) {
    final series = widget.series;
    ref.listen(initialTargetProvider(series.id), (_, next) {
      if (_manualSelection ||
          next.isLoading ||
          next.hasError ||
          !next.hasValue) {
        return;
      }
      final target = next.requireValue;
      setState(() => _chosenSeason = target?.season);
      widget.controller._setSelection(target?.episode);
    });
    final chosen = _chosenSeason;
    return Padding(
      key: const ValueKey('series-overview'),
      padding: const EdgeInsets.only(bottom: SealSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (chosen != null) _chosenRail(context, series, chosen),
          ...switch (seasons) {
            AsyncValue(hasValue: true) => _seasonCards(
              context,
              seasons.requireValue,
            ),
            AsyncValue(hasError: true) => [
              SizedBox(
                height: 220,
                child: ErrorView(
                  error: seasons.error!,
                  onRetry: () =>
                      ref.invalidate(seriesSeasonsProvider(series.id)),
                ),
              ),
            ],
            _ => [
              const SizedBox(
                height: 220,
                child: SingleChildScrollView(
                  physics: NeverScrollableScrollPhysics(),
                  child: SkeletonRail(),
                ),
              ),
            ],
          },
        ],
      ),
    );
  }

  List<Widget> _seasonCards(BuildContext context, List<BaseItem> seasons) {
    final title = AppLocalizations.of(context).seasonCount(seasons.length);
    if (seasons.isEmpty) {
      final message = AppLocalizations.of(context).seasonsEmpty;
      return [
        SectionTitle(title),
        SizedBox(
          height: 180,
          child: EmptyView(message: message, icon: FluentIcons.video),
        ),
      ];
    }
    return [
      SectionTitle(title),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: pageInset),
        child: Wrap(
          spacing: SealSpace.lg,
          runSpacing: SealSpace.lg,
          children: [
            for (final season in seasons)
              SizedBox(
                key: ValueKey('season-${season.id}'),
                width: 148,
                height: MediaCard.heightFor(context, 148),
                child: MediaCard(
                  item: season,
                  onPressed: () => _openSeason(season),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _chosenRail(BuildContext context, BaseItem series, BaseItem season) {
    final episodes = ref.watch(
      episodesProvider((seriesId: series.id, seasonId: season.id)),
    );
    final height =
        MediaCard.heightFor(
          context,
          _railCardWidth,
          wide: true,
          episodeOverview: true,
        ) +
        SealSpace.lg;
    if (episodes.hasValue) {
      final items = episodes.requireValue;
      if (_railEpisodes != items) {
        _railEpisodes = items;
        warmMediaCards(
          ref,
          episodeArtworkBatch(items, widget.controller.selection?.id),
          wide: true,
          isCurrent: () => _season == null && _railEpisodes == items,
        );
      }
      if (!episodes.isLoading && !episodes.hasError) {
        _ensureSelection(season, items);
      }
    } else {
      _railEpisodes = null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(season.name, onSeeAll: () => _openSeason(season)),
        ...switch (episodes) {
          AsyncValue(hasValue: true) => [
            if (episodes.requireValue.isEmpty)
              SizedBox(
                height: height,
                child: EmptyView(
                  message: AppLocalizations.of(context).seasonEmpty,
                  icon: FluentIcons.video,
                ),
              )
            else
              _episodeRail(episodes.requireValue, height),
          ],
          AsyncValue(hasError: true) => [
            SizedBox(
              height: height,
              child: ErrorView(
                error: episodes.error!,
                onRetry: () => ref.invalidate(
                  episodesProvider((seriesId: series.id, seasonId: season.id)),
                ),
              ),
            ),
          ],
          _ => [SizedBox(height: height, child: const SkeletonLines())],
        },
      ],
    );
  }

  Widget _episodeRail(List<BaseItem> episodes, double height) {
    final selectedId = widget.controller.selection?.id;
    return SectionRail(
      scrollController: _railScroll,
      itemWidth: _railCardWidth,
      height: height,
      itemCount: episodes.length,
      itemBuilder: (context, index) {
        final episode = episodes[index];
        return SizedBox(
          key: ValueKey('rail-episode-${episode.id}'),
          width: _railCardWidth,
          child: _EpisodeCard(
            key: ValueKey('rail-card-${episode.id}'),
            episode: episode,
            selected: episode.id == selectedId,
            onSelected: () => _select(episode),
            onDetails: () => context.pushMedia(
              itemPath(episode.id),
              extra: episode,
              returnToSeries: widget.series.id,
            ),
          ),
        );
      },
    );
  }

  Widget _seasonHeader(
    BuildContext context,
    BaseItem season,
    AsyncValue<List<BaseItem>> episodes,
  ) {
    final provider = episodesProvider((
      seriesId: widget.series.id,
      seasonId: season.id,
    ));
    return Padding(
      key: ValueKey('season-${season.id}'),
      padding: const EdgeInsets.only(bottom: SealSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pageInset),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: SealSpace.xs,
              children: [
                HyperlinkButton(
                  onPressed: _backToOverview,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: SealSpace.xs,
                    children: [
                      const Icon(FluentIcons.back, size: 14),
                      Flexible(
                        child: Text(AppLocalizations.of(context).backToSeasons),
                      ),
                    ],
                  ),
                ),
                if (episodes.hasValue && episodes.requireValue.isNotEmpty)
                  HyperlinkButton(
                    key: const ValueKey('download-season'),
                    onPressed: () => showDownloads(
                      context,
                      ref,
                      widget.series,
                      season: season,
                    ),
                    child: Text(AppLocalizations.of(context).offlineSeason),
                  ),
                if (episodes.hasValue && episodes.requireValue.isNotEmpty)
                  HyperlinkButton(
                    key: const ValueKey('jump-episode'),
                    onPressed: () => _jumpToEpisode(episodes.requireValue),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: SealSpace.xs,
                      children: [
                        const Icon(FluentIcons.tag, size: 14),
                        Flexible(
                          child: Text(
                            AppLocalizations.of(context).jumpToEpisode,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              pageInset,
              SealSpace.sm,
              pageInset,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  season.name,
                  style: FluentTheme.of(context).typography.subtitle,
                ),
                if (episodes.hasValue)
                  Text(
                    _episodeCount(context, episodes.requireValue.length),
                    style: const TextStyle(color: SealColors.textSecondary),
                  ),
              ],
            ),
          ),
          if (!episodes.hasValue)
            SizedBox(
              height: 220,
              child: episodes.hasError
                  ? ErrorView(
                      error: episodes.error!,
                      onRetry: () => ref.invalidate(provider),
                    )
                  : const SkeletonLines(),
            )
          else if (episodes.requireValue.isEmpty)
            SizedBox(
              height: 220,
              child: EmptyView(
                message: AppLocalizations.of(context).seasonEmpty,
                icon: FluentIcons.video,
              ),
            ),
        ],
      ),
    );
  }

  String _episodeCount(BuildContext context, int count) =>
      AppLocalizations.of(context).episodeCount(count);
}

/// Same-season episodes other than [episode], for the bottom of an episode's page.
class SeasonSiblingsRow extends ConsumerWidget {
  const SeasonSiblingsRow({super.key, required this.episode});

  final BaseItem episode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seriesId = episode.seriesId;
    final seasonId = episode.seasonId;
    if (seriesId == null || seasonId == null) return const SizedBox.shrink();
    final provider = episodesProvider((seriesId: seriesId, seasonId: seasonId));
    ref.listen(provider, (previous, next) {
      final items = next.value;
      if (items != null && items != previous?.value) {
        warmMediaCards(
          ref,
          episodeArtworkBatch(items, episode.id),
          wide: true,
          isCurrent: () => ref.read(provider).value == items,
        );
      }
    });
    final siblings = [
      for (final sibling in ref.watch(provider).value ?? const <BaseItem>[])
        if (sibling.id != episode.id) sibling,
    ];
    return MediaRow(
      title: AppLocalizations.of(context).moreFromSeason,
      items: siblings,
      wide: true,
      episodeOverview: true,
      pager: true,
      pagerAlways: true,
    );
  }
}

/// Episode still, or the series artwork when the episode has none.
Widget _episodeImage(BaseItem episode, BaseItem series, {required int width}) {
  if (episode.primaryImageTag != null) {
    return EmbyImage(
      itemId: episode.id,
      tag: episode.primaryImageTag,
      width: width,
      icon: FluentIcons.video,
    );
  }
  if (episode.seriesId != null && episode.seriesPrimaryImageTag != null) {
    return EmbyImage(
      itemId: episode.seriesId,
      tag: episode.seriesPrimaryImageTag,
      width: width,
      icon: FluentIcons.video,
    );
  }
  if (series.primaryImageTag != null) {
    return EmbyImage(
      itemId: series.id,
      tag: series.primaryImageTag,
      width: width,
    );
  }
  return EmbyImage(
    itemId: null,
    tag: null,
    width: width,
    icon: FluentIcons.video,
  );
}

/// One selectable episode in the overview rail; selecting it does not leave the
/// page, the separate button opens the episode's own page.
class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    super.key,
    required this.episode,
    required this.selected,
    required this.onSelected,
    required this.onDetails,
  });

  final BaseItem episode;
  final bool selected;
  final VoidCallback onSelected;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: selected ? SealColors.glassSelected : null,
          border: Border.all(
            color: selected ? SealColors.accent : Colors.transparent,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(SealRadius.md),
        ),
        child: MediaCard(
          item: episode,
          wide: true,
          episodeOverview: true,
          onPressed: onSelected,
        ),
      ),
      Positioned(
        // Leave the opposite corner free for the optional rating.
        left: SealSpace.sm,
        bottom:
            MediaCard.textHeight(context, episodeOverview: true) + SealSpace.sm,
        child: Row(
          spacing: SealSpace.xs,
          children: [
            if (selected)
              Tooltip(
                message: AppLocalizations.of(context).play,
                child: IconButton(
                  key: ValueKey('episode-play-${episode.id}'),
                  icon: const Icon(FluentIcons.play_solid, size: 14),
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.all(SealSpace.xs),
                    ),
                    backgroundColor: WidgetStatePropertyAll(SealColors.scrim),
                    shape: WidgetStatePropertyAll(CircleBorder()),
                  ),
                  onPressed: () => context.pushMedia(
                    playPath(
                      episode.id,
                      startTicks: episode.userData?.playbackPositionTicks ?? 0,
                    ),
                  ),
                ),
              ),
            Tooltip(
              message: AppLocalizations.of(context).episodeDetails,
              child: IconButton(
                key: ValueKey('episode-details-${episode.id}'),
                icon: const Icon(FluentIcons.info, size: 14),
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(EdgeInsets.all(SealSpace.xs)),
                  backgroundColor: WidgetStatePropertyAll(SealColors.scrim),
                  shape: WidgetStatePropertyAll(CircleBorder()),
                ),
                onPressed: onDetails,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    super.key,
    required this.episode,
    required this.series,
    required this.highlighted,
    required this.onPressed,
  });

  final BaseItem episode;
  final BaseItem series;
  final bool highlighted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final data = episode.userData;
    final progress = (data?.playedPercentage ?? 0) / 100;
    return HoverButton(
      onPressed: onPressed,
      builder: (context, states) => FocusBorder(
        focused: states.isFocused,
        style: const FocusThemeData(
          borderRadius: BorderRadius.all(Radius.circular(SealRadius.md)),
        ),
        child: Container(
          margin: const EdgeInsets.fromLTRB(
            pageInset - SealSpace.sm,
            0,
            pageInset - SealSpace.sm,
            SealSpace.sm,
          ),
          padding: const EdgeInsets.all(SealSpace.sm),
          decoration: BoxDecoration(
            color: highlighted || states.isHovered
                ? SealColors.surfaceHigh
                : null,
            border: Border.all(
              color: highlighted ? SealColors.accent : SealColors.divider,
              width: highlighted ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(SealRadius.md),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              final width = (box.maxWidth * .34).clamp(0.0, 192.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: SealSpace.md,
                children: [
                  SizedBox(
                    width: width,
                    height: width * 9 / 16,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SealRadius.sm),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _episodeImage(episode, series, width: 480),
                          if (progress > 0 && progress < 1)
                            Align(
                              alignment: Alignment.bottomLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                child: const ColoredBox(
                                  color: SealColors.accent,
                                  child: SizedBox(
                                    height: 3,
                                    width: double.infinity,
                                  ),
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
                          [
                            if (episode.indexNumber != null)
                              '${episode.indexNumber}.',
                            episode.name,
                          ].join(' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: FluentTheme.of(context).typography.bodyStrong,
                        ),
                        if (episode.runTimeTicks != null ||
                            (data?.played ?? false))
                          Text(
                            [
                              if (episode.runTimeTicks != null)
                                formatRuntime(
                                  AppLocalizations.of(context),
                                  episode.runTimeTicks!,
                                ),
                              if (data?.played ?? false)
                                AppLocalizations.of(context).filterPlayed,
                            ].join('  ·  '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: SealColors.textSecondary,
                            ),
                          ),
                        if (episode.overview?.isNotEmpty ?? false)
                          Text(
                            episode.overview!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SealColors.textSecondary,
                              height: 1.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    FluentIcons.chevron_right,
                    size: 14,
                    color: SealColors.textFaint,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Episode number prompt for "Jump to episode".
class _JumpToEpisodeDialog extends StatefulWidget {
  const _JumpToEpisodeDialog();

  @override
  State<_JumpToEpisodeDialog> createState() => _JumpToEpisodeDialogState();
}

class _JumpToEpisodeDialogState extends State<_JumpToEpisodeDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _invalid = false;

  void _submit() {
    final number = int.tryParse(_controller.text);
    if (number == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, number);
  }

  @override
  Widget build(BuildContext context) => ServerDialog(
    title: AppLocalizations.of(context).jumpToEpisode,
    onClose: () => Navigator.pop(context),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: SealSpace.sm,
      children: [
        TextBox(
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) {
            if (_invalid) setState(() => _invalid = false);
          },
          key: const ValueKey('jump-episode-input'),
          controller: _controller,
          autofocus: true,
          onSubmitted: (_) => _submit(),
          placeholder: AppLocalizations.of(context).episodeNumber,
        ),
        if (_invalid)
          InfoBar.error(
            title: Text(AppLocalizations.of(context).episodeInvalid),
          ),
      ],
    ),
    actions: [
      Button(
        onPressed: () => Navigator.pop(context),
        child: Text(AppLocalizations.of(context).cancel),
      ),
      FilledButton(
        key: const ValueKey('jump-episode-go'),
        onPressed: _submit,
        child: Text(AppLocalizations.of(context).jump),
      ),
    ],
  );
}
