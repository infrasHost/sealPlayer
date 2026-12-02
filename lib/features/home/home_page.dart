// Home: a rotating hero of unwatched picks, things to resume, and the latest of each library.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/emby/cached.dart';
import '../../core/emby/models/base_item.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/router/router.dart';
import '../../core/servers/account_scope.dart';
import '../../core/servers/servers.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/media.dart';
import '../../core/widgets/media_title.dart';
import '../../core/widgets/section_rail.dart';
import '../library/library_page.dart';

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

/// Five random unwatched titles that have a backdrop. Fixed for the day, so the hero
/// does not reshuffle every time the page is opened; a Home click refreshes it.
final _heroProvider = StreamProvider.autoDispose<List<BaseItem>>((ref) {
  final now = DateTime.now();
  return cachedItems(
    ref,
    'hero|${now.year}-${now.month}-${now.day}',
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
          'ProductionYear',
          'OfficialRating',
          'ParentLogoItemId',
          'ParentLogoImageTag',
        ],
      );
      return result.items.where((item) => item.hasBackdrop).take(5).toList();
    },
  );
}, dependencies: [currentServerProvider, embyProvider]);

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
    dependencies: [currentServerProvider, embyProvider]);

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
    final views = ref.watch(viewsProvider);
    if (!views.hasValue || views.isReloading) {
      return views.hasError
          ? ErrorView(
              error: views.error!,
              onRetry: () => ref.invalidate(viewsProvider),
            )
          : const LoadingView();
    }
    final libraries = [
      for (final view in views.requireValue)
        if (_videoLibraries.contains(view.collectionType)) view,
    ];
    final hero = ref.watch(_heroProvider).value ?? const <BaseItem>[];
    return _HomeSurface(
      key: ValueKey(ref.watch(currentServerProvider)?.id),
      hero: hero,
      shelves: [
        MediaRow(
          title: l10n.continueWatching,
          items: ref.watch(resumeProvider).value ?? const [],
          wide: true,
          pager: true,
        ),
        HomeLibraryRail(views: views.requireValue),
        for (final view in libraries)
          MediaRow(
            title: l10n.latestIn(view.name),
            items: ref.watch(_latestProvider(view.id)).value ?? const [],
            pager: true,
            onSeeAll: () => context.pushMedia(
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
class _HomeSurface extends StatefulWidget {
  const _HomeSurface({super.key, required this.hero, required this.shelves});
  final List<BaseItem> hero;
  final List<Widget> shelves;
  @override
  State<_HomeSurface> createState() => _HomeSurfaceState();
}

class _HomeSurfaceState extends State<_HomeSurface> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final items = widget.hero;
    final index = items.isEmpty ? 0 : _index % items.length;
    final item = items.isEmpty ? null : items[index];
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (item != null)
          ExcludeSemantics(
            child: RepaintBoundary(
              child: ClipRect(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: 34,
                    sigmaY: 34,
                    tileMode: ui.TileMode.clamp,
                  ),
                  child: AnimatedSwitcher(
                    duration: duration,
                    child: SizedBox.expand(
                      key: ValueKey(item.id),
                      child: _backdrop(item),
                    ),
                  ),
                ),
              ),
            ),
          ),
        const ColoredBox(color: Color(0xB4101318)),
        ListView(
          padding: EdgeInsets.only(
            top: item == null ? insets.top : 0,
            bottom: insets.bottom + 12,
          ),
          children: [
            if (item != null)
              _Hero(
                items: items,
                index: index,
                onShow: (value) => setState(() => _index = value),
              ),
            ...widget.shelves,
          ],
        ),
      ],
    );
  }
}

Widget _backdrop(BaseItem item) => EmbyImage(
  itemId: item.id,
  tag: item.backdropImageTag,
  type: 'Backdrop',
  width: 1920,
  alignment: Alignment.topCenter,
  fallback: const ColoredBox(color: SealColors.backgroundDeep),
);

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
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      // Not while the pointer is over it: the user may be about to click.
      if (!MediaQuery.disableAnimationsOf(context) &&
          TickerMode.valuesOf(context).enabled &&
          !_hovered &&
          !_focused &&
          widget.items.length > 1) {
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
      if (item.communityRating != null)
        '★ ${item.communityRating!.toStringAsFixed(1)}',
      if (item.productionYear != null) '${item.productionYear}',
      if (item.officialRating?.isNotEmpty ?? false) item.officialRating!,
      ...item.genres.take(3),
    ];
    final top = MediaQuery.paddingOf(context).top;
    final height = math.max(
      top + 274,
      (MediaQuery.sizeOf(context).height * .54).clamp(320.0, 570.0),
    );
    final multiple = widget.items.length > 1;
    final arrowsShown = multiple && (_hovered || _focused);
    return SizedBox(
      key: const Key('homeHero'),
      height: height,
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
              fit: StackFit.expand,
              children: [
                ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFFFFFFF),
                      Color(0xFFFFFFFF),
                      Color(0x00FFFFFF),
                    ],
                    stops: [0, .6, 1],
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
                FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      pageInset + 48,
                      top,
                      pageInset + 48,
                      35,
                    ),
                    child: Align(
                      alignment: Alignment.bottomLeft,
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
                              ),
                              height: 66,
                              maxWidth: 420,
                            ),
                            if (item.overview?.isNotEmpty ?? false) ...[
                              const SizedBox(height: SealSpace.md),
                              Text(
                                item.overview!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: SealColors.textSecondary,
                                  height: 1.55,
                                ),
                              ),
                            ],
                            const SizedBox(height: SealSpace.xl),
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
                if (multiple) ...[
                  Positioned(
                    left: SealSpace.xl,
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(0),
                      child: IgnorePointer(
                        ignoring: !arrowsShown,
                        child: AnimatedOpacity(
                          opacity: arrowsShown ? 1 : 0,
                          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 150),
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
                    right: SealSpace.xl,
                    child: FocusTraversalOrder(
                      order: const NumericFocusOrder(2),
                      child: IgnorePointer(
                        ignoring: !arrowsShown,
                        child: AnimatedOpacity(
                          opacity: arrowsShown ? 1 : 0,
                          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 150),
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
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _show(i),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 9,
                                  ),
                                  child: AnimatedContainer(
                                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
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
