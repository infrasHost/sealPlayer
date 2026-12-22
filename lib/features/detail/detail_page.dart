// Movie, episode and series details.
import 'dart:async';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/emby/ticks.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/library_prefs.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/content_motion.dart';
import '../../core/widgets/content_placeholder.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/film_backdrop.dart';
import '../../core/router/window_chrome.dart';
import '../../core/widgets/media_title.dart';
import '../../core/widgets/smooth_scroll.dart';
import '../servers/server_editor.dart';
import '../trakt/trakt.dart';
import '../search/search_page.dart' show notifyFavoriteChanged;
import '../../player/player_prefs.dart';
import '../../player/playback_logic.dart'
    show PlaybackSelection, chooseSource, formatPosition;
import '../home/home_page.dart' show resumeProvider;
import 'detail_summary.dart';
import 'detail_sections.dart';
import 'detail_playback.dart';
import 'detail_series.dart';
import 'detail_download.dart';

final itemProvider = FutureProvider.autoDispose.family<BaseItem, String>((
  ref,
  id,
) {
  final client = ref.watch(embyProvider);
  if (client == null) throw const AccountUnavailableException();
  return client.getItem(id);
}, dependencies: [embyProvider]);

final _previewSources = FutureProvider.autoDispose
    .family<List<MediaSourceInfo>, String>(
      (ref, id) async =>
          await ref.watch(embyProvider)?.previewSources(id) ?? const [],
      dependencies: [embyProvider],
    );

final episodesProvider = FutureProvider.autoDispose
    .family<List<BaseItem>, ({String seriesId, String seasonId})>(
      (ref, season) async =>
          (await ref
                  .watch(embyProvider)
                  ?.getEpisodes(season.seriesId, seasonId: season.seasonId))
              ?.items ??
          const [],
      dependencies: [embyProvider],
    );

final _similarProvider = FutureProvider.autoDispose
    .family<List<BaseItem>, String>(
      (ref, id) async =>
          (await ref.watch(embyProvider)?.getSimilar(id, limit: 16))?.items ??
          const [],
      dependencies: [embyProvider],
    );

/// Banner artwork with a fade into the page background, plus what sits on top of it.
class HeroHeader extends StatelessWidget {
  const HeroHeader({
    super.key,
    required this.height,
    required this.backdrop,
    required this.child,
  });

  final double height;
  final Widget backdrop;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          bottom: -2,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFFFFF), Color(0xDDFFFFFF), Color(0x00FFFFFF)],
              stops: [0, .48, .97],
            ).createShader(rect),
            child: Stack(
              fit: StackFit.expand,
              children: [
                backdrop,
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xC00A0D12), Color(0x220A0D12)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// The next-up episode when Emby supplies one, used only after an unfinished
/// episode when a series overview picks its initial selection.
final nextUpProvider = FutureProvider.autoDispose.family<BaseItem?, String>((
  ref,
  seriesId,
) async {
  final client = ref.watch(embyProvider);
  if (client == null) return null;
  return (await client.getNextUp(
    seriesId: seriesId,
    limit: 1,
  )).items.firstOrNull;
}, dependencies: [embyProvider]);

void refreshPlaybackProgress(
  ProviderContainer container,
  Iterable<({String id, String? seriesId, String? seasonId})> items,
) {
  container.invalidate(resumeProvider);
  for (final item in items) {
    container.invalidate(itemProvider(item.id));
    final seriesId = item.seriesId, seasonId = item.seasonId;
    if (seriesId == null) continue;
    container
      ..invalidate(itemProvider(seriesId))
      ..invalidate(seriesResumeProvider(seriesId))
      ..invalidate(nextUpProvider(seriesId));
    if (seasonId != null) {
      container.invalidate(
        episodesProvider((seriesId: seriesId, seasonId: seasonId)),
      );
    }
  }
}

String formatRuntime(AppLocalizations l10n, int ticks) {
  final minutes = ticksToDuration(ticks).inMinutes;
  return minutes >= 60
      ? l10n.durationHm(minutes ~/ 60, minutes % 60)
      : l10n.durationM(minutes.clamp(1, 59));
}

class DetailPage extends ConsumerWidget {
  const DetailPage({
    super.key,
    required this.itemId,
    this.seed,
    this.returnToSeriesId,
    this.routeAccountId,
  });
  final String itemId;
  final BaseItem? seed;
  final String? returnToSeriesId;
  final String? routeAccountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(embyProvider) == null) return const AccountUnavailable();
    final detail = ref.watch(itemProvider(itemId));
    final item = detail.value ?? (seed?.id == itemId ? seed : null);
    if (item == null) {
      return Stack(
        children: [
          if (detail.hasError)
            ErrorView(
              error: detail.error!,
              onRetry: () => ref.invalidate(itemProvider(itemId)),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 96),
              child: SkeletonLines(),
            ),
          Align(
            alignment: Alignment.topCenter,
            child: MediaDetailBar(onBack: context.backOrHome),
          ),
        ],
      );
    }
    return ContentReveal(
      child: SmoothScroll(
        child: _Detail(
          key: ValueKey(itemId),
          item: item,
          loading: detail.isLoading,
          error: detail.error,
          returnToSeries:
              returnToSeriesId == item.seriesId &&
              routeAccountId ==
                  context.getInheritedWidgetOfExactType<MediaOrigin>()?.id,
        ),
      ),
    );
  }
}

class _OverviewText extends StatelessWidget {
  const _OverviewText({
    required this.text,
    required this.expanded,
    required this.onToggle,
  });

  final String text;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final preview = text.characters.take(150).toString();
    final truncated = !expanded && preview != text;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: SealSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            truncated ? '$preview…' : text,
            onTap: truncated ? onToggle : null,
            style: const TextStyle(fontSize: 15, height: 1.55),
          ),
          if (preview != text)
            HyperlinkButton(
              onPressed: onToggle,
              child: Text(
                truncated ? l10n.overviewExpand : l10n.overviewCollapse,
              ),
            ),
        ],
      ),
    );
  }
}

class _Detail extends ConsumerStatefulWidget {
  const _Detail({
    super.key,
    required this.item,
    this.error,
    required this.loading,
    required this.returnToSeries,
  });
  final BaseItem item;
  final Object? error;
  final bool loading;
  final bool returnToSeries;

  @override
  ConsumerState<_Detail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<_Detail> {
  final _series = SeriesDetailController();
  double _overviewOffset = 0;
  bool _wasSeasonOpen = false;
  bool _showFullOverview = false;

  @override
  void initState() {
    super.initState();
    _series.addListener(_changedSeason);
    _warmArtwork();
  }

  @override
  void didUpdateWidget(_Detail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.item != oldWidget.item) _warmArtwork();
  }

  void _warmArtwork() {
    final item = widget.item;
    bool isCurrent() => widget.item == item;
    warmEmbyImages(ref, item.people.map(personArtwork), isCurrent: isCurrent);
    if (!ref.read(prefDetailChapters.provider)) return;
    warmEmbyImages(
      ref,
      item.chapters.indexed.map((entry) => chapterArtwork(item, entry.$1)),
      isCurrent: isCurrent,
    );
  }

  void _changedSeason() {
    if (!mounted) return;
    final entering = _series.isSeasonOpen;
    setState(() {});
    if (entering == _wasSeasonOpen) return;
    _wasSeasonOpen = entering;
    final scroll = PrimaryScrollController.of(context);
    if (entering && scroll.hasClients) _overviewOffset = scroll.offset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients || entering != _series.isSeasonOpen) {
        return;
      }
      scroll.jumpTo(
        entering
            ? 0
            : _overviewOffset.clamp(0, scroll.position.maxScrollExtent),
      );
    });
  }

  @override
  void dispose() {
    _series.dispose();
    super.dispose();
  }

  void _back() {
    if (!_series.back()) context.backOrHome();
  }

  void _playSeries(BaseItem episode) {
    context.pushMedia(
      playPath(
        episode.id,
        startTicks: episode.userData?.playbackPositionTicks ?? 0,
      ),
    );
  }

  bool? _favorite, _played;
  Object? _writeError;

  Future<void> _toggle({required bool favorite}) async {
    final item = widget.item;
    final client = ref.read(embyProvider);
    if (client == null) return;
    if ((favorite ? _favorite : _played) != null || widget.error != null) {
      return;
    }
    final value = !(favorite
        ? item.userData?.isFavorite ?? false
        : item.userData?.played ?? false);
    setState(() {
      if (favorite) {
        _favorite = value;
      } else {
        _played = value;
      }
      _writeError = null;
    });
    try {
      if (favorite) {
        await client.setFavorite(item.id, value);
      } else {
        await client.setPlayed(item.id, value);
        if (mounted && value && client == ref.read(embyProvider)) {
          recordWatched(ref, item, client);
        }
      }
      if (!mounted || client != ref.read(embyProvider)) return;
      if (favorite) {
        notifyFavoriteChanged(ref);
      } else {
        ref.invalidate(resumeProvider);
        final root = ref.read(appContainerProvider);
        if (root.read(currentServerProvider)?.id ==
            ref.read(currentServerProvider)?.id) {
          root.invalidate(resumeProvider);
        }
      }
      ref.invalidate(itemProvider(item.id));
      await ref.read(itemProvider(item.id).future);
    } catch (error) {
      if (mounted && client == ref.read(embyProvider)) {
        setState(() => _writeError = error);
      }
    } finally {
      if (mounted) {
        setState(() {
          if (favorite) {
            _favorite = null;
          } else {
            _played = null;
          }
        });
      }
    }
  }

  List<Widget> _statusButtons(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final data = widget.item.userData;
    final favorite = _favorite ?? data?.isFavorite ?? false;
    final played = _played ?? data?.played ?? false;
    return [
      Tooltip(
        message: favorite ? l10n.favoriteRemove : l10n.favoriteAdd,
        child: WindowGlass(
          child: IconButton(
            icon: Icon(
              favorite ? FluentIcons.heart_fill : FluentIcons.heart,
              size: 16,
              color: favorite ? SealColors.star : null,
            ),
            onPressed: _favorite == null && widget.error == null
                ? () => _toggle(favorite: true)
                : null,
          ),
        ),
      ),
      Tooltip(
        message: played ? l10n.markUnplayed : l10n.markPlayed,
        child: WindowGlass(
          child: IconButton(
            icon: Icon(
              played
                  ? FluentIcons.status_circle_checkmark
                  : FluentIcons.circle_ring,
              size: 16,
              color: played ? SealColors.success : null,
            ),
            onPressed: _played == null && widget.error == null
                ? () => _toggle(favorite: false)
                : null,
          ),
        ),
      ),
    ];
  }

  Widget _summary(
    BaseItem item, {
    required List<Widget> actions,
    required MediaSourceInfo? source,
    required Widget selectors,
    BaseItem? selectedEpisode,
  }) {
    final l10n = AppLocalizations.of(context);
    final episode = item.type == 'Episode';
    final meta = mediaMetadata(
      beforeRating: [
        if (episode) episodeCode(item),
        if (item.productionYear != null) '${item.productionYear}',
        if (item.runTimeTicks != null) formatRuntime(l10n, item.runTimeTicks!),
        ?item.officialRating,
      ],
      rating: item.communityRating,
      style: const TextStyle(fontWeight: FontWeight.w600),
    );
    final tagline =
        item.taglines.isNotEmpty && item.taglines.first.trim().isNotEmpty
        ? item.taglines.first
        : null;
    final statusSize = BoxConstraints(
      minHeight: (18 + MediaQuery.textScalerOf(context).scale(20)).clamp(
        38.0,
        double.infinity,
      ),
    );
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.sm,
      children: [
        if (episode && item.seriesId != null)
          Button(
            onPressed: () {
              if (widget.returnToSeries) {
                context.backOrHome();
              } else {
                context.pushReplacementMedia(itemPath(item.seriesId!));
              }
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: SealSpace.xs,
              children: [
                const Icon(FluentIcons.back, size: 12),
                Flexible(
                  child: Text(
                    l10n.backToSeriesHome,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        MediaTitle(
          item: item,
          useLogo: ref.watch(prefDetailLogo.provider),
          style: FluentTheme.of(context).typography.titleLarge,
          tagline: tagline,
          fillWidth: true,
        ),
        Row(
          spacing: SealSpace.sm,
          children: [
            for (final button in _statusButtons(context))
              Expanded(
                child: ConstrainedBox(constraints: statusSize, child: button),
              ),
            if (item.type == 'Series' ||
                item.type == 'Movie' ||
                item.type == 'Episode')
              Expanded(
                child: ConstrainedBox(
                  constraints: statusSize,
                  child: DetailDownloadButton(item: item, source: source),
                ),
              ),
            if (item.type == 'Series')
              Expanded(
                flex: 2,
                child: ConstrainedBox(
                  constraints: statusSize,
                  child: Tooltip(
                    message: l10n.episodeDetails,
                    child: WindowGlass(
                      child: Button(
                        key: const ValueKey('series-details'),
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(
                            EdgeInsets.symmetric(horizontal: 6),
                          ),
                          shape: WidgetStatePropertyAll(StadiumBorder()),
                        ),
                        onPressed: selectedEpisode == null
                            ? null
                            : () => context.pushMedia(
                                itemPath(selectedEpisode.id),
                                extra: selectedEpisode,
                              ),
                        child: Text(
                          l10n.episodeDetails,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (actions.lastOrNull is DirectLinkButton)
              Expanded(
                child: ConstrainedBox(
                  constraints: statusSize,
                  child: WindowGlass(child: actions.last),
                ),
              ),
          ],
        ),
        if (actions.skip(1).any((a) => a is! DirectLinkButton))
          Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: actions
                .skip(1)
                .where((a) => a is! DirectLinkButton)
                .toList(),
          ),
        if (actions.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: double.infinity,
              minHeight: 44,
            ),
            child: actions.first,
          ),
      ],
    );
    final facts = source == null ? '' : sourceSummary(source);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.sm,
      children: [
        if (meta != null || item.genres.isNotEmpty)
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?meta,
              for (final genre in item.genres)
                HyperlinkButton(
                  onPressed: () =>
                      context.pushMedia(listPath(title: genre, genre: genre)),
                  child: Text(genre),
                ),
            ],
          ),
        if (facts.isNotEmpty)
          Text(facts, style: const TextStyle(color: SealColors.textPrimary)),
        if (item.type != 'Series') selectors,
        if (item.overview?.trim().isNotEmpty ?? false)
          _OverviewText(
            text: item.overview!,
            expanded: _showFullOverview,
            onToggle: () =>
                setState(() => _showFullOverview = !_showFullOverview),
          ),
      ],
    );
    return DetailSummary(
      item: item,
      preferSeries: ref.watch(prefSeriesArtwork.provider),
      identity: identity,
      information: info,
    );
  }

  Widget _body({
    BaseItem? hydrated,
    required Widget selectors,
    required Widget technicalInfo,
    required MediaSourceInfo? source,
    required void Function(int ticks)? play,
  }) {
    final item = hydrated ?? widget.item;
    final l10n = AppLocalizations.of(context);
    final series = item.type == 'Series';
    final resume = item.userData?.playbackPositionTicks ?? 0;
    final similar = ref.watch(_similarProvider(item.id)).value ?? const [];
    ref.listen(_similarProvider(item.id), (previous, next) {
      if (next.value != previous?.value) {
        warmMediaCards(ref, next.value ?? const []);
      }
    });
    final canWrite = widget.error == null && !widget.loading;
    final client = ref.watch(embyProvider);
    final seasonOpen = series && _series.isSeasonOpen;
    final selectedEpisode = series ? _series.selection : null;
    final selectedEpisodeTitle = selectedEpisode == null
        ? ''
        : '${episodeCode(selectedEpisode)} ${selectedEpisode.name}'.trim();
    final actions = <Widget>[
      if (series && !seasonOpen)
        FilledButton(
          key: const ValueKey('series-play'),
          onPressed: selectedEpisode == null || !canWrite
              ? null
              : () => _playSeries(selectedEpisode),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.sm,
            children: [
              const Icon(FluentIcons.play_solid, size: 12),
              Flexible(
                child: Text(
                  selectedEpisodeTitle.isEmpty
                      ? l10n.play
                      : '${l10n.play}${l10n.playSeparator} $selectedEpisodeTitle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      if (!series)
        FilledButton(
          onPressed: play == null || !canWrite ? null : () => play(resume),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: SealSpace.sm,
            children: [
              const Icon(FluentIcons.play_solid, size: 12),
              Flexible(
                child: Text(
                  resume > 0
                      ? '${l10n.resume} · ${formatPosition(ticksToSeconds(resume))}'
                      : l10n.play,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      if (!series && source != null && hasOfflineCopy(ref, item, source))
        OfflinePlayButton(item: item, source: source),
      if (!series && resume > 0)
        Button(
          onPressed: play == null || !canWrite ? null : () => play(0),
          child: Text(l10n.playFromStart),
        ),
      if (resume > 0 && canWrite)
        RemoveFromContinueWatchingButton(key: ValueKey(item.id), item: item),
      if (!series)
        DirectLinkButton(
          url: !canWrite || source == null || client == null
              ? null
              : directLinkFor(client, item.id, source),
        ),
    ];
    final header = SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (seasonOpen) const SizedBox(height: 66),
          if (!seasonOpen)
            _summary(
              item,
              actions: actions,
              selectors: selectors,
              source: source,
              selectedEpisode: selectedEpisode,
            ),
          if (widget.loading && item.overview == null) const SkeletonLines(),
          if (widget.error != null && needsSignIn(widget.error))
            ErrorView(error: widget.error!)
          else if (widget.error != null)
            Padding(
              padding: const EdgeInsets.all(pageInset),
              child: InfoBar(
                severity: InfoBarSeverity.warning,
                isLong: true,
                title: Text(AppLocalizations.of(context).detailCached),
                action: Button(
                  onPressed: () => ref.invalidate(itemProvider(item.id)),
                  child: Text(l10n.retry),
                ),
              ),
            ),
          if (needsSignIn(_writeError))
            ErrorView(error: _writeError!)
          else if (_writeError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: pageInset),
              child: InfoBar(
                title: Text(describeError(l10n, _writeError!)),
                severity: InfoBarSeverity.error,
                isLong: true,
              ),
            ),
        ],
      ),
    );
    final sections = SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: SealSpace.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!series &&
                item.chapters.isNotEmpty &&
                play != null &&
                canWrite &&
                ref.watch(prefDetailChapters.provider))
              ChaptersSection(item: item, onStart: play),
            if (item.people.isNotEmpty) PeopleSection(people: item.people),
            if (similar.isNotEmpty)
              MediaRow(
                title: l10n.sectionSimilar,
                items: similar,
                pager: true,
                pagerAlways: true,
              ),
            if (item.type == 'Episode') SeasonSiblingsRow(episode: item),
            if (item.studios.isNotEmpty) StudiosSection(studios: item.studios),
            if (item.externalUrls.isNotEmpty)
              ExternalLinksSection(links: item.externalUrls),
            technicalInfo,
          ],
        ),
      ),
    );
    final content = CustomScrollView(
      key: PageStorageKey('detail-${item.id}'),
      scrollCacheExtent: const ScrollCacheExtent.viewport(1),
      slivers: [
        header,
        if (series)
          SeriesDetail(
            key: ValueKey('seasons-${item.id}'),
            series: item,
            controller: _series,
          ),
        if (!seasonOpen)
          sections
        else
          const SliverToBoxAdapter(child: SizedBox(height: SealSpace.xxl)),
      ],
    );
    final entrance = MediaQuery.disableAnimationsOf(context)
        ? kAlwaysCompleteAnimation
        : ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    return Stack(
      children: [
        Positioned.fill(
          child: FilmBackdrop(
            artwork: detailArtwork(
              item,
              preferSeries: ref.watch(prefSeriesArtwork.provider),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: entrance,
          builder: (context, child) {
            final progress = const Interval(
              .14,
              1,
              curve: Curves.easeOutCubic,
            ).transform(entrance.value);
            return Transform.translate(
              offset: Offset(0, SealMotion.offsetMedium * (1 - progress)),
              child: IgnorePointer(
                ignoring: progress == 0,
                child: Opacity(opacity: progress, child: child),
              ),
            );
          },
          child: SizedBox(
            width: double.infinity,
            child: series
                ? ContentMotion(
                    index: seasonOpen ? 1 : 0,
                    directional: true,
                    duration: SealMotion.normal,
                    child: content,
                  )
                : content,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: MediaDetailBar(onBack: _back),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    if (item.type == 'Series') {
      return _body(
        selectors: const SizedBox.shrink(),
        technicalInfo: const SizedBox.shrink(),
        source: null,
        play: null,
      );
    }
    final preview =
        item.mediaSources.isEmpty && !widget.loading && widget.error == null
        ? ref.watch(_previewSources(item.id))
        : null;
    final sources = preview?.value ?? item.mediaSources;
    final selection = ref.watch(detailSelectionProvider(item.id));
    final source = sources.isEmpty
        ? null
        : chooseSource(
            sources,
            selection.sourceId,
            rules: ref.watch(prefVersionRules.provider),
          );
    final second = ref.watch(prefSecondary.provider);
    final hydrated = identical(sources, item.mediaSources) || sources.isEmpty
        ? item
        : BaseItem.fromJson({
            ...item.toJson(),
            'MediaSources': [for (final s in sources) s.toJson()],
          });
    return _body(
      hydrated: hydrated,
      source: source,
      play: (ticks) => context.pushMedia(
        playPath(
          item.id,
          startTicks: ticks,
          selection: PlaybackSelection(
            sourceId: selection.sourceId == source?.id ? source?.id : null,
            audioIndex: selection.audioIndex,
            subtitleIndex: selection.subtitleIndex,
            secondaryIndex: second ? selection.secondaryIndex : null,
          ),
        ),
      ),
      selectors: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: SealSpace.sm,
        children: [
          PlaybackSelectors(item: hydrated),
          if (needsSignIn(preview?.error))
            ErrorView(error: preview!.error!)
          else if (preview?.hasError == true)
            InfoBar(
              severity: InfoBarSeverity.warning,
              title: Text(AppLocalizations.of(context).detailSourceFailed),
              action: Button(
                onPressed: () => ref.invalidate(_previewSources(item.id)),
                child: Text(AppLocalizations.of(context).retry),
              ),
            ),
        ],
      ),
      technicalInfo: PlaybackTechCards(item: hydrated),
    );
  }
}
