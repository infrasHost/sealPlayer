/// Series detail keeps overview and season episodes on the same route. Opening
/// a season replaces the overview with a vertical episode list; Back restores
/// the overview before leaving the page.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'detail_screen.dart';
import 'formatters.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/media_image.dart';
import 'widgets/poster_card.dart';

class SeriesScreen extends StatefulWidget {
  const SeriesScreen({super.key, required this.series, this.serverId});

  final BaseItem series;
  final String? serverId;

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  late final String _serverId;
  late final ServerSession _session;
  late final EmbyClient _client;
  late BaseItem _series = widget.series;
  List<BaseItem> _seasons = const [];
  BaseItem? _nextUp;
  BaseItem? _selectedSeason;
  final Map<String, List<BaseItem>> _episodeCache = {};
  List<BaseItem> _episodes = const [];
  bool _loading = true;
  bool _loadingEpisodes = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _serverId = widget.serverId ?? app.activeServerId ?? '';
    _session = app.sessionFor(_serverId)!;
    _client = _session.client!;
    _load();
  }

  Future<void> _load() async {
    BaseItem full = _series;
    Object? error;
    try {
      full = await _client.getItem(widget.series.id);
    } catch (caught) {
      error = caught;
    }
    List<BaseItem> seasons = const [];
    try {
      seasons = (await _client.getSeasons(widget.series.id)).items;
    } catch (caught) {
      error ??= caught;
    }
    BaseItem? nextUp;
    try {
      final result =
          await _client.getNextUp(seriesId: widget.series.id, limit: 1);
      nextUp = result.items.firstOrNull;
    } catch (_) {
      // Optional.
    }
    if (!mounted) return;
    setState(() {
      _series = full;
      _seasons = seasons;
      _nextUp = nextUp;
      _loading = false;
      _error = error;
    });
  }

  Future<void> _openSeason(BaseItem season) async {
    setState(() {
      _selectedSeason = season;
      _loadingEpisodes = true;
      _episodes = _episodeCache[season.id] ?? const [];
    });
    if (_episodeCache.containsKey(season.id)) {
      setState(() => _loadingEpisodes = false);
      return;
    }
    try {
      final episodes = (await _client.getEpisodes(
        widget.series.id,
        seasonId: season.id,
      ))
          .items;
      _episodeCache[season.id] = episodes;
      if (!mounted || _selectedSeason?.id != season.id) return;
      setState(() {
        _episodes = episodes;
        _loadingEpisodes = false;
      });
    } catch (error) {
      if (!mounted || _selectedSeason?.id != season.id) return;
      setState(() {
        _error = error;
        _loadingEpisodes = false;
      });
    }
  }

  void _backToOverview() => setState(() {
        _selectedSeason = null;
        _episodes = const [];
      });

  void _openEpisode(BaseItem episode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DetailScreen(item: episode, serverId: _serverId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedSeason == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedSeason != null) _backToOverview();
      },
      child: Scaffold(
        body: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              key: const ValueKey('series-overlap-sliver'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SeriesHeader(
                    series: _series,
                    client: _client,
                    overviewSelected: _selectedSeason == null,
                    onBack: _selectedSeason == null
                        ? () => Navigator.maybePop(context)
                        : _backToOverview,
                  ),
                  if (_loading) const LinearProgressIndicator(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOutCubic,
                    child: _selectedSeason == null
                        ? _Overview(
                            key: const ValueKey('overview'),
                            series: _series,
                            client: _client,
                            nextUp: _nextUp,
                            seasons: _seasons,
                            error: _error,
                            onOpenSeason: _openSeason,
                            onOpenEpisode: _openEpisode,
                          )
                        : _SeasonEpisodes(
                            key: ValueKey(_selectedSeason!.id),
                            season: _selectedSeason!,
                            episodes: _episodes,
                            client: _client,
                            loading: _loadingEpisodes,
                            error: _error,
                            onBack: _backToOverview,
                            onOpenEpisode: _openEpisode,
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeriesHeader extends StatelessWidget {
  const _SeriesHeader({
    required this.series,
    required this.client,
    required this.overviewSelected,
    required this.onBack,
  });

  final BaseItem series;
  final EmbyClient client;
  final bool overviewSelected;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const ValueKey('series-hero'),
        height: 330,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _SeriesHero(series: series, client: client),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: kToolbarHeight,
              child: AppBar(
                forceMaterialTransparency: true,
                backgroundColor: Colors.transparent,
                foregroundColor: context.seal.textPrimary,
                surfaceTintColor: Colors.transparent,
                shadowColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                leading: IconButton(
                  tooltip: overviewSelected
                      ? AppLocalizations.of(context).back
                      : AppLocalizations.of(context).backToOverview,
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ),
          ],
        ),
      );
}

class _SeriesHero extends StatelessWidget {
  const _SeriesHero({required this.series, required this.client});
  final BaseItem series;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            builder: (context, opacity, child) =>
                Opacity(opacity: opacity, child: child),
            child: MediaImage(
              url: client.backdropUrl(series, maxWidth: 1600),
              headers: client.imageHeaders,
              alignment: Alignment.topCenter,
              icon: Icons.live_tv_outlined,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x40171717),
                  const Color(0x00171717),
                  context.seal.background
                ],
                stops: const [0, .45, 1],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xB8171717), Colors.transparent],
                stops: [0, .58],
              ),
            ),
          ),
        ],
      );
}

class _Overview extends StatelessWidget {
  const _Overview({
    super.key,
    required this.series,
    required this.client,
    required this.nextUp,
    required this.seasons,
    required this.error,
    required this.onOpenSeason,
    required this.onOpenEpisode,
  });

  final BaseItem series;
  final EmbyClient client;
  final BaseItem? nextUp;
  final List<BaseItem> seasons;
  final Object? error;
  final ValueChanged<BaseItem> onOpenSeason;
  final ValueChanged<BaseItem> onOpenEpisode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Transform.translate(
      offset: const Offset(0, -64),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(34, 0, 34, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Hero(
                  tag: posterHeroTag(series.id),
                  child: SizedBox(
                    key: const ValueKey('series-poster'),
                    width: 176,
                    height: 264,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SealRadius.poster),
                      child: MediaImage(
                        url: client.primaryImageUrl(series, maxHeight: 620),
                        headers: client.imageHeaders,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 26),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          series.name,
                          style: const TextStyle(
                            fontSize: SealType.display,
                            height: 1.08,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _SeriesMeta(series: series),
                        if (series.genres.isNotEmpty) ...[
                          const SizedBox(height: 11),
                          Wrap(
                            spacing: 7,
                            children: [
                              for (final genre in series.genres)
                                Chip(label: Text(genre)),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 18),
              Text(
                l10n.errorGeneric,
                style: TextStyle(color: context.seal.warning, fontSize: SealType.label),
              ),
            ],
            if (nextUp != null) ...[
              const SizedBox(height: 28),
              _SectionTitle(l10n.continueSeries),
              const SizedBox(height: 12),
              _NextUpCard(
                episode: nextUp!,
                client: client,
                onTap: () => onOpenEpisode(nextUp!),
              ),
            ],
            if (series.overview?.isNotEmpty == true) ...[
              const SizedBox(height: 28),
              _SectionTitle(l10n.overview),
              const SizedBox(height: 9),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Text(
                  series.overview!,
                  style: TextStyle(
                    color: context.seal.textSecondary,
                    fontSize: SealType.bodyLarge,
                    height: 1.65,
                  ),
                ),
              ),
            ],
            if (seasons.isNotEmpty) ...[
              const SizedBox(height: 30),
              _SectionTitle(l10n.seasons),
              const SizedBox(height: 12),
              Wrap(
                spacing: 15,
                runSpacing: 20,
                children: [
                  for (final season in seasons)
                    _SeasonCard(
                      season: season,
                      client: client,
                      onTap: () => onOpenSeason(season),
                    ),
                ],
              ),
            ],
            if (series.people.isNotEmpty) ...[
              const SizedBox(height: 30),
              _SectionTitle(l10n.cast),
              const SizedBox(height: 12),
              _SeriesPeople(
                  people: series.people.take(24).toList(), client: client),
            ],
          ],
        ),
      ),
    );
  }
}

class _SeasonEpisodes extends StatefulWidget {
  const _SeasonEpisodes({
    super.key,
    required this.season,
    required this.episodes,
    required this.client,
    required this.loading,
    required this.error,
    required this.onBack,
    required this.onOpenEpisode,
  });

  final BaseItem season;
  final List<BaseItem> episodes;
  final EmbyClient client;
  final bool loading;
  final Object? error;
  final VoidCallback onBack;
  final ValueChanged<BaseItem> onOpenEpisode;

  @override
  State<_SeasonEpisodes> createState() => _SeasonEpisodesState();
}

class _SeasonEpisodesState extends State<_SeasonEpisodes> {
  final _rowKeys = <String, GlobalKey>{};
  String? _highlightedId;

  BaseItem get season => widget.season;
  List<BaseItem> get episodes => widget.episodes;
  EmbyClient get client => widget.client;
  bool get loading => widget.loading;
  Object? get error => widget.error;

  /// "Jump to episode": ask for a number, scroll to it and flag the row.
  Future<void> _jumpToEpisode() async {
    final l10n = AppLocalizations.of(context);
    final number = await showDialog<int>(
      context: context,
      builder: (_) => const _JumpToEpisodeDialog(),
    );
    if (number == null || !mounted) return;
    final target = episodes.where((e) => e.indexNumber == number).firstOrNull;
    if (target == null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(l10n.episodeNotFound(number))));
      return;
    }
    setState(() => _highlightedId = target.id);
    final key = _rowKeys[target.id];
    if (key?.currentContext != null) {
      await Scrollable.ensureVisible(
        key!.currentContext!,
        alignment: 0.2,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 22, 34, 50),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
                label: Text(l10n.backToOverview),
              ),
              const Spacer(),
              if (episodes.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('jump-episode'),
                  onPressed: _jumpToEpisode,
                  icon: const Icon(Icons.tag_rounded, size: 18),
                  label: Text(l10n.jumpToEpisode),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            season.name,
            style: const TextStyle(fontSize: SealType.headlineSmall, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Text(
            l10n.episodeCount(episodes.length),
            style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.label),
          ),
          if (loading) ...[
            const SizedBox(height: 20),
            const LinearProgressIndicator(),
          ],
          if (error != null && episodes.isEmpty && !loading) ...[
            const SizedBox(height: 22),
            SizedBox(
              height: 300,
              child: AdaptiveStateView(
                icon: Icons.error_outline,
                title: l10n.errorTitle,
                message: l10n.errorGeneric,
                details: error.toString(),
                detailsLabel: l10n.errorDetails,
                compact: true,
              ),
            ),
          ] else if (episodes.isEmpty && !loading) ...[
            const SizedBox(height: 40),
            SizedBox(
              height: 260,
              child: AdaptiveStateView(
                icon: Icons.video_library_outlined,
                title: l10n.noEpisodes,
                message: l10n.emptyAddServer,
                compact: true,
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            for (final episode in episodes)
              _EpisodeRow(
                key: _rowKeys.putIfAbsent(episode.id, GlobalKey.new),
                episode: episode,
                client: client,
                highlighted: episode.id == _highlightedId,
                onTap: () => widget.onOpenEpisode(episode),
              ),
          ],
        ],
      ),
    );
  }
}

class _SeasonCard extends StatelessWidget {
  const _SeasonCard(
      {required this.season, required this.client, required this.onTap});
  final BaseItem season;
  final EmbyClient client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 146,
        child: PosterCard(item: season, client: client, onTap: onTap),
      );
}

class _NextUpCard extends StatelessWidget {
  const _NextUpCard(
      {required this.episode, required this.client, required this.onTap});
  final BaseItem episode;
  final EmbyClient client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SealRadius.card),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 760),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.seal.surface,
            border: Border.all(color: context.seal.divider),
            borderRadius: BorderRadius.circular(SealRadius.card),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 190,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Hero(
                    tag: posterHeroTag(episode.id),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(SealRadius.card),
                      child: MediaImage(
                        url: client.primaryImageUrl(episode, maxWidth: 420),
                        headers: client.imageHeaders,
                        icon: Icons.smart_display_outlined,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: SealType.button, fontWeight: FontWeight.w600),
                    ),
                    if (episode.overview?.isNotEmpty == true) ...[
                      const SizedBox(height: 6),
                      Text(
                        episode.overview!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.seal.textSecondary,
                          fontSize: SealType.label,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              CircleAvatar(
                backgroundColor: context.seal.accent,
                foregroundColor: context.seal.onAccent,
                child: const Icon(Icons.play_arrow_rounded),
              ),
            ],
          ),
        ),
      );
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    super.key,
    required this.episode,
    required this.client,
    required this.onTap,
    this.highlighted = false,
  });
  final BaseItem episode;
  final EmbyClient client;
  final VoidCallback onTap;

  /// Accent outline after "jump to episode" lands on this row.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final progress = episode.userData?.playedPercentage;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SealRadius.card),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: highlighted ? context.seal.surfaceHigh : context.seal.surface,
          border: Border.all(
            color: highlighted
                ? Theme.of(context).colorScheme.primary
                : context.seal.divider,
            width: highlighted ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(SealRadius.card),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 190,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(SealRadius.card),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: posterHeroTag(episode.id),
                        child: MediaImage(
                          url: client.primaryImageUrl(episode, maxWidth: 420),
                          headers: client.imageHeaders,
                          icon: Icons.smart_display_outlined,
                        ),
                      ),
                      if (progress != null && progress > 0 && progress < 100)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: progress / 100,
                            minHeight: 3,
                            backgroundColor: Colors.black45,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    episode.indexNumber == null
                        ? episode.name
                        : '${episode.indexNumber}. ${episode.name}',
                    style: const TextStyle(
                        fontSize: SealType.button, fontWeight: FontWeight.w600),
                  ),
                  if (episode.runTimeTicks != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      formatRuntime(l10n, episode.runTimeTicks!),
                      style: TextStyle(
                          color: context.seal.textFaint, fontSize: SealType.caption),
                    ),
                  ],
                  if (episode.overview?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(
                      episode.overview!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: context.seal.textSecondary,
                        fontSize: SealType.label,
                        height: 1.42,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right_rounded, color: context.seal.textFaint),
          ],
        ),
      ),
    );
  }
}

class _SeriesMeta extends StatelessWidget {
  const _SeriesMeta({required this.series});
  final BaseItem series;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final parts = [
      if (series.productionYear != null) '${series.productionYear}',
      if (series.officialRating != null) series.officialRating!,
      if (series.childCount != null) l10n.seasonCount(series.childCount!),
    ];
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (series.communityRating != null)
          RatingBadge(rating: series.communityRating!),
        Text(
          parts.join(' · '),
          style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.body),
        ),
      ],
    );
  }
}

class _SeriesPeople extends StatelessWidget {
  const _SeriesPeople({required this.people, required this.client});
  final List<Person> people;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 135,
        child: AdaptiveHorizontalScroller(
          builder: (context, controller) => ListView.separated(
            controller: controller,
            scrollDirection: Axis.horizontal,
            itemCount: people.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final person = people[index];
              return SizedBox(
                width: 82,
                child: Column(
                  children: [
                    ClipOval(
                      child: SizedBox.square(
                        dimension: 70,
                        child: MediaImage(
                          url: person.hasPrimaryImage
                              ? client.imageUrl(
                                  person.id,
                                  'Primary',
                                  tag: person.primaryImageTag,
                                  maxHeight: 170,
                                )
                              : null,
                          headers: client.imageHeaders,
                          icon: Icons.person_outline,
                        ),
                      ),
                    ),
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: SealType.caption),
                    ),
                    if (person.role?.isNotEmpty == true)
                      Text(
                        person.role!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: context.seal.textFaint, fontSize: SealType.micro),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(fontSize: SealType.section, fontWeight: FontWeight.w700),
      );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

/// Number prompt for "jump to episode"; pops with the parsed episode number.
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

  void _submit() =>
      Navigator.pop(context, int.tryParse(_controller.text.trim()));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.jumpToEpisode),
      content: TextField(
        key: const ValueKey('jump-episode-input'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(hintText: l10n.jumpToEpisodeHint),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('jump-episode-go'),
          onPressed: _submit,
          child: Text(l10n.jump),
        ),
      ],
    );
  }
}
