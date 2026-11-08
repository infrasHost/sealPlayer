/// Active-server landing page with a backdrop hero, continue watching,
/// libraries and recently-added rows.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/app_preferences.dart';
import '../app/app_state.dart';
import '../app/server_profile.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import 'detail_screen.dart';
import 'library_screen.dart';
import 'theme.dart';
import 'widgets/adaptive_horizontal_scroller.dart';
import 'widgets/adaptive_state_view.dart';
import 'widgets/media_image.dart';
import 'widgets/media_row.dart';
import 'widgets/page_header.dart';
import 'widgets/scoped_media_grid.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeFeed {
  const _HomeFeed({
    required this.hero,
    required this.resume,
    required this.views,
    required this.latestByView,
    required this.partial,
    required this.stale,
  });

  final List<ScopedMediaItem> hero;
  final List<ScopedMediaItem> resume;
  final List<BaseItem> views;
  final Map<String, List<ScopedMediaItem>> latestByView;
  final bool partial;
  final bool stale;
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<_HomeFeed> _feed = _load();

  Future<_HomeFeed> _load() async {
    final app = context.read<AppState>();
    final session = app.activeSession!;
    final serverId = session.profile.id;
    // Daily recommendations (reference: 每日推荐): a random pick of unplayed
    // titles, cached per calendar day so the set holds until tomorrow.
    final today = DateTime.now();
    final day = '${today.year}-${today.month}-${today.day}';
    final results = await Future.wait([
      app.loadServerItems(
        serverId,
        cacheNamespace: 'home|recommend|$day',
        refreshInBackground: false,
        loader: (client) => client.getItems(
          recursive: true,
          includeItemTypes: const ['Movie', 'Series'],
          isPlayed: false,
          limit: 40,
          sortBy: 'Random',
        ),
      ),
      app.loadServerItems(
        serverId,
        cacheNamespace: 'home|resume',
        loader: (client) => client.getResumeItems(limit: 24),
      ),
      app.loadServerItems(
        serverId,
        cacheNamespace: 'home|views',
        loader: (client) async => ItemsResult(
          items: await client.getUserViews(),
        ),
      ),
    ]);
    final heroResult = results[0];
    final resumeResult = results[1];
    final viewResult = results[2];
    final enabled = session.profile.enabledLibraryIds;
    final views = viewResult.items
        .map((item) => item.item)
        .where((view) =>
            (view.collectionType == 'movies' ||
                view.collectionType == 'tvshows' ||
                view.collectionType == 'homevideos') &&
            (enabled.isEmpty || enabled.contains(view.id)))
        .toList();

    final latestResults = await Future.wait([
      for (final view in views)
        app.loadServerItems(
          serverId,
          cacheNamespace: 'home|latest|${view.id}',
          loader: (client) async => ItemsResult(
            items: await client.getLatestItems(parentId: view.id, limit: 24),
          ),
        ),
    ]);
    final latestByView = <String, List<ScopedMediaItem>>{
      for (var i = 0; i < views.length; i++)
        views[i].id: latestResults[i].items,
    };
    // Ratings / genres the user filtered out never make the rail.
    final filter = recommendFilterEntries(app.preferences.recommendFilter);
    bool allowed(ScopedMediaItem scoped) =>
        scoped.item.hasBackdrop &&
        !matchesRecommendFilter(
          filter,
          officialRating: scoped.item.officialRating,
          genres: scoped.item.genres,
        );
    final hero = heroResult.items.where(allowed).take(5).toList();
    if (hero.length < 5) {
      for (final fallback in resumeResult.items.where(allowed)) {
        if (hero.any((item) => item.key == fallback.key)) continue;
        hero.add(fallback);
        if (hero.length == 5) break;
      }
    }
    final all = [...results, ...latestResults];
    return _HomeFeed(
      hero: hero,
      resume: resumeResult.items,
      views: views,
      latestByView: latestByView,
      partial: all.any((result) => result.hasPartialFailure),
      stale: all.any((result) => result.hasStaleData),
    );
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _feed = next;
    });
    await next;
  }

  void _open(ScopedMediaItem item) => openScopedMedia(context, item);

  void _openLibrary(BaseItem view) {
    final serverId = context.read<AppState>().activeServerId;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: libraryPageRouteName),
        builder: (_) => LibraryScreen(
          serverId: serverId,
          initialLibrary: view,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final l10n = AppLocalizations.of(context);
    final session = app.activeSession!;
    final client = session.client!;
    final preferences = app.preferences;
    return FutureBuilder<_HomeFeed>(
      future: _feed,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done &&
            snapshot.data == null) {
          return const MediaGridSkeleton(itemCount: 10);
        }
        if (snapshot.hasError && snapshot.data == null) {
          return _HomeError(error: snapshot.error!, onRetry: _refresh);
        }
        final feed = snapshot.data!;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 46),
            children: [
              if (!preferences.hideHero && feed.hero.isNotEmpty)
                _HomeHero(
                  items: feed.hero,
                  session: session,
                  client: client,
                  onOpen: _open,
                )
              else
                PageHeader(
                  title: l10n.home,
                  subtitle: session.profile.displayName,
                ),
              if (feed.partial)
                PartialResultBanner(message: l10n.partialFailure),
              if (feed.stale)
                PartialResultBanner(
                  message: l10n.staleCacheNotice,
                  warning: true,
                ),
              if (!preferences.hideContinueWatching)
                MediaRow(
                  title: l10n.continueWatching,
                  items: feed.resume.map((item) => item.item).toList(),
                  client: client,
                  wide: true,
                  showParentTitle: true,
                  onTapItem: (item) => _open(
                    ScopedMediaItem(serverId: session.profile.id, item: item),
                  ),
                ),
              if (!preferences.hideLibraries && feed.views.isNotEmpty)
                _LibraryStrip(
                  views: feed.views,
                  client: client,
                  onOpen: _openLibrary,
                ),
              for (final view in feed.views)
                MediaRow(
                  title: '${l10n.latestAdded} · ${view.name}',
                  items: (feed.latestByView[view.id] ?? const [])
                      .map((item) => item.item)
                      .toList(),
                  client: client,
                  onTapItem: (item) => _open(
                    ScopedMediaItem(serverId: session.profile.id, item: item),
                  ),
                  onSeeAll: () => _openLibrary(view),
                ),
              if (feed.resume.isEmpty &&
                  feed.views.every(
                    (view) => (feed.latestByView[view.id] ?? const []).isEmpty,
                  ))
                SizedBox(
                  height: 320,
                  child: AdaptiveStateView(
                    icon: Icons.movie_filter_outlined,
                    title: l10n.noContent,
                    message: l10n.emptyAddServer,
                    actionLabel: l10n.retry,
                    onAction: _refresh,
                    compact: true,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HomeHero extends StatefulWidget {
  const _HomeHero({
    required this.items,
    required this.session,
    required this.client,
    required this.onOpen,
  });

  final List<ScopedMediaItem> items;
  final ServerSession session;
  final EmbyClient client;
  final ValueChanged<ScopedMediaItem> onOpen;

  @override
  State<_HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<_HomeHero> {
  final _controller = PageController();
  Timer? _timer;
  int _index = 0;
  bool _launching = false;

  @override
  void initState() {
    super.initState();
    if (widget.items.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (!_controller.hasClients) return;
        final next = (_index + 1) % widget.items.length;
        _controller.animateToPage(
          next,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _play(ScopedMediaItem scoped) async {
    if (scoped.item.type == 'Series') {
      widget.onOpen(scoped);
      return;
    }
    final service = widget.session.playback;
    if (!widget.session.isOnline || service == null || _launching) return;
    setState(() => _launching = true);
    try {
      final result = await service.play(
        scoped.item,
        startTicks: scoped.item.userData?.playbackPositionTicks ?? 0,
      );
      if (!result.ok && mounted) {
        final parts = <String>[
          if (result.lastPlaybackError != null &&
              result.lastPlaybackError!.isNotEmpty)
            result.lastPlaybackError!,
          if (result.stderr.trim().isNotEmpty) result.stderr.trim(),
          AppLocalizations.of(context).playbackFailedHint,
        ];
        _showPlaybackError(parts.join('\n'));
      }
    } catch (error) {
      // prepare()/PlaybackInfo can fail before the player even launches (for
      // example when the server offers no direct-play source at all). Surface
      // that too instead of leaving the button silently unresponsive.
      if (mounted) _showPlaybackError(error.toString());
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  void _showPlaybackError(String detail) {
    final l10n = AppLocalizations.of(context);
    final message = detail.isEmpty
        ? '${l10n.errorTitle}: ${l10n.errorGeneric}'
        : '${l10n.errorTitle}: ${l10n.errorGeneric}\n'
            '${l10n.errorDetails}: $detail';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 390,
      child: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.items.length,
            onPageChanged: (value) => setState(() => _index = value),
            itemBuilder: (context, index) {
              final scoped = widget.items[index];
              final item = scoped.item;
              final backdrop = widget.client.backdropUrl(item, maxWidth: 1600);
              return Stack(
                fit: StackFit.expand,
                children: [
                  Hero(
                    tag: posterHeroTag(item.id),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      builder: (context, opacity, child) =>
                          Opacity(opacity: opacity, child: child),
                      child: MediaImage(
                        url: backdrop,
                        headers: widget.client.imageHeaders,
                        alignment: Alignment.topCenter,
                        icon: Icons.landscape_outlined,
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          Color(0xF5171717),
                          Color(0xB8171717),
                          Color(0x27171717),
                        ],
                        stops: [0, .42, .78],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, context.seal.background],
                        stops: const [.68, 1],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(36, 48, 36, 48),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: SealType.displayLarge,
                                height: 1.05,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.8,
                              ),
                            ),
                            const SizedBox(height: 13),
                            Text(
                              _heroMeta(item),
                              style: TextStyle(
                                color: context.seal.textSecondary,
                                fontSize: SealType.body,
                              ),
                            ),
                            if (item.overview?.isNotEmpty == true) ...[
                              const SizedBox(height: 13),
                              Text(
                                item.overview!,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: context.seal.textSecondary,
                                  height: 1.55,
                                  fontSize: SealType.body,
                                ),
                              ),
                            ],
                            const SizedBox(height: 22),
                            Wrap(
                              spacing: 10,
                              children: [
                                FilledButton.icon(
                                  onPressed:
                                      widget.session.isOnline && !_launching
                                          ? () => _play(scoped)
                                          : null,
                                  icon: _launching
                                      ? SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: context.seal.onAccent,
                                          ),
                                        )
                                      : const Icon(Icons.play_arrow_rounded),
                                  label: Text(
                                    item.userData?.playbackPositionTicks != 0
                                        ? l10n.resume
                                        : l10n.play,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => widget.onOpen(scoped),
                                  icon: const Icon(Icons.info_outline_rounded),
                                  label: Text(l10n.details),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          Positioned(
            left: 36,
            bottom: 20,
            child: Row(
              children: [
                for (var i = 0; i < widget.items.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: i == _index ? 20 : 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: i == _index
                          ? Theme.of(context).colorScheme.primary
                          : Colors.white38,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _heroMeta(BaseItem item) => [
        if (item.productionYear != null) '${item.productionYear}',
        if (item.officialRating?.isNotEmpty == true) item.officialRating!,
        if (item.genres.isNotEmpty) item.genres.take(3).join(' · '),
      ].join('   ·   ');
}

class _LibraryStrip extends StatelessWidget {
  const _LibraryStrip({
    required this.views,
    required this.client,
    required this.onOpen,
  });

  final List<BaseItem> views;
  final EmbyClient client;
  final ValueChanged<BaseItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Text(
              l10n.libraries,
              style: const TextStyle(fontSize: SealType.section, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 118,
            child: AdaptiveHorizontalScroller(
              builder: (context, controller) => ListView.separated(
                controller: controller,
                padding: const EdgeInsets.symmetric(horizontal: 28),
                scrollDirection: Axis.horizontal,
                itemCount: views.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final view = views[index];
                  final url = client.primaryImageUrl(view, maxWidth: 440) ??
                      client.backdropUrl(view, maxWidth: 440);
                  return InkWell(
                    onTap: () => onOpen(view),
                    borderRadius: BorderRadius.circular(SealRadius.card),
                    child: SizedBox(
                      width: 205,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(SealRadius.card),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            MediaImage(
                              url: url,
                              headers: client.imageHeaders,
                              icon: Icons.folder_outlined,
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black87,
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(13),
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: Text(
                                  view.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: SealType.button,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeError extends StatelessWidget {
  const _HomeError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AdaptiveStateView(
      icon: Icons.error_outline,
      title: l10n.errorTitle,
      message: l10n.errorGeneric,
      actionLabel: l10n.retry,
      onAction: onRetry,
      details: error.toString(),
      detailsLabel: l10n.errorDetails,
    );
  }
}
