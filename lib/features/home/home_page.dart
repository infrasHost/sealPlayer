// Home: a rotating hero of unwatched picks, things to resume, and the latest of each library.
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/emby/cached.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/library_prefs.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/film_backdrop.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/media_title.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/section_rail.dart';
import '../library/library_page.dart';
import '../servers/server_editor.dart';

/// Bumped by every intentional Home navigation click.
final _homeRefresh = StateProvider<int>((ref) => 0);

/// Re-requests the whole Home page, once per call. Only the nav click calls it,
/// so a plain rebuild does not reload anything.
void refreshHome(WidgetRef ref) {
  ref.read(_homeRefresh.notifier).state++;
  ref.invalidate(viewsProvider);
  ref.invalidate(resumeProvider);
  ref.invalidate(_latestProvider);
}

/// The server travels with the picks, so a switch never leaves the old account's
/// artwork on screen while the new list loads.
typedef _HeroPicks = ({String serverId, List<BaseItem> items});

/// Five random unwatched titles that have a backdrop. Fixed for the day, so the hero
/// does not reshuffle every time the page is opened; a Home click refreshes it.
/// Kept alive while browsing other routes, so the shared backdrop never refetches.
final _heroProvider = StreamProvider<_HeroPicks>((ref) {
  if (ref.watch(prefHideHero.provider)) return const Stream.empty();
  final serverId = ref.watch(currentServerProvider)?.id ?? '';
  final now = DateTime.now();
  return cachedItems(
    ref,
    'hero|v2|${now.year}-${now.month}-${now.day}',
    refresh: ref.watch(_homeRefresh) > 0,
    (client) async {
      final result = await client.getItems(
        recursive: true,
        includeItemTypes: const ['Movie', 'Series'],
        isPlayed: false,
        limit: 40,
        sortBy: 'Random',
        fields: const [
          'Overview',
          'Genres',
          'CommunityRating',
          'ProductionYear',
          'OfficialRating',
          'ParentLogoItemId',
          'ParentLogoImageTag',
        ],
      );
      return result.items.where((item) => item.hasBackdrop).take(5).toList();
    },
  ).map((items) => (serverId: serverId, items: items));
}, dependencies: [currentServerProvider, embyProvider]);

/// Which hero pick is on screen; the home hero and the shared backdrop both read it.
final _heroIndex = StateProvider<int>((ref) {
  ref.watch(currentServerProvider.select((s) => s?.id));
  return 0;
}, dependencies: [currentServerProvider]);

/// The picks belonging to the account that is active now; empty until its own
/// list has arrived, so no old account's title shows through.
final _currentHeroPicks = Provider<List<BaseItem>>((ref) {
  if (ref.watch(prefHideHero.provider)) return const [];
  final picks = ref.watch(_heroProvider).value;
  if (picks == null ||
      picks.serverId != (ref.watch(currentServerProvider)?.id ?? '')) {
    return const [];
  }
  return picks.items;
}, dependencies: [_heroProvider, currentServerProvider]);

/// The pick every browsing surface paints, or null while none is available.
final _currentHeroProvider = Provider<BaseItem?>((ref) {
  final items = ref.watch(_currentHeroPicks);
  if (items.isEmpty) return null;
  return items[ref.watch(_heroIndex) % items.length];
}, dependencies: [_currentHeroPicks, _heroIndex]);

final resumeProvider = StreamProvider.autoDispose<List<BaseItem>>(
  (ref) => cachedItems(
    ref,
    'resume',
    (client) async => (await client.getResumeItems(limit: 24)).items,
  ),
  dependencies: [currentServerProvider, embyProvider],
);

final _latestProvider = StreamProvider.autoDispose
    .family<List<BaseItem>, String>(
      (ref, viewId) => cachedItems(
        ref,
        'latest|$viewId',
        (client) => client.getLatestItems(parentId: viewId, limit: 24),
      ),
      dependencies: [currentServerProvider, embyProvider],
    );

const _videoLibraries = {
  'movies',
  'tvshows',
  'homevideos',
  'musicvideos',
  null,
};

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final server = ref.watch(currentServerProvider);
    if (server == null && ref.watch(serversProvider).isNotEmpty) {
      return const RevealPrivateServers();
    }
    final hideLibraries = ref.watch(prefHideLibraries.provider);
    final hideHero = ref.watch(prefHideHero.provider);
    final hideResume = ref.watch(prefHideResume.provider);
    final views = hideLibraries
        ? const AsyncData(<BaseItem>[])
        : ref.watch(viewsProvider);
    final signIn =
        server != null && !views.isLoading && needsSignIn(views.error);
    if (!views.hasValue || views.isReloading) {
      if (signIn) {
        return AccountSignInNotice(server: server, error: views.error!);
      }
      return views.hasError && !views.isReloading
          ? ErrorView(
              error: views.error!,
              onRetry: () => ref.invalidate(viewsProvider),
            )
          : ListView(
              padding: EdgeInsets.only(
                top: hideHero ? MediaQuery.paddingOf(context).top : 0,
                bottom: MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (!hideHero) const _HeroPlaceholder(),
                const LoadingView(wide: true),
              ],
            );
    }
    final libraries = [
      for (final view in views.requireValue)
        if (_videoLibraries.contains(view.collectionType)) view,
    ];
    final hero = ref.watch(_currentHeroPicks);
    final resume = hideResume ? null : ref.watch(resumeProvider);
    final latest = {
      for (final view in libraries)
        view.id: ref.watch(_latestProvider(view.id)),
    };
    Widget shelf(
      AsyncValue<List<BaseItem>> value,
      String title, {
      bool wide = false,
      VoidCallback? open,
      required VoidCallback retry,
    }) {
      if (!value.hasValue && !value.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(title, onOpen: open),
            LoadingView(wide: wide),
          ],
        );
      }
      if (value.hasError && !(signIn && needsSignIn(value.error))) {
        final items = value.value ?? const <BaseItem>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (items.isNotEmpty)
              MediaRow(
                title: title,
                items: items,
                wide: wide,
                pager: true,
                onOpen: open,
              )
            else
              SectionTitle(title, onOpen: open),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: SealSpace.browseInset(
                  MediaQuery.sizeOf(context).width,
                ),
              ),
              child: InfoBar(
                title: Text(
                  items.isEmpty
                      ? describeError(l10n, value.error!)
                      : l10n.cachedHomeItems,
                ),
                severity: InfoBarSeverity.warning,
                action: Button(onPressed: retry, child: Text(l10n.retry)),
              ),
            ),
          ],
        );
      }
      return ContentReveal(
        child: MediaRow(
          title: title,
          items: value.value ?? const [],
          wide: wide,
          pager: true,
          onOpen: open,
        ),
      );
    }

    return _HomeSurface(
      key: ValueKey(server?.id),
      hero: hero,
      resume: resume?.value,
      latest: latest,
      views: views.requireValue,
      heroLoading:
          !hideHero && ref.watch(_heroProvider).isLoading && hero.isEmpty,
      index: ref.watch(_heroIndex),
      onShow: (value) => ref.read(_heroIndex.notifier).state = value,
      shelves: [
        if (signIn)
          AccountSignInNotice(
            server: server,
            error: views.error!,
            cachedLabel: l10n.cachedHomeItems,
          ),
        if (resume != null)
          shelf(
            resume,
            l10n.continueWatching,
            wide: true,
            retry: () => ref.invalidate(resumeProvider),
          ),
        if (!hideLibraries) HomeLibraryRail(views: views.requireValue),
        for (final view in libraries)
          shelf(
            latest[view.id]!,
            l10n.latestIn(view.name),
            retry: () => ref.invalidate(_latestProvider(view.id)),
            open: () => context.pushMedia(
              listPath(
                title: view.name,
                parentId: view.id,
                collectionType: view.collectionType,
                library: true,
              ),
            ),
          ),
      ],
    );
  }
}

/// Both paintings share the same cache key, decoded size and authenticated request.
/// Only the backdrop is blurred, never the shelves or their text.
class _HomeSurface extends ConsumerStatefulWidget {
  const _HomeSurface({
    super.key,
    required this.hero,
    required this.resume,
    required this.latest,
    required this.views,
    required this.heroLoading,
    required this.index,
    required this.onShow,
    required this.shelves,
  });
  final List<BaseItem> hero;
  final List<BaseItem>? resume;
  final Map<String, AsyncValue<List<BaseItem>>> latest;
  final List<BaseItem> views;
  final bool heroLoading;
  final int index;
  final ValueChanged<int> onShow;
  final List<Widget> shelves;

  @override
  ConsumerState<_HomeSurface> createState() => _HomeSurfaceState();
}

class _HomeSurfaceState extends ConsumerState<_HomeSurface> {
  final _scroll = ValueNotifier((y: 0.0, max: 0.0));

  bool _trackScroll(ScrollMetrics metrics, int depth) {
    // Horizontal rails have their own viewports, independent of Home.
    if (depth == 0 && metrics.axis == Axis.vertical) {
      _scroll.value = (
        y: metrics.pixels.clamp(0.0, double.infinity),
        max: metrics.maxScrollExtent,
      );
    }
    return false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _warmImages();
  }

  @override
  void didUpdateWidget(covariant _HomeSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _warmImages(oldWidget);
  }

  void _warmImages([_HomeSurface? old]) {
    if (widget.hero != old?.hero) {
      warmEmbyImages(ref, [
        for (final item in widget.hero) ...[
          _backdrop(item),
          if (item.logo case final logo?)
            EmbyImage(
              itemId: logo.itemId,
              tag: logo.tag,
              type: 'Logo',
              width: 840,
            ),
        ],
      ], decode: true);
    }
    if (widget.resume != old?.resume) {
      final resume = widget.resume;
      warmMediaCards(
        ref,
        resume ?? const [],
        wide: true,
        isCurrent: () => widget.resume == resume,
      );
    }
    if (widget.views != old?.views) {
      final views = widget.views;
      warmEmbyImages(
        ref,
        views.map(libraryArtwork),
        isCurrent: () => widget.views == views,
      );
    }
    for (final entry in widget.latest.entries) {
      final items = entry.value.value;
      if (items != null && items != old?.latest[entry.key]?.value) {
        warmMediaCards(
          ref,
          items,
          isCurrent: () => widget.latest[entry.key]?.value == items,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final items = widget.hero;
    final current = items.isEmpty ? 0 : widget.index % items.length;
    final item = items.isEmpty ? null : items[current];
    final heroHeight = _heroMinHeight(context);
    final inset = SealSpace.browseInset(MediaQuery.sizeOf(context).width);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (item != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: heroHeight,
            child: IgnorePointer(
              child: ValueListenableBuilder(
                valueListenable: _scroll,
                child: _HeroArtwork(item),
                builder: (context, scroll, child) => Transform.translate(
                  offset: Offset(0, reduceMotion ? 0 : -scroll.y * .45),
                  child: Opacity(
                    opacity: 1 - _fade(scroll.y / (heroHeight * .92)),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _trackScroll(n.metrics, n.depth),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _trackScroll(n.metrics, n.depth),
            child: ListView(
              padding: EdgeInsets.only(
                top: item == null && !widget.heroLoading ? insets.top : 0,
                bottom: insets.bottom + SealSpace.md,
              ),
              children: [
                if (widget.heroLoading) const _HeroPlaceholder(),
                if (item != null)
                  ValueListenableBuilder(
                    valueListenable: _scroll,
                    child: ContentReveal(
                      child: _Hero(
                        items: items,
                        index: current,
                        onShow: widget.onShow,
                      ),
                    ),
                    builder: (context, scroll, child) => TickerMode(
                      enabled: scroll.y < heroHeight,
                      child: Opacity(
                        key: const Key('homeHeroForeground'),
                        opacity:
                            1 -
                            .75 * _fade((scroll.y / heroHeight - .55) / .45),
                        child: child,
                      ),
                    ),
                  ),
                ...widget.shelves,
              ],
            ),
          ),
        ),
        IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: _scroll,
            builder: (context, scroll, _) {
              final sides = item == null
                  ? _edgeFade(scroll.y / 96)
                  : _edgeFade((scroll.y / heroHeight - .5) / .5);
              // Even a short page starts with a clear bottom edge.
              final bottomRange = scroll.max.clamp(0.0, 200.0);
              final bottom = bottomRange > 0
                  ? _edgeFade(1 - (scroll.max - scroll.y) / bottomRange)
                  : 0.0;
              Widget edge(String key, Alignment side, double opacity) => Align(
                alignment: side,
                child: SizedBox(
                  width: side.x == 0 ? double.infinity : inset,
                  height: side.y == 0 ? double.infinity : inset,
                  child: Opacity(
                    key: Key(key),
                    opacity: opacity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: side,
                          end: -side,
                          colors: const [Color(0xB3080A0E), Color(0x00080A0E)],
                        ),
                      ),
                    ),
                  ),
                ),
              );
              return Stack(
                children: [
                  edge('homeEdgeLeft', Alignment.centerLeft, sides),
                  edge('homeEdgeRight', Alignment.centerRight, sides),
                  edge('homeEdgeTop', Alignment.topCenter, sides),
                  edge('homeEdgeBottom', Alignment.bottomCenter, bottom),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

double _fade(double progress) =>
    Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));

// Smoothstep keeps both ends flat and follows the scroll position directly.
double _edgeFade(double progress) {
  final t = progress.clamp(0.0, 1.0);
  return .5 * t * t * (3 - 2 * t);
}

double _heroMinHeight(BuildContext context) {
  final height = MediaQuery.sizeOf(context).height;
  final preview =
      SectionTitle.singleLineHeight(context) + MediaRow.wideCoverHeight / 2;
  return (height - preview).clamp(288.0, double.infinity);
}

class _HeroPlaceholder extends StatelessWidget {
  const _HeroPlaceholder();
  @override
  Widget build(BuildContext context) {
    final inset = SealSpace.browseInset(MediaQuery.sizeOf(context).width);
    final top = MediaQuery.paddingOf(context).top + SealSpace.xs;
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, top, inset, SealSpace.lg),
      child: SkeletonBox(
        width: double.infinity,
        height: _heroMinHeight(context) - top - SealSpace.lg,
        borderRadius: 14,
      ),
    );
  }
}

EmbyImage _backdrop(BaseItem item) => EmbyImage(
  itemId: item.id,
  tag: item.backdropImageTag,
  type: 'Backdrop',
  width: 1920,
  alignment: Alignment.topCenter,
  fallback: const ColoredBox(color: SealColors.backgroundDeep),
);

/// The shared, full-window blurred painting of the hero pick Home is showing.
///
/// Home and every other browsing route can stack this under their page. It reads
/// the same pick and index, so it follows the carousel without a second rotation,
/// fetch or account-scoped image. Reduced motion and the cached layer live in
/// [FilmBackdrop].
class HomeBackdrop extends ConsumerWidget {
  const HomeBackdrop({
    super.key,
    this.blur = 34,
    this.scrim = const Color(0xB4101318),
  });

  final double blur;
  final Color? scrim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(_currentHeroProvider);
    return FilmBackdrop(
      // A new account starts fresh instead of fading out the old one's image.
      key: ValueKey(ref.watch(currentServerProvider)?.id),
      blur: blur,
      scrim: scrim,
      artworkKey: ValueKey(
        item == null ? 'none' : '${item.id}/${item.backdropImageTag}',
      ),
      artwork: item == null
          ? const SizedBox.expand(key: ValueKey('none'))
          : SizedBox.expand(
              key: ValueKey('${item.id}/${item.backdropImageTag}'),
              child: _backdrop(item),
            ),
    );
  }
}

class _HeroArtwork extends StatelessWidget {
  const _HeroArtwork(this.item);
  final BaseItem item;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: const Key('homeHeroArtwork'),
    // Extend the mask past the clip to cover the last fractional device pixel.
    child: Stack(
      children: [
        Positioned.fill(
          bottom: -2,
          child: ShaderMask(
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
              stops: [0, .6, .97],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 450),
                  child: SizedBox.expand(
                    key: ValueKey(item.id),
                    child: _backdrop(item),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xA80A0D12),
                        Color(0x520A0D12),
                        Color(0x000A0D12),
                      ],
                      stops: [0, .40, .85],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Hero extends StatefulWidget {
  const _Hero({required this.items, required this.index, required this.onShow});
  final int index;
  final ValueChanged<int> onShow;
  final List<BaseItem> items;

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  Timer? _timer;
  int get _index => widget.index;
  var _hovered = false;
  var _focused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context)) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 8), (_) {
      // The user may be about to click a focused or hovered control.
      if (!_hovered && !_focused && widget.items.length > 1) {
        _show(_index + 1);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _show(int index) => widget.onShow(index % widget.items.length);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final typography = FluentTheme.of(context).typography;
    final item = widget.items[_index % widget.items.length];
    final meta = [
      if (item.productionYear != null) '${item.productionYear}',
      if (item.officialRating?.isNotEmpty ?? false) item.officialRating!,
      ...item.genres.take(3),
    ];
    final top = MediaQuery.paddingOf(context).top;
    final inset = SealSpace.browseInset(MediaQuery.sizeOf(context).width);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final multiple = widget.items.length > 1;
    final arrowsShown = multiple && (_hovered || _focused);
    return ConstrainedBox(
      key: const Key('homeHero'),
      constraints: BoxConstraints(minHeight: _heroMinHeight(context)),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (value) => setState(() => _focused = value),
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.passthrough,
              children: [
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      inset + (multiple ? 48 : 0),
                      top,
                      inset + (multiple ? 48 : 0),
                      SealSpace.xxl,
                    ),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: DecoratedBox(
                        key: const Key('heroTextScrim'),
                        decoration: const BoxDecoration(),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              MediaTitle(
                                item: item,
                                meta: meta,
                                style: typography.titleLarge?.copyWith(
                                  height: 1.15,
                                  shadows: const [_heroTextShadow],
                                ),
                                metaStyle: const TextStyle(
                                  color: SealColors.textSecondary,
                                  shadows: [_heroTextShadow],
                                ),
                                height: 66,
                                maxWidth: 420,
                              ),
                              if (item.overview?.isNotEmpty ?? false) ...[
                                SizedBox(
                                  height: narrow ? SealSpace.sm : SealSpace.md,
                                ),
                                Text(
                                  item.overview!,
                                  maxLines: narrow ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: SealColors.textSecondary,
                                    height: 1.55,
                                    shadows: [_heroTextShadow],
                                  ),
                                ),
                              ],
                              SizedBox(
                                height: narrow ? SealSpace.md : SealSpace.xl,
                              ),
                              Button(
                                key: const Key('heroDetails'),
                                onPressed: () => openItem(context, item),
                                child: Text(l10n.viewDetails),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (multiple) ...[
                  Positioned(
                    left: inset,
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(0),
                      child: IgnorePointer(
                        ignoring: !arrowsShown,
                        child: AnimatedOpacity(
                          opacity: arrowsShown ? 1 : 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 150),
                          child: RailArrow(
                            key: const Key('heroPrev'),
                            back: true,
                            tooltip: l10n.rowScrollBack,
                            onPressed: () => _show(_index - 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: inset,
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(2),
                      child: IgnorePointer(
                        ignoring: !arrowsShown,
                        child: AnimatedOpacity(
                          opacity: arrowsShown ? 1 : 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 150),
                          child: RailArrow(
                            key: const Key('heroNext'),
                            back: false,
                            tooltip: l10n.rowScrollForward,
                            onPressed: () => _show(_index + 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (multiple)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: SealSpace.sm,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < widget.items.length; i++)
                          Semantics(
                            button: true,
                            selected: i == _index,
                            label: widget.items[i].name,
                            child: HoverButton(
                              onPressed: () => _show(i),
                              builder: (context, states) => FocusBorder(
                                focused: states.isFocused,
                                style: const FocusThemeData(
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(SealRadius.md),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 9,
                                  ),
                                  child: AnimatedContainer(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 220),
                                    curve: Curves.easeOutCubic,
                                    width: i == _index ? 22 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: i == _index
                                          ? SealColors.accent
                                          : const Color(0x66FFFFFF),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _heroTextShadow = Shadow(
  color: Color(0x99000000),
  blurRadius: 8,
  offset: Offset(0, 2),
);
