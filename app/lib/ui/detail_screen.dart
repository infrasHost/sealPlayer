/// Movie and episode detail page with source/track preparation, chapters,
/// optimistic user-state updates and server-scoped playback.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../emby/models/media_source_info.dart';
import '../l10n/app_localizations.dart';
import '../player/external_player.dart';
import '../player/prepared_playback.dart';
import 'formatters.dart';
import 'item_list_screen.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/media_image.dart';
import 'widgets/poster_card.dart';

/// Stable tag for the poster shared-element (Hero) transition between the
/// home, series and detail pages. Keyed by item id so it survives list
/// reordering and stays unique within a route.
String posterHeroTag(String itemId) => 'seal-poster-$itemId';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.item, this.serverId});

  final BaseItem item;
  final String? serverId;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late final String _serverId;
  late BaseItem _item = widget.item;
  PreparedPlayback? _prepared;
  PlaybackSelection? _selection;
  List<BaseItem> _similar = const [];
  // "More from <series / studio>" rail.
  List<BaseItem> _moreFrom = const [];
  String _moreFromLabel = '';
  bool _loading = true;
  bool _launching = false;
  bool _updatingFavorite = false;
  bool _updatingPlayed = false;
  late bool _favorite = widget.item.userData?.isFavorite ?? false;
  late bool _played = widget.item.userData?.played ?? false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppState>();
    _serverId = widget.serverId ?? app.activeServerId ?? '';
    _load();
  }

  ServerSession? _session(AppState app) => app.sessionFor(_serverId);

  Future<void> _load() async {
    final app = context.read<AppState>();
    final session = _session(app);
    final client = session?.client;
    if (client == null) {
      setState(() {
        _loading = false;
        _error = StateError('server unavailable');
      });
      return;
    }
    BaseItem item = _item;
    Object? detailError;
    try {
      item = await client.getItem(widget.item.id);
    } catch (error) {
      detailError = error;
    }

    PreparedPlayback? prepared;
    final service = session!.playback;
    if (service != null) {
      try {
        prepared = await service.prepare(item);
      } catch (error) {
        detailError ??= error;
      }
    }

    List<BaseItem> similar = const [];
    try {
      similar = (await client.getSimilar(item.id, limit: 20)).items;
    } catch (_) {
      // Similar content is optional and never blocks the core detail page.
    }
    // "More from": episodes → the rest of the season; otherwise the first
    // studio's other titles.
    var moreFrom = const <BaseItem>[];
    var moreFromLabel = '';
    try {
      if (item.type == 'Episode' && item.seriesId != null) {
        moreFromLabel = item.seriesName ?? '';
        moreFrom = (await client.getEpisodes(
          item.seriesId!,
          seasonId: item.seasonId,
        ))
            .items
            .where((e) => e.id != item.id)
            .toList();
      } else if (item.studioIds.any((id) => id.isNotEmpty)) {
        final index = item.studioIds.indexWhere((id) => id.isNotEmpty);
        moreFromLabel = item.studios[index];
        moreFrom = (await client.getItems(
          recursive: true,
          includeItemTypes: const ['Movie', 'Series'],
          studioIds: [item.studioIds[index]],
          limit: 20,
        ))
            .items
            .where((e) => e.id != item.id)
            .toList();
      }
    } catch (_) {
      // Optional rail.
    }
    if (!mounted) return;
    setState(() {
      _item = item;
      _favorite = item.userData?.isFavorite ?? _favorite;
      _played = item.userData?.played ?? _played;
      _prepared = prepared;
      _selection = prepared?.defaultSelection(app.preferences.player);
      _similar = similar;
      _moreFrom = moreFrom;
      _moreFromLabel = moreFromLabel;
      _error = detailError;
      _loading = false;
    });
  }

  Future<void> _removeFromResume() async {
    final session = _session(context.read<AppState>());
    if (session == null || !session.isOnline) {
      _message(AppLocalizations.of(context).offlineWrites);
      return;
    }
    try {
      await session.client!.hideFromResume(_item.id);
      if (!mounted) return;
      _message(AppLocalizations.of(context).removedFromResume);
      await _load();
    } catch (error) {
      if (mounted) _message(error.toString());
    }
  }

  Future<void> _markProgress() async {
    final session = _session(context.read<AppState>());
    final runTime = _item.runTimeTicks;
    if (session == null || !session.isOnline || runTime == null) {
      _message(AppLocalizations.of(context).offlineWrites);
      return;
    }
    final current = _item.userData?.playbackPositionTicks ?? 0;
    final percent = await showDialog<double>(
      context: context,
      builder: (_) => _ProgressDialog(
        initialPercent:
            runTime == 0 ? 0 : (current / runTime * 100).clamp(0, 100),
        runTimeTicks: runTime,
      ),
    );
    if (percent == null || !mounted) return;
    try {
      await session.client!.setPlaybackPosition(
        _item.id,
        positionTicks: (runTime * percent / 100).round(),
        mediaSourceId: _prepared?.mediaSources.firstOrNull?.id,
      );
      await _load();
    } catch (error) {
      if (mounted) _message(error.toString());
    }
  }

  Future<void> _play({required bool resume, int? startTicks}) async {
    final app = context.read<AppState>();
    final session = _session(app);
    if (session == null || !session.isOnline || session.playback == null) {
      _message(AppLocalizations.of(context).staleCacheNotice);
      return;
    }
    var prepared = _prepared;
    var selection = _selection;
    if (prepared == null || selection == null) {
      try {
        prepared = await session.playback!.prepare(_item);
        selection = prepared.defaultSelection(app.preferences.player);
        if (!mounted) return;
        setState(() {
          _prepared = prepared;
          _selection = selection;
        });
      } catch (_) {
        if (!mounted) return;
        _message(AppLocalizations.of(context).noPlayback);
        return;
      }
    }
    setState(() => _launching = true);
    try {
      final result = await session.playback!.playPrepared(
        prepared,
        selection: selection,
        startTicks: startTicks ??
            (resume ? (_item.userData?.playbackPositionTicks ?? 0) : 0),
      );
      if (!result.ok && mounted) {
        final l10n = AppLocalizations.of(context);
        // Prefer the structured, redacted reason from playback-error over raw
        // stderr, and always point at the always-on diagnostic log.
        final detail = result.lastPlaybackError ?? result.stderr;
        _message(
          detail.isNotEmpty
              ? '$detail\n${l10n.playbackFailedHint}'
              : l10n.errorGeneric,
        );
      }
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  /// Reference: 使用外部 mpv 播放 — resumes from the saved position.
  Future<void> _playExternal(ExternalPlayerKind kind) async {
    final app = context.read<AppState>();
    final session = _session(app);
    final l10n = AppLocalizations.of(context);
    if (session == null || !session.isOnline || session.playback == null) {
      _message(l10n.staleCacheNotice);
      return;
    }
    final prepared = _prepared;
    final selection = _selection;
    if (prepared == null || selection == null) {
      _message(l10n.noPlayback);
      return;
    }
    setState(() => _launching = true);
    try {
      final result = await session.playback!.playExternal(
        prepared,
        selection: selection,
        kind: kind,
      );
      if (!result.ok && mounted) {
        final l10n = AppLocalizations.of(context);
        // Prefer the structured, redacted reason from playback-error over raw
        // stderr, and always point at the always-on diagnostic log.
        final detail = result.lastPlaybackError ?? result.stderr;
        _message(
          detail.isNotEmpty
              ? '$detail\n${l10n.playbackFailedHint}'
              : l10n.errorGeneric,
        );
      }
      if (mounted) await _load();
    } on ExternalPlayerNotFound catch (error) {
      if (mounted) _message(l10n.externalPlayerNotFound(error.executable));
    } catch (error) {
      if (mounted) _message(error.toString());
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Future<void> _toggleFavorite() async {
    final session = _session(context.read<AppState>());
    if (session == null || !session.isOnline || _updatingFavorite) {
      _message(AppLocalizations.of(context).offlineWrites);
      return;
    }
    final previous = _favorite;
    setState(() {
      _favorite = !previous;
      _updatingFavorite = true;
    });
    try {
      await session.client!.setFavorite(_item.id, !previous);
    } catch (error) {
      if (mounted) {
        setState(() => _favorite = previous);
        _message(error.toString());
      }
    } finally {
      if (mounted) setState(() => _updatingFavorite = false);
    }
  }

  Future<void> _togglePlayed() async {
    final session = _session(context.read<AppState>());
    if (session == null || !session.isOnline || _updatingPlayed) {
      _message(AppLocalizations.of(context).offlineWrites);
      return;
    }
    final previous = _played;
    setState(() {
      _played = !previous;
      _updatingPlayed = true;
    });
    try {
      await session.client!.setPlayed(_item.id, !previous);
    } catch (error) {
      if (mounted) {
        setState(() => _played = previous);
        _message(error.toString());
      }
    } finally {
      if (mounted) setState(() => _updatingPlayed = false);
    }
  }

  void _selectSource(String sourceId) {
    final prepared = _prepared;
    if (prepared == null || _selection?.mediaSourceId == sourceId) return;
    final sourceOnly = PreparedPlayback(
      item: _item,
      mediaSources: [prepared.source(sourceId)],
    );
    setState(() {
      _selection = sourceOnly.defaultSelection(
        context.read<AppState>().preferences.player,
      );
    });
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final session = _session(app);
    final client = session?.client;
    if (client == null) {
      return _Unavailable(error: _error);
    }
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            key: const ValueKey('detail-overlap-sliver'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DetailHeader(
                  item: _item,
                  client: client,
                  refreshing: _loading,
                  onRefresh: _load,
                ),
                if (_loading) const LinearProgressIndicator(),
                _DetailBody(
                  item: _item,
                  client: client,
                  session: session!,
                  prepared: _prepared,
                  selection: _selection,
                  similar: _similar,
                  moreFrom: _moreFrom,
                  moreFromLabel: _moreFromLabel,
                  onRemoveFromResume: _removeFromResume,
                  onMarkProgress: _markProgress,
                  favorite: _favorite,
                  played: _played,
                  launching: _launching,
                  updatingFavorite: _updatingFavorite,
                  updatingPlayed: _updatingPlayed,
                  detailError: _error,
                  onPlay: () => _play(resume: false),
                  onResume: () => _play(resume: true),
                  onPlayExternal: _playExternal,
                  onFavorite: _toggleFavorite,
                  onPlayed: _togglePlayed,
                  onSource: _selectSource,
                  onSelection: (selection) =>
                      setState(() => _selection = selection),
                  onChapter: (chapter) => _play(
                    resume: false,
                    startTicks: chapter.startPositionTicks,
                  ),
                  onSimilar: (item) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DetailScreen(
                        item: item,
                        serverId: _serverId,
                      ),
                    ),
                  ),
                  // Cast → everything on this server featuring that person.
                  onPerson: (person) => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ItemListScreen(
                        parent: person.toBaseItem(),
                        serverId: _serverId,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({
    required this.item,
    required this.client,
    required this.refreshing,
    required this.onRefresh,
  });

  final BaseItem item;
  final EmbyClient client;
  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => SizedBox(
        key: const ValueKey('detail-hero'),
        height: 370,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _DetailHero(item: item, client: client),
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
                actions: [
                  IconButton(
                    tooltip: AppLocalizations.of(context).refreshDetails,
                    onPressed: refreshing ? null : onRefresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _DetailHero extends StatelessWidget {
  const _DetailHero({required this.item, required this.client});

  final BaseItem item;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) {
    final backdrop = client.backdropUrl(item, maxWidth: 1600);
    return Stack(
      fit: StackFit.expand,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
          child: MediaImage(
            url: backdrop,
            headers: client.imageHeaders,
            alignment: Alignment.topCenter,
            icon: Icons.landscape_outlined,
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0x54171717),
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
              colors: [Color(0xB5171717), Colors.transparent],
              stops: [0, .55],
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.item,
    required this.client,
    required this.session,
    required this.prepared,
    required this.selection,
    required this.similar,
    required this.favorite,
    required this.played,
    required this.launching,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.detailError,
    required this.onPlay,
    required this.onResume,
    required this.onPlayExternal,
    required this.onFavorite,
    required this.onPlayed,
    required this.onSource,
    required this.onSelection,
    required this.onChapter,
    required this.onSimilar,
    required this.onPerson,
    required this.moreFrom,
    required this.moreFromLabel,
    required this.onRemoveFromResume,
    required this.onMarkProgress,
  });

  final BaseItem item;
  final EmbyClient client;
  final ServerSession session;
  final PreparedPlayback? prepared;
  final PlaybackSelection? selection;
  final List<BaseItem> similar;
  final List<BaseItem> moreFrom;
  final String moreFromLabel;
  final VoidCallback onRemoveFromResume;
  final VoidCallback onMarkProgress;
  final bool favorite;
  final bool played;
  final bool launching;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final Object? detailError;
  final VoidCallback onPlay;
  final VoidCallback onResume;
  final ValueChanged<ExternalPlayerKind> onPlayExternal;
  final VoidCallback onFavorite;
  final VoidCallback onPlayed;
  final ValueChanged<String> onSource;
  final ValueChanged<PlaybackSelection> onSelection;
  final ValueChanged<ChapterInfo> onChapter;
  final ValueChanged<BaseItem> onSimilar;
  final ValueChanged<Person> onPerson;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final source = prepared == null || selection == null
        ? null
        : prepared!.source(selection!.mediaSourceId);
    // Keep poster Hero tags unique within this route: the main poster and
    // every recommendation card share one id-based tag namespace.
    final seen = <String>{item.id};
    final similarItems = similar.where((e) => seen.add(e.id)).toList();
    final moreFromItems = moreFrom.where((e) => seen.add(e.id)).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(34, 0, 34, 56),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Transform.translate(
            offset: const Offset(0, -72),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 760;
                final poster = _Poster(item: item, client: client);
                final summary = _Summary(
                  item: item,
                  session: session,
                  prepared: prepared,
                  selection: selection,
                  source: source,
                  favorite: favorite,
                  played: played,
                  launching: launching,
                  updatingFavorite: updatingFavorite,
                  updatingPlayed: updatingPlayed,
                  onPlay: onPlay,
                  onResume: onResume,
                  onPlayExternal: onPlayExternal,
                  onFavorite: onFavorite,
                  onPlayed: onPlayed,
                  onRemoveFromResume: onRemoveFromResume,
                  onMarkProgress: onMarkProgress,
                  onSource: onSource,
                  onSelection: onSelection,
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [poster, const SizedBox(height: 22), summary],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    poster,
                    const SizedBox(width: 28),
                    Expanded(child: summary),
                  ],
                );
              },
            ),
          ),
          if (detailError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 18),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.seal.warning.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(SealRadius.card),
              ),
              child: Text(
                l10n.errorGeneric,
                style: TextStyle(color: context.seal.warning, fontSize: SealType.label),
              ),
            ),
          if (item.overview?.isNotEmpty == true) ...[
            _SectionTitle(l10n.overview),
            const SizedBox(height: 9),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Text(
                item.overview!,
                style: TextStyle(
                  color: context.seal.textSecondary,
                  fontSize: SealType.bodyLarge,
                  height: 1.68,
                ),
              ),
            ),
          ],
          if (item.chapters.isNotEmpty) ...[
            const SizedBox(height: 28),
            _SectionTitle(l10n.chapters),
            const SizedBox(height: 12),
            _ChapterRow(
              item: item,
              client: client,
              onChapter: onChapter,
            ),
          ],
          if (item.people.isNotEmpty) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.cast),
            const SizedBox(height: 12),
            _PeopleRow(
              people: item.people.take(24).toList(),
              client: client,
              onTap: onPerson,
            ),
          ],
          if (similarItems.isNotEmpty) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.similar),
            const SizedBox(height: 12),
            SizedBox(
              height: 270,
              child: AdaptiveHorizontalScroller(
                builder: (context, controller) => ListView.separated(
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  itemCount: similarItems.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (context, index) => SizedBox(
                    width: 132,
                    child: Hero(
                      tag: posterHeroTag(similarItems[index].id),
                      child: Material(
                        type: MaterialType.transparency,
                        child: PosterCard(
                          item: similarItems[index],
                          client: client,
                          onTap: () => onSimilar(similarItems[index]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (moreFromItems.isNotEmpty) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.moreFrom(moreFromLabel)),
            const SizedBox(height: 12),
            SizedBox(
              height: 270,
              child: AdaptiveHorizontalScroller(
                builder: (context, controller) => ListView.separated(
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  itemCount: moreFromItems.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (context, index) => SizedBox(
                    width: 132,
                    child: Hero(
                      tag: posterHeroTag(moreFromItems[index].id),
                      child: Material(
                        type: MaterialType.transparency,
                        child: PosterCard(
                          key: ValueKey('more-from-${moreFromItems[index].id}'),
                          item: moreFromItems[index],
                          client: client,
                          onTap: () => onSimilar(moreFromItems[index]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (item.studios.isNotEmpty || item.externalUrls.isNotEmpty) ...[
            const SizedBox(height: 30),
            Wrap(
              spacing: 40,
              runSpacing: 22,
              children: [
                if (item.studios.isNotEmpty)
                  _LinkGroup(
                    title: l10n.studios,
                    children: [for (final studio in item.studios) Text(studio)],
                  ),
                if (item.externalUrls.isNotEmpty)
                  _LinkGroup(
                    title: l10n.externalLinks,
                    children: [
                      for (final link in item.externalUrls)
                        TextButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse(link.url),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 15),
                          label: Text(link.name),
                        ),
                    ],
                  ),
              ],
            ),
          ],
          if (source != null) ...[
            const SizedBox(height: 30),
            _SectionTitle(l10n.mediaInfo),
            const SizedBox(height: 12),
            _MediaInfo(source: source),
          ],
        ],
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.item, required this.client});
  final BaseItem item;
  final EmbyClient client;

  @override
  Widget build(BuildContext context) => Hero(
        tag: posterHeroTag(item.id),
        child: Container(
          key: const ValueKey('detail-poster'),
          width: 190,
          height: 285,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SealRadius.poster),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black54,
                  blurRadius: 24,
                  offset: Offset(0, 8)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(SealRadius.poster),
            child: MediaImage(
              url: client.primaryImageUrl(item, maxHeight: 680),
              headers: client.imageHeaders,
            ),
          ),
        ),
      );
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.item,
    required this.session,
    required this.prepared,
    required this.selection,
    required this.source,
    required this.favorite,
    required this.played,
    required this.launching,
    required this.updatingFavorite,
    required this.updatingPlayed,
    required this.onPlay,
    required this.onResume,
    required this.onPlayExternal,
    required this.onFavorite,
    required this.onPlayed,
    required this.onSource,
    required this.onSelection,
    required this.onRemoveFromResume,
    required this.onMarkProgress,
  });

  final BaseItem item;
  final ServerSession session;
  final PreparedPlayback? prepared;
  final PlaybackSelection? selection;
  final MediaSourceInfo? source;
  final VoidCallback onRemoveFromResume;
  final VoidCallback onMarkProgress;
  final bool favorite;
  final bool played;
  final bool launching;
  final bool updatingFavorite;
  final bool updatingPlayed;
  final VoidCallback onPlay;
  final VoidCallback onResume;
  final ValueChanged<ExternalPlayerKind> onPlayExternal;
  final VoidCallback onFavorite;
  final VoidCallback onPlayed;
  final ValueChanged<String> onSource;
  final ValueChanged<PlaybackSelection> onSelection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resumeTicks = item.userData?.playbackPositionTicks ?? 0;
    final compactTitle = item.displayTitle.runes.length > 34;
    final external = context.watch<AppState>().preferences.externalPlayers;
    final canPlay = session.isOnline && !launching && selection != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.displayTitle,
          key: const ValueKey('detail-title'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compactTitle ? SealType.title : 32,
            height: compactTitle ? 1.05 : 1.08,
            fontWeight: FontWeight.w700,
            letterSpacing: -.5,
          ),
        ),
        if (item.taglines.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            item.taglines.first,
            style: TextStyle(
              color: context.seal.textSecondary,
              fontSize: SealType.bodyLarge,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        const SizedBox(height: 13),
        _MetaLine(item: item),
        if (item.genres.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final genre in item.genres) Chip(label: Text(genre))
            ],
          ),
        ],
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: session.isOnline && !launching && selection != null
                  ? onPlay
                  : null,
              icon: launching
                  ? SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: context.seal.onAccent),
                    )
                  : const Icon(Icons.play_arrow_rounded),
              label: Text(l10n.play),
            ),
            if (resumeTicks > 0)
              OutlinedButton.icon(
                onPressed: session.isOnline && !launching && selection != null
                    ? onResume
                    : null,
                icon: const Icon(Icons.play_circle_outline_rounded),
                label: Text(
                  '${l10n.resume} · ${formatRuntime(l10n, resumeTicks)}',
                ),
              ),
            // Reference: button for the user's own mpv.
            if (external.mpvEnabled)
              OutlinedButton.icon(
                key: const ValueKey('play-external-mpv'),
                onPressed: canPlay
                    ? () => onPlayExternal(ExternalPlayerKind.mpv)
                    : null,
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(l10n.playWithExternalMpv),
              ),
            _ActionButton(
              active: favorite,
              busy: updatingFavorite,
              icon: favorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              label: favorite ? l10n.unfavorite : l10n.favorite,
              onPressed: onFavorite,
            ),
            _ActionButton(
              active: played,
              busy: updatingPlayed,
              icon: played
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline_rounded,
              label: played ? l10n.unplayed : l10n.markPlayed,
              onPressed: onPlayed,
            ),
            // Less common write actions (reference: item context menu).
            if (item.runTimeTicks != null)
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    key: const ValueKey('detail-mark-progress'),
                    onPressed: onMarkProgress,
                    child: Text(l10n.markProgress),
                  ),
                  if (resumeTicks > 0)
                    MenuItemButton(
                      key: const ValueKey('detail-remove-resume'),
                      onPressed: onRemoveFromResume,
                      child: Text(l10n.removeFromResume),
                    ),
                ],
                builder: (context, controller, _) => OutlinedButton.icon(
                  key: const ValueKey('detail-more-actions'),
                  onPressed: session.isOnline
                      ? () => controller.isOpen
                          ? controller.close()
                          : controller.open()
                      : null,
                  icon: const Icon(Icons.more_horiz_rounded),
                  label: Text(l10n.moreActions),
                ),
              ),
          ],
        ),
        if (prepared != null && selection != null && source != null) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (prepared!.mediaSources.length > 1)
                _SelectionMenu<String>(
                  icon: Icons.video_file_outlined,
                  label: l10n.versions,
                  value: selection!.mediaSourceId,
                  entries: [
                    for (final candidate in prepared!.mediaSources)
                      MapEntry(candidate.id, _sourceLabel(candidate)),
                  ],
                  onSelected: onSource,
                ),
              if (source!.audioStreams.isNotEmpty)
                _SelectionMenu<int>(
                  icon: Icons.audiotrack_rounded,
                  label: l10n.audioTrack,
                  value: selection!.audioStreamIndex ??
                      source!.audioStreams.first.index,
                  entries: [
                    for (final stream in source!.audioStreams)
                      MapEntry(stream.index, stream.label),
                  ],
                  onSelected: (value) => onSelection(
                    selection!.copyWith(audioStreamIndex: value),
                  ),
                ),
              _SelectionMenu<int>(
                icon: Icons.subtitles_outlined,
                label: l10n.subtitleTrack,
                value: selection!.subtitleStreamIndex ?? -1,
                entries: [
                  MapEntry(-1, l10n.off),
                  for (final stream in source!.subtitleStreams)
                    MapEntry(stream.index, stream.label),
                ],
                onSelected: (value) => onSelection(
                  value < 0
                      ? selection!.copyWith(clearSubtitle: true)
                      : selection!.copyWith(subtitleStreamIndex: value),
                ),
              ),
              if (context
                  .read<AppState>()
                  .preferences
                  .player
                  .secondarySubtitles)
                _SelectionMenu<int>(
                  icon: Icons.closed_caption_outlined,
                  label: l10n.secondarySubtitle,
                  value: selection!.secondarySubtitleStreamIndex ?? -1,
                  entries: [
                    MapEntry(-1, l10n.off),
                    for (final stream in source!.subtitleStreams)
                      MapEntry(stream.index, stream.label),
                  ],
                  onSelected: (value) => onSelection(
                    value < 0
                        ? selection!.copyWith(clearSecondarySubtitle: true)
                        : selection!.copyWith(
                            secondarySubtitleStreamIndex: value,
                          ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  static String _sourceLabel(MediaSourceInfo source) {
    final name = source.name?.trim();
    if (name?.isNotEmpty == true) return name!;
    return [
      source.container?.toUpperCase(),
      if (source.bitrate != null)
        '${(source.bitrate! / 1000000).toStringAsFixed(1)} Mbps',
    ].whereType<String>().join(' · ');
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.active,
    required this.busy,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final bool active;
  final bool busy;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox.square(
                dimension: 15,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                icon,
                color: active ? Theme.of(context).colorScheme.primary : null,
              ),
        label: Text(label),
      );
}

class _SelectionMenu<T> extends StatelessWidget {
  const _SelectionMenu({
    required this.icon,
    required this.label,
    required this.value,
    required this.entries,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final T value;
  final List<MapEntry<T, String>> entries;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final selected = entries.where((entry) => entry.key == value);
    return PopupMenuButton<T>(
      initialValue: value,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final entry in entries)
          PopupMenuItem<T>(value: entry.key, child: Text(entry.value)),
      ],
      child: Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: context.seal.surfaceHigh,
          border: Border.all(color: context.seal.divider),
          borderRadius: BorderRadius.circular(SealRadius.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: context.seal.textSecondary),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                '$label · ${selected.isEmpty ? '' : selected.first.value}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: SealType.label),
              ),
            ),
            const SizedBox(width: 5),
            const Icon(Icons.keyboard_arrow_down, size: 16),
          ],
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.item});
  final BaseItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final lastPlayed = item.userData?.lastPlayedDate;
    final showLastPlayed =
        context.watch<AppState>().preferences.showLastPlayedDate;
    final parts = <String>[
      if (item.officialRating?.isNotEmpty == true) item.officialRating!,
      if (item.productionYear != null) '${item.productionYear}',
      if (item.runTimeTicks != null) formatRuntime(l10n, item.runTimeTicks!),
      if (showLastPlayed && lastPlayed != null)
        l10n.lastPlayedOn(
          MaterialLocalizations.of(context).formatCompactDate(
            lastPlayed.toLocal(),
          ),
        ),
    ];
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (item.communityRating != null)
          RatingBadge(rating: item.communityRating!),
        Text(
          parts.join('  ·  '),
          style: TextStyle(color: context.seal.textSecondary, fontSize: SealType.body),
        ),
      ],
    );
  }
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.item,
    required this.client,
    required this.onChapter,
  });

  final BaseItem item;
  final EmbyClient client;
  final ValueChanged<ChapterInfo> onChapter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 132,
      child: AdaptiveHorizontalScroller(
        builder: (context, controller) => ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          itemCount: item.chapters.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final chapter = item.chapters[index];
            final url = client.chapterImageUrl(
              item.id,
              chapter.chapterIndex ?? index,
              tag: chapter.imageTag,
              maxWidth: 320,
            );
            return InkWell(
              onTap: () => onChapter(chapter),
              borderRadius: BorderRadius.circular(SealRadius.card),
              child: SizedBox(
                width: 190,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(SealRadius.card),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MediaImage(
                              url: url,
                              headers: client.imageHeaders,
                              icon: Icons.movie_filter_outlined,
                            ),
                            const Align(
                              alignment: Alignment.center,
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: Colors.black54,
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      chapter.name.isEmpty
                          ? l10n.chapterNumber(index + 1)
                          : chapter.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: SealType.label,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      formatRuntime(l10n, chapter.startPositionTicks),
                      style: TextStyle(
                        color: context.seal.textFaint,
                        fontSize: SealType.micro,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PeopleRow extends StatelessWidget {
  const _PeopleRow({
    required this.people,
    required this.client,
    required this.onTap,
  });

  final List<Person> people;
  final EmbyClient client;
  final ValueChanged<Person> onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 138,
        child: AdaptiveHorizontalScroller(
          builder: (context, controller) => ListView.separated(
            controller: controller,
            scrollDirection: Axis.horizontal,
            itemCount: people.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final person = people[index];
              final url = person.hasPrimaryImage
                  ? client.imageUrl(
                      person.id,
                      'Primary',
                      tag: person.primaryImageTag,
                      maxHeight: 180,
                    )
                  : null;
              return SizedBox(
                width: 82,
                child: InkWell(
                  onTap: () => onTap(person),
                  borderRadius: BorderRadius.circular(SealRadius.card),
                  child: Column(
                    children: [
                      ClipOval(
                        child: SizedBox.square(
                          dimension: 72,
                          child: MediaImage(
                            url: url,
                            headers: client.imageHeaders,
                            icon: Icons.person_outline_rounded,
                          ),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: SealType.caption, fontWeight: FontWeight.w500),
                      ),
                      if (person.role?.isNotEmpty == true)
                        Text(
                          person.role!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: context.seal.textFaint, fontSize: SealType.micro),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
}

class _LinkGroup extends StatelessWidget {
  const _LinkGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 320,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitle(title),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: children),
          ],
        ),
      );
}

class _MediaInfo extends StatelessWidget {
  const _MediaInfo({required this.source});
  final MediaSourceInfo source;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final video =
        source.mediaStreams.where((stream) => stream.isVideo).firstOrNull;
    final values = <(String, String)>[
      (l10n.sourceName, source.name ?? source.path ?? source.id),
      if (source.container != null)
        ('Container', source.container!.toUpperCase()),
      if (video?.width != null && video?.height != null)
        (l10n.resolution, '${video!.width} × ${video.height}'),
      if (source.bitrate != null)
        (
          l10n.bitrate,
          '${(source.bitrate! / 1000000).toStringAsFixed(2)} Mbps'
        ),
      if (source.size != null) (l10n.fileSize, _formatBytes(source.size!)),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final value in values)
          Container(
            width: 230,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.seal.surface,
              border: Border.all(color: context.seal.divider),
              borderRadius: BorderRadius.circular(SealRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.$1,
                  style: TextStyle(color: context.seal.textFaint, fontSize: SealType.micro),
                ),
                const SizedBox(height: 4),
                Text(
                  value.$2,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: SealType.label, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
      ],
    );
  }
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

class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.error});
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: AdaptiveStateView(
        icon: Icons.error_outline,
        title: l10n.errorTitle,
        message: l10n.errorGeneric,
        details: error?.toString(),
        detailsLabel: l10n.errorDetails,
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(1)} KB';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

/// Slider dialog for "mark progress": returns the chosen percentage.
class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({
    required this.initialPercent,
    required this.runTimeTicks,
  });

  final double initialPercent;
  final int runTimeTicks;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  late double _percent = widget.initialPercent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ticks = (widget.runTimeTicks * _percent / 100).round();
    return AlertDialog(
      title: Text(l10n.markProgress),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_percent.round()}% · ${formatRuntime(l10n, ticks)}',
              key: const ValueKey('progress-readout'),
              style: const TextStyle(fontSize: SealType.sectionCompact, fontWeight: FontWeight.w600),
            ),
            Slider(
              key: const ValueKey('progress-slider'),
              value: _percent,
              min: 0,
              max: 100,
              divisions: 100,
              onChanged: (value) => setState(() => _percent = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const ValueKey('progress-submit'),
          onPressed: () => Navigator.pop(context, _percent),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
