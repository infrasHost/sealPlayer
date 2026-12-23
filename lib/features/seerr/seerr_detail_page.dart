import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_placeholder.dart';
import '../../core/widgets/media.dart' show BackButton;
import '../../core/widgets/skeleton.dart';
import 'seerr_dialogs.dart';
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_watch.dart';
import 'seerr_widgets.dart';

final _related = FutureProvider.autoDispose
    .family<List<SeerrMedia>, ({SeerrType type, int id, bool similar})>(
      (ref, key) {
        ref.watch(seerrRefreshProvider);
        final api = ref.watch(seerrApiProvider);
        return key.similar
            ? api.similar(key.type, key.id)
            : api.recommendations(key.type, key.id);
      },
      dependencies: [seerrApiProvider, seerrRefreshProvider],
      retry: (_, _) => null,
    );

final _season = FutureProvider.autoDispose.family<SeerrSeason, (int, int)>(
  (ref, key) {
    ref.watch(seerrRefreshProvider);
    return ref.watch(seerrApiProvider).season(key.$1, key.$2);
  },
  dependencies: [seerrApiProvider, seerrRefreshProvider],
  retry: (_, _) => null,
);

class SeerrDetailPage extends ConsumerWidget {
  const SeerrDetailPage({super.key, required this.type, required this.tmdbId});
  final SeerrType type;
  final int tmdbId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final provider = seerrDetailProvider((type, tmdbId));
    final details = ref.watch(provider);
    final media = details.value;
    final session = ref.watch(seerrSessionProvider).requireValue;
    return ColoredBox(
      color: SealColors.backgroundDeep,
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              key: PageStorageKey(('seerr', type, tmdbId, session.user.id)),
              padding: const EdgeInsets.only(bottom: SealSpace.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (details.hasError)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 88, 24, 12),
                      child: SeerrMessage(
                        title: l.seerrLoadFailed,
                        onRetry: () => ref.invalidate(provider),
                      ),
                    )
                  else if (media == null)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 88, 24, 24),
                      child: SkeletonGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 14,
                          children: [
                            SkeletonBox(
                              width: 156,
                              height: 234,
                              borderRadius: 10,
                            ),
                            SkeletonBox(width: 238, height: 34),
                            SkeletonLines(),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    _Hero(media: media, session: session),
                    if (type == SeerrType.tv)
                      _Seasons(
                        key: ValueKey(tmdbId),
                        tmdbId: tmdbId,
                        seasons: session.visibleSeasons(media).toList(),
                      ),
                    for (final similar in [false, true])
                      _rail(
                        ref,
                        similar ? l.sectionSimilar : l.seerrDetailRecommended,
                        similar,
                      ),
                  ],
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: WindowChromeBar(
              leading: BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/discover'),
              ),
              title: Text(
                l.navDiscover,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: WindowRoundButton(
                label: l.refreshPage,
                onPressed: () => refreshSeerr(ref),
                child: const Icon(FluentIcons.refresh, size: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rail(WidgetRef ref, String title, bool similar) {
    final provider = _related((type: type, id: tmdbId, similar: similar));
    final state = ref.watch(provider);
    final items = state.value;
    if (items != null && items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
      child: state.hasError
          ? InfoBar.warning(
              title: Text(title),
              content: Text(AppLocalizations.of(ref.context).seerrLoadFailed),
              isLong: true,
              action: SeerrButton(
                label: AppLocalizations.of(ref.context).retry,
                onPressed: () => ref.invalidate(provider),
              ),
            )
          : items == null
          ? const SkeletonRail()
          : SeerrRail(title: title, items: items),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.media, required this.session});
  final SeerrMedia media;
  final SeerrSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final title = seerrTitle(l, media);
    final canRequest = session.canRequestVersion(media, false);
    final can4k = session.canRequestVersion(media, true);
    final remaining =
        media.type == SeerrType.tv && media.status != SeerrStatus.unknown;
    final entrance = MediaQuery.disableAnimationsOf(context)
        ? kAlwaysCompleteAnimation
        : ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    return Stack(
      children: [
        Positioned.fill(child: SeerrImage(media.backdropPath, backdrop: true)),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xE010141C),
                  Color(0xA6141A26),
                  Color(0x44141A26),
                ],
                stops: [0, .58, 1],
              ),
            ),
          ),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x61171717),
                  Color(0x00171717),
                  Color(0x52171717),
                  Color(0xDC171717),
                  SealColors.backgroundDeep,
                ],
                stops: [0, .28, .52, .82, 1],
              ),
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
              child: Opacity(opacity: progress, child: child),
            );
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 88, 24, 24),
            child: LayoutBuilder(
              builder: (context, box) {
                final compact = box.maxWidth < 540;
                final poster = Container(
                  width: compact ? 100 : 156,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: SealColors.glassBorder),
                  ),
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: SeerrImage(media.posterPath),
                  ),
                );
                final identity = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: compact ? 25 : 40,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: SealColors.textPrimary,
                      ),
                    ),
                    if (media.originalTitle.isNotEmpty &&
                        media.originalTitle != title)
                      Text(
                        media.originalTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          color: SealColors.textSecondary,
                        ),
                      ),
                  ],
                );
                final summary = [
                  _metadata(l),
                  if (media.overview.isNotEmpty)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Text(
                        media.overview,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.55,
                          color: SealColors.textPrimary,
                        ),
                      ),
                    ),
                  _statuses(l, media.status, media.status4k),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (canRequest)
                        SeerrButton(
                          label: remaining
                              ? l.seerrDetailRemaining
                              : l.seerrRequest,
                          icon: FluentIcons.add,
                          primary: true,
                          onPressed: () =>
                              showSeerrRequest(context, ref, media),
                        ),
                      if (media.status.canWatch)
                        SeerrButton(
                          label: l.seerrWatch,
                          icon: FluentIcons.play_solid,
                          primary: !canRequest,
                          onPressed: () => watchInSeal(context, ref, media),
                        ),
                      if (media.status4k.canWatch)
                        SeerrButton(
                          label: l.seerrDetailWatch4k,
                          icon: FluentIcons.play_solid,
                          primary: !canRequest && !media.status.canWatch,
                          onPressed: () =>
                              watchInSeal(context, ref, media, is4k: true),
                        ),
                      if (can4k)
                        SeerrButton(
                          label: l.seerrRequest4k,
                          icon: FluentIcons.add,
                          color: SeerrColors.purple,
                          primary: !canRequest && !media.canWatch,
                          onPressed: () =>
                              showSeerrRequest(context, ref, media, is4k: true),
                        ),
                    ],
                  ),
                ];
                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Row(
                        spacing: 16,
                        children: [
                          poster,
                          Expanded(child: identity),
                        ],
                      ),
                      ...summary,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 20,
                  children: [
                    poster,
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 12,
                          children: [identity, ...summary],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _metadata(AppLocalizations l) {
    final count = media.seasons.where((s) => s.seasonNumber > 0).length;
    final years = {
      media.year,
      media.endYear,
    }.where((y) => y.isNotEmpty).join('–');
    Widget pill(String label, {bool rating = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: SealColors.glassTint,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: SealColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          if (rating)
            const Icon(
              FluentIcons.favorite_star_fill,
              size: 13,
              color: SealColors.ratingStar,
            ),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: SealColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        pill(media.type == SeerrType.tv ? l.seerrTv : l.seerrMovie),
        if (years.isNotEmpty) pill(years),
        if (count > 0) pill(l.seerrDetailSeasonCount(count)),
        if (media.runtime case final minutes?) pill(l.durationM(minutes)),
        for (final genre in media.genres) pill(genre.name),
        if (media.rating case final rating? when rating > 0)
          pill(rating.toStringAsFixed(1), rating: true),
      ],
    );
  }
}

Widget _statuses(AppLocalizations l, SeerrStatus standard, SeerrStatus ultra) =>
    Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        SeerrStatusBadge(standard),
        if (ultra != SeerrStatus.unknown)
          SeerrTag('4K · ${ultra.label(l)}', color: ultra.color),
      ],
    );

class _Seasons extends ConsumerStatefulWidget {
  const _Seasons({super.key, required this.tmdbId, required this.seasons});
  final int tmdbId;
  final List<SeerrSeason> seasons;
  @override
  ConsumerState<_Seasons> createState() => _SeasonsState();
}

class _SeasonsState extends ConsumerState<_Seasons> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final seasons = widget.seasons;
    final selectedIndex = seasons.indexWhere(
      (s) => s.seasonNumber == _selected,
    );
    final episodes = selectedIndex >= 0 ? _episodes(l, _selected!) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                l.seerrDetailSeasons,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (seasons.isNotEmpty)
                Text(
                  l.seerrDetailLocked,
                  style: const TextStyle(
                    color: SealColors.textFaint,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          if (seasons.isEmpty)
            Text(l.seasonsEmpty)
          else
            LayoutBuilder(
              builder: (context, box) {
                final columns = ((box.maxWidth + 8) / 272).floor().clamp(1, 3);
                final width = (box.maxWidth + 8) / columns - 8;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < seasons.length; i++) ...[
                      SizedBox(width: width, child: _tile(l, seasons[i])),
                      // Keep episodes just below the selected row, even on long series.
                      if (episodes != null &&
                          i ~/ columns == selectedIndex ~/ columns &&
                          ((i + 1) % columns == 0 || i == seasons.length - 1))
                        SizedBox(width: box.maxWidth, child: episodes),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _tile(AppLocalizations l, SeerrSeason s) {
    final selected = s.seasonNumber == _selected;
    return Semantics(
      selected: selected,
      expanded: selected,
      child: HoverButton(
        onPressed: () =>
            setState(() => _selected = selected ? null : s.seasonNumber),
        builder: (context, states) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? SeerrColors.surface
                : states.isHovered
                ? SeerrColors.card
                : SeerrColors.card2,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: states.isFocused
                  ? SealColors.accent
                  : selected
                  ? SealColors.glassBorder
                  : SeerrColors.hairline,
            ),
          ),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Text(
                          seerrSeasonName(l, s.seasonNumber),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            l.episodeCount(s.episodeCount),
                            if (s.year.isNotEmpty) s.year,
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 12,
                            color: SealColors.textFaint,
                          ),
                        ),
                      ],
                    ),
                    _statuses(l, s.status, s.status4k),
                  ],
                ),
              ),
              Icon(
                selected ? FluentIcons.chevron_up : FluentIcons.chevron_down,
                size: 11,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _episodes(AppLocalizations l, int number) {
    final provider = _season((widget.tmdbId, number));
    final season = ref.watch(provider);
    if (season.hasError) {
      return InfoBar.warning(
        title: Text(l.seerrLoadFailed),
        isLong: true,
        action: SeerrButton(
          label: l.retry,
          onPressed: () => ref.invalidate(provider),
        ),
      );
    }
    if (!season.hasValue) return const SkeletonLines();
    final data = season.requireValue;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SeerrColors.card2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SeerrColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (data.name.isNotEmpty && data.name != seerrSeasonName(l, number))
            Text(
              data.name,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          if (data.overview.isNotEmpty) Text(data.overview),
          if (data.episodes.isEmpty) Text(l.seasonEmpty),
          for (final episode in data.episodes)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                if (episode.stillPath != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 96,
                      height: 54,
                      child: SeerrImage(episode.stillPath),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        [
                          l.seerrDetailEpisode(episode.episodeNumber),
                          if (episode.name.isNotEmpty) episode.name,
                        ].join(' · '),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (episode.airDate.isNotEmpty)
                        Text(
                          episode.airDate,
                          style: const TextStyle(
                            fontSize: 12,
                            color: SealColors.textFaint,
                          ),
                        ),
                      if (episode.overview.isNotEmpty)
                        Text(
                          episode.overview,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: SealColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
