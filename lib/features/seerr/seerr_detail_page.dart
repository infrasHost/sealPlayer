import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/router/window_chrome.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/content_placeholder.dart';
import '../../core/widgets/media.dart' show BackButton;
import '../../core/widgets/skeleton.dart';
import 'seerr_detail_info.dart';
import 'seerr_dialogs.dart';
import 'seerr_models.dart';
import 'seerr_providers.dart';
import 'seerr_watch.dart';
import 'seerr_widgets.dart';

final _related = FutureProvider.autoDispose
    .family<List<SeerrMedia>, (SeerrDetailKey, bool)>(
      (ref, key) {
        ref.watch(seerrRefreshProvider);
        final (media, similar) = key;
        return similar
            ? media.api.similar(media.type, media.id)
            : media.api.recommendations(media.type, media.id);
      },
      dependencies: [seerrRefreshProvider],
      retry: (_, _) => null,
    );

final _season = FutureProvider.autoDispose
    .family<SeerrSeason, (SeerrDetailKey, int)>(
      (ref, key) async {
        ref.watch(seerrRefreshProvider);
        final (media, number) = key;
        final season = await media.api.season(media.id, number);
        if (season.seasonNumber != number) throw const FormatException();
        return season;
      },
      dependencies: [seerrRefreshProvider],
      retry: (_, _) => null,
    );

double _inset(BuildContext context) =>
    SealSpace.browseInset(MediaQuery.sizeOf(context).width);

class SeerrDetailPage extends ConsumerWidget {
  const SeerrDetailPage({super.key, required this.type, required this.tmdbId});
  final SeerrType type;
  final int tmdbId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final session = ref.watch(seerrSessionProvider).requireValue;
    final lookup = (
      api: ref.watch(seerrApiProvider),
      userId: session.user.id,
      type: type,
      id: tmdbId,
    );
    final provider = seerrDetailProvider(lookup);
    final details = ref.watch(provider);
    final media = details.value;
    final server = ref.watch(currentServerProvider);
    final seasons = [if (media != null) ...session.visibleSeasons(media)]
      ..sort((a, b) => b.seasonNumber.compareTo(a.seasonNumber));
    return ColoredBox(
      color: SealColors.backgroundDeep,
      child: Stack(
        children: [
          Positioned.fill(
            child: SingleChildScrollView(
              key: PageStorageKey((
                server?.id,
                server?.seerrUrl,
                session.user.id,
                type,
                tmdbId,
              )),
              padding: const EdgeInsets.only(bottom: SealSpace.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (media == null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        _inset(context),
                        88,
                        _inset(context),
                        SealSpace.xl,
                      ),
                      child: details.hasError
                          ? SeerrMessage(
                              title: l.seerrLoadFailed,
                              onRetry: () => ref.invalidate(provider),
                            )
                          : LayoutBuilder(
                              builder: (context, box) {
                                final width = box.maxWidth < 720
                                    ? 100.0
                                    : 156.0;
                                return SkeletonGroup(
                                  child: Row(
                                    spacing: SealSpace.lg,
                                    children: [
                                      SkeletonBox(
                                        width: width,
                                        height: width * 1.5,
                                        borderRadius: SealRadius.md,
                                      ),
                                      const Expanded(child: SkeletonLines()),
                                    ],
                                  ),
                                );
                              },
                            ),
                    )
                  else ...[
                    _Hero(media: media, session: session),
                    if (details.hasError)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: _inset(context),
                        ),
                        child: SeerrRetry(() => ref.invalidate(provider)),
                      ),
                    Padding(
                      key: ValueKey((type, tmdbId)),
                      padding: EdgeInsets.symmetric(
                        horizontal: _inset(context),
                      ),
                      child: SeerrDetailInfo(
                        media: media,
                        seasons: seasons.isEmpty
                            ? null
                            : _Seasons(
                                key: ValueKey(tmdbId),
                                lookup: lookup,
                                seasons: seasons,
                                supports4k: session.settings.supports4k(type),
                              ),
                      ),
                    ),
                    if (media.cast.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: _inset(context),
                        ),
                        child: SeerrCastRail(media.cast),
                      ),
                    for (final similar in [false, true])
                      _rail(
                        ref,
                        lookup,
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

  Widget _rail(
    WidgetRef ref,
    SeerrDetailKey lookup,
    String title,
    bool similar,
  ) {
    final provider = _related((lookup, similar));
    final state = ref.watch(provider);
    final items = state.value;
    if (!state.hasError && items != null && items.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: _inset(ref.context)),
      child: SeerrRail(
        key: PageStorageKey(similar ? 'similar' : 'recommended'),
        title: title,
        items: items,
        onRetry: state.hasError ? () => ref.invalidate(provider) : null,
      ),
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
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  SealColors.backgroundDeep.withAlpha(0xE0),
                  SealColors.backgroundDeep.withAlpha(0xA6),
                  SealColors.backgroundDeep.withAlpha(0x44),
                ],
                stops: [0, .58, 1],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  SealColors.backgroundDeep.withAlpha(0x61),
                  SealColors.backgroundDeep.withAlpha(0x00),
                  SealColors.backgroundDeep.withAlpha(0x52),
                  SealColors.backgroundDeep.withAlpha(0xDC),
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
            padding: EdgeInsets.fromLTRB(
              _inset(context),
              88,
              _inset(context),
              SealSpace.xl,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final largeText =
                    MediaQuery.textScalerOf(context).scale(14) > 18;
                final compact =
                    box.maxWidth < 720 || largeText && box.maxWidth < 960;
                final poster = SizedBox(
                  width: compact ? 100 : 156,
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SealRadius.md),
                      child: SeerrImage(media.posterPath),
                    ),
                  ),
                );
                final years = {
                  media.year,
                  media.endYear,
                }.where((y) => y.isNotEmpty).join('–');
                final titleStyle = FluentTheme.of(context)
                    .typography
                    .titleLarge!;
                final identity = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: SealSpace.xs,
                  children: [
                    ?_statuses(
                      l,
                      media,
                      session.settings.supports4k(media.type),
                    ),
                    Wrap(
                      spacing: SealSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: compact
                              ? titleStyle.copyWith(fontSize: 25, height: 1.3)
                              : titleStyle,
                        ),
                        if (years.isNotEmpty)
                          Text(
                            '($years)',
                            style: TextStyle(
                              color: SealColors.textSecondary,
                              fontSize: compact ? 16 : 22,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                    if (!compact) _metadata(l),
                  ],
                );
                final buttons = [
                  if (canRequest)
                    SeerrButton(
                      label: remaining
                          ? l.seerrDetailRemaining
                          : l.seerrRequest,
                      icon: FluentIcons.add,
                      primary: true,
                      onPressed: () => showSeerrRequest(context, ref, media),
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
                      primary: !canRequest && !media.canWatch,
                      onPressed: () =>
                          showSeerrRequest(context, ref, media, is4k: true),
                    ),
                ];
                final actions = Wrap(
                  alignment: compact ? WrapAlignment.start : WrapAlignment.end,
                  spacing: SealSpace.sm,
                  runSpacing: SealSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: buttons,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: SealSpace.md,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: SealSpace.lg,
                      children: [
                        poster,
                        Expanded(child: identity),
                        if (!compact && buttons.isNotEmpty)
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: box.maxWidth * .38,
                            ),
                            child: actions,
                          ),
                      ],
                    ),
                    if (compact) _metadata(l),
                    if (compact && buttons.isNotEmpty) actions,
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
    final tv = media.type == SeerrType.tv;
    final count =
        media.numberOfSeasons ??
        media.seasons
            .where((s) => s.seasonNumber > 0 && s.episodeCount > 0)
            .length;
    return Text(
      [
        tv ? l.kindSeries : l.seerrMovie,
        if (media.certification case final cert?)
          '${cert.rating} (${cert.region})',
        if (count > 0) l.seerrDetailSeasonCount(count),
        if (media.runtime case final minutes?)
          tv ? l.seerrDetailEpisodeRuntime(minutes) : l.durationM(minutes),
        for (final genre in media.genres) genre.name,
      ].join('  ·  '),
      style: const TextStyle(
        color: SealColors.textPrimary,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

Widget? _statuses(AppLocalizations l, SeerrAvailability item, bool supports4k) {
  final standard = item.standardStatus;
  final ultra = item.ultraStatus(enabled: supports4k);
  if (standard == null && ultra == null) return null;
  return Wrap(
    spacing: SealSpace.sm,
    runSpacing: SealSpace.xs,
    children: [
      if (standard != null)
        SeerrTag(
          '${l.seerrDetailStandard} · ${standard.detailLabel(l)}',
          color: standard.color,
        ),
      if (ultra != null)
        SeerrTag('4K · ${ultra.detailLabel(l)}', color: ultra.color),
    ],
  );
}

class _Seasons extends ConsumerStatefulWidget {
  const _Seasons({
    super.key,
    required this.lookup,
    required this.seasons,
    required this.supports4k,
  });
  final bool supports4k;
  final SeerrDetailKey lookup;
  final List<SeerrSeason> seasons;
  @override
  ConsumerState<_Seasons> createState() => _SeasonsState();
}

class _SeasonsState extends ConsumerState<_Seasons> {
  int? _selected;

  void _toggle(BuildContext row, int number) {
    final previous = _selected;
    setState(() => _selected = previous == number ? null : number);
    if (previous == null || previous <= number) return;
    // Collapsing a long season above this header moves it out of view.
    // Keep the clicked header at the same viewport position if possible.
    final box = row.findRenderObject() as RenderBox;
    final before = box.localToGlobal(Offset.zero).dy;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!row.mounted || !box.attached || _selected != number) return;
      final position = Scrollable.of(row, axis: Axis.vertical).position;
      final offset =
          position.pixels + box.localToGlobal(Offset.zero).dy - before;
      position.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: SealSpace.sm,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: SealSpace.xs),
          child: Text(
            l.seerrDetailSeasons,
            style: FluentTheme.of(context).typography.subtitle,
          ),
        ),
        for (final season in widget.seasons) _tile(l, season),
      ],
    );
  }

  Widget _tile(AppLocalizations l, SeerrSeason season) {
    final number = season.seasonNumber;
    final title = seerrSeasonName(l, number);
    final selected = number == _selected;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : SealMotion.short;
    final header = Row(
      spacing: SealSpace.md,
      children: [
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: SealSpace.sm,
            runSpacing: SealSpace.sm,
            children: [
              Wrap(
                spacing: SealSpace.sm,
                runSpacing: SealSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (season.name.isNotEmpty && season.name != title)
                    Text(season.name),
                  if (season.episodeCount > 0)
                    Text(
                      l.episodeCount(season.episodeCount),
                      style: const TextStyle(
                        fontSize: 12,
                        color: SealColors.textSecondary,
                      ),
                    ),
                ],
              ),
              ?_statuses(l, season, widget.supports4k),
            ],
          ),
        ),
        AnimatedRotation(
          turns: selected ? .5 : 0,
          duration: duration,
          child: const Icon(FluentIcons.chevron_down, size: 12),
        ),
      ],
    );
    return WindowGlass(
      key: ValueKey(number),
      radius: SealRadius.md,
      borderColor: selected ? SealColors.glassBorder : SealColors.divider,
      blur: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            selected: selected,
            expanded: selected,
            child: Builder(
              builder: (row) => HoverButton(
                onPressed: () => _toggle(row, number),
                builder: (context, states) => FocusBorder(
                  focused: states.isFocused,
                  style: const FocusThemeData(
                    borderRadius: BorderRadius.all(
                      Radius.circular(SealRadius.md),
                    ),
                    renderOutside: false,
                  ),
                  child: AnimatedContainer(
                    duration: duration,
                    padding: const EdgeInsets.symmetric(
                      horizontal: SealSpace.lg,
                      vertical: SealSpace.md,
                    ),
                    color: Color.alphaBlend(
                      states.isPressed
                          ? SealColors.glassSelected
                          : states.isHovered
                          ? SealColors.glassHover
                          : Colors.transparent,
                      selected ? SealColors.glassSelected : Colors.transparent,
                    ),
                    child: header,
                  ),
                ),
              ),
            ),
          ),
          if (selected) _episodes(l, season),
        ],
      ),
    );
  }

  Widget _episodes(AppLocalizations l, SeerrSeason summary) {
    final provider = _season((widget.lookup, summary.seasonNumber));
    final state = ref.watch(provider);
    final data = state.value;
    final episodes = [
      for (final episode in data?.episodes ?? const <SeerrEpisode>[])
        if (episode.episodeNumber > 0 ||
            episode.name.isNotEmpty ||
            episode.overview.isNotEmpty ||
            episode.airDate.isNotEmpty)
          episode,
    ]..sort((a, b) => b.episodeNumber.compareTo(a.episodeNumber));
    return Padding(
      padding: const EdgeInsets.all(SealSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SealSpace.md,
        children: [
          ?_summary(l, summary, data),
          if (state.hasError) SeerrRetry(() => ref.invalidate(provider)),
          if (data == null && !state.hasError) const SkeletonLines(),
          if (data != null && episodes.isEmpty) Text(l.seasonEmpty),
          for (final (index, episode) in episodes.indexed) ...[
            if (index > 0)
              const ColoredBox(
                color: SealColors.divider,
                child: SizedBox(height: 1),
              ),
            _EpisodeRow(episode),
          ],
        ],
      ),
    );
  }

  Widget? _summary(AppLocalizations l, SeerrSeason season, SeerrSeason? data) {
    final poster = season.posterPath ?? data?.posterPath;
    final year = season.year.isNotEmpty ? season.year : data?.year ?? '';
    final overview = season.overview.isNotEmpty
        ? season.overview
        : data?.overview ?? '';
    final name = data?.name ?? '';
    final heading = [
      if (name.isNotEmpty &&
          name != season.name &&
          name != seerrSeasonName(l, season.seasonNumber))
        name,
      if (year.isNotEmpty) year,
      if (season.episodeCount == 0 && data != null && data.episodeCount > 0)
        l.episodeCount(data.episodeCount),
    ].join(' · ');
    if (poster == null && heading.isEmpty && overview.isEmpty) return null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.md,
      children: [
        if (poster != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(SealRadius.md),
            child: SizedBox(width: 72, height: 108, child: SeerrImage(poster)),
          ),
        if (heading.isNotEmpty || overview.isNotEmpty)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SealSpace.xs,
              children: [
                if (heading.isNotEmpty)
                  Text(
                    heading,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                if (overview.isNotEmpty)
                  Text(
                    overview,
                    style: const TextStyle(
                      height: 1.5,
                      color: SealColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow(this.episode);
  final SeerrEpisode episode;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final title = [
      if (episode.episodeNumber > 0)
        l.seerrDetailEpisode(episode.episodeNumber),
      if (episode.name.isNotEmpty) episode.name,
    ].join(' · ');
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: SealSpace.sm,
      children: [
        if (title.isNotEmpty || episode.airDate.isNotEmpty)
          Wrap(
            spacing: SealSpace.sm,
            runSpacing: SealSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (title.isNotEmpty)
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              if (episode.airDate.isNotEmpty)
                SeerrTag(seerrDate(l, episode.airDate)),
            ],
          ),
        if (episode.overview.isNotEmpty)
          Text(
            episode.overview,
            style: const TextStyle(
              height: 1.5,
              color: SealColors.textSecondary,
            ),
          ),
      ],
    );
    if (episode.stillPath == null) return text;
    final still = ClipRRect(
      borderRadius: BorderRadius.circular(SealRadius.md),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: SeerrImage(episode.stillPath),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(440)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: SealSpace.sm,
            children: [text, still],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: SealSpace.lg,
          children: [
            Expanded(child: text),
            SizedBox(width: (box.maxWidth * .25).clamp(140, 240), child: still),
          ],
        );
      },
    );
  }
}
