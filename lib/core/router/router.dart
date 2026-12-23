import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/beacon/beacon.dart';
import '../../features/detail/detail_page.dart';
import '../../features/home/home_page.dart';
import '../../features/library/library_page.dart';
import '../../features/live/live_page.dart';
import '../../features/offline/offline_page.dart';
import '../../features/search/search_page.dart';
import '../../features/seerr/seerr_detail_page.dart';
import '../../features/seerr/seerr_models.dart';
import '../../features/seerr/seerr_page.dart';
import '../../features/servers/login_page.dart';
import '../../features/settings/licenses_page.dart';
import '../../features/settings/settings_page.dart';
import '../../player/playback_logic.dart';
import '../../player/ui/debug_player_page.dart';
import '../../player/ui/player_page.dart';
import '../emby/models/base_item.dart';
import '../l10n/app_localizations.dart';
import '../servers/servers.dart';
import '../servers/account_scope.dart';
import '../storage/library_prefs.dart';
import '../theme/tokens.dart';
import '../widgets/smooth_scroll.dart';
import 'app_shell.dart';
import 'window_chrome.dart';

/// Pages shown inside the navigation shell, in pane order.
enum AppDestination {
  home('/home', FluentIcons.home),
  library('/library', FluentIcons.library),
  favorites('/favorites', FluentIcons.favorite_star),
  discover('/discover', FluentIcons.compass_n_w),
  search('/search', FluentIcons.search),
  settings('/settings', FluentIcons.settings, footer: true);

  const AppDestination(this.path, this.icon, {this.footer = false});
  final String path;
  final IconData icon;
  final bool footer;

  String label(AppLocalizations l10n) => switch (this) {
    home => l10n.navHome,
    library => l10n.navLibrary,
    favorites => l10n.navFavorites,
    discover => l10n.navDiscover,
    search => l10n.navSearch,
    settings => l10n.navSettings,
  };

  Widget _page(Uri uri) => switch (this) {
    home => const HomePage(),
    library => const LibraryPage(),
    favorites => const FavoritesPage(),
    discover => const SeerrPage(),
    search => const SearchPage(),
    settings => SettingsPage(
      key: ValueKey(uri),
      initialCategory: uri.queryParameters['tab'],
      initialNetworkTab:
          int.tryParse(uri.queryParameters['section'] ?? '') ?? 0,
    ),
  };
}

const debugPlayerPath = '/debug/player';
const loginPath = '/login';

const licensesPath = '/licenses';
const offlinePath = '/offline';

String itemPath(String id) => '/item/$id';
String offlinePlayPath(String id) => '/play/offline/$id';

String playPath(
  String id, {
  int startTicks = 0,
  String? accountId,
  PlaybackSelection selection = PlaybackSelection.none,
}) => Uri(
  path: '/play/$id',
  queryParameters: {
    'start': '$startTicks',
    'account': ?accountId,
    ...selection.toQuery(),
  },
).toString();

/// The live TV channels; [title] is the name the server gives its live TV library.
String livePath(String title) =>
    Uri(path: '/live', queryParameters: {'title': title}).toString();

/// A poster wall: a library ([library] true), a person's work, or a collection's children.
String listPath({
  required String title,
  String? parentId,
  String? personId,
  String? collectionType,
  String? genre,
  String? tag,
  bool library = false,
}) => Uri(
  path: '/list',
  queryParameters: {
    'title': title,
    'parentId': ?parentId,
    'personId': ?personId,
    'collectionType': ?collectionType,
    'genre': ?genre,
    'tag': ?tag,
    if (library) 'library': '1',
  },
).toString();

Widget _sourcePage(GoRouterState state, Widget page) {
  final id = state.uri.queryParameters['account'];
  return id == null ? page : AccountScope(accountId: id, child: page);
}

enum _Motion { browse, search, detail, settings, drilldown }

class _MotionPage extends Page<void> {
  _MotionPage(
    BuildContext context,
    GoRouterState state,
    this.child, {
    required this.motion,
  }) : reduced = MediaQuery.disableAnimationsOf(context),
       super(key: state.pageKey);

  final Widget child;
  final _Motion motion;
  final bool reduced;

  @override
  Route<void> createRoute(BuildContext context) => _MotionRoute(this);
}

class _MotionRoute extends PageRoute<void> {
  _MotionRoute(_MotionPage page)
    : super(settings: page, requestFocus: page.motion != _Motion.search);

  _MotionPage get _page => settings as _MotionPage;
  _Motion? _next;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      nextRoute is _MotionRoute;

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    _next = nextRoute is _MotionRoute ? nextRoute._page.motion : null;
    super.didChangeNext(nextRoute);
  }

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => _page.reduced
      ? Duration.zero
      : switch (_page.motion) {
          _Motion.browse || _Motion.search => SealMotion.short,
          _Motion.detail => SealMotion.emphasis,
          _ => SealMotion.normal,
        };

  @override
  Duration get reverseTransitionDuration => _page.reduced
      ? Duration.zero
      : switch (_page.motion) {
          _Motion.browse || _Motion.search => SealMotion.short,
          _ => SealMotion.exit,
        };

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: _page.child,
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    Widget child,
  ) {
    final instant = MediaQuery.disableAnimationsOf(context);
    double progress(
      Animation<double> value, [
      Curve curve = Curves.easeOutCubic,
    ]) => instant
        ? (value.status == AnimationStatus.forward || value.isCompleted ? 1 : 0)
        : curve.transform(value.value);
    final incoming = progress(animation);
    final outgoing = progress(
      secondary,
      _next == _Motion.detail
          ? const Interval(0, .5, curve: Curves.easeOutCubic)
          : Curves.easeOutCubic,
    );
    final offset = switch (_page.motion) {
      _Motion.drilldown => Offset(SealMotion.offsetLarge * (1 - incoming), 0),
      _Motion.settings => Offset(0, SealMotion.offsetMedium * (1 - incoming)),
      _ => Offset.zero,
    };
    return IgnorePointer(
      ignoring: !isCurrent || incoming == 0,
      child: Opacity(
        opacity: incoming * (1 - outgoing),
        child: Transform.translate(
          offset: _next == _Motion.drilldown
              ? offset - Offset(SealMotion.offsetSmall * outgoing, 0)
              : offset,
          child: child,
        ),
      ),
    );
  }
}

/// Debug builds only: `SEAL_DEBUG_ROUTE=/play/123` opens that page at launch, for manual checks.
final _debugStart = kDebugMode
    ? Platform.environment['SEAL_DEBUG_ROUTE']
    : null;

final routerProvider = Provider<GoRouter>((ref) {
  // Rebuilt when the first server is added or the last one removed.
  final signedOut = ref.watch(
    serversProvider.select((servers) => servers.isEmpty),
  );
  final router = GoRouter(
    initialLocation: signedOut
        ? loginPath
        : _debugStart ??
              switch (ref.read(prefStartPage.provider)) {
                'library' => AppDestination.library.path,
                'favorites' => AppDestination.favorites.path,
                _ => AppDestination.home.path,
              },
    redirect: (context, state) =>
        signedOut && state.uri.path != loginPath ? loginPath : null,
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          for (final destination in AppDestination.values)
            GoRoute(
              path: destination.path,
              pageBuilder: (context, state) {
                final settings = destination == AppDestination.settings;
                final content = SmoothScroll(
                  child: destination._page(state.uri),
                );
                return _MotionPage(
                  context,
                  state,
                  settings
                      ? content
                      : BrowsePane(
                          home:
                              destination == AppDestination.home ||
                              destination == AppDestination.discover,
                          child: content,
                        ),
                  motion: switch (destination) {
                    AppDestination.search => _Motion.search,
                    AppDestination.settings => _Motion.settings,
                    _ => _Motion.browse,
                  },
                );
              },
            ),
          for (final type in SeerrType.values)
            GoRoute(
              path: '/seerr/${type.name}/:tmdbId',
              redirect: (_, state) =>
                  (int.tryParse(state.pathParameters['tmdbId']!) ?? 0) > 0
                  ? null
                  : AppDestination.discover.path,
              pageBuilder: (context, state) => _MotionPage(
                context,
                state,
                SmoothScroll(
                  child: SeerrPage(
                    detail: SeerrDetailPage(
                      type: type,
                      tmdbId: int.parse(state.pathParameters['tmdbId']!),
                    ),
                  ),
                ),
                motion: _Motion.detail,
              ),
            ),
          GoRoute(
            path: offlinePath,
            pageBuilder: (context, state) => _MotionPage(
              context,
              state,
              SmoothScroll(
                child: OfflinePage(
                  tasks: state.uri.queryParameters['tasks'] == '1',
                ),
              ),
              motion: _Motion.settings,
            ),
          ),
          GoRoute(
            path: licensesPath,
            pageBuilder: (context, state) => _MotionPage(
              context,
              state,
              const SmoothScroll(child: LicensesPage()),
              motion: _Motion.drilldown,
            ),
          ),
          GoRoute(
            path: '/item/:id',
            pageBuilder: (context, state) => _MotionPage(
              context,
              state,
              ColoredBox(
                color: SealColors.backgroundDeep,
                child: _sourcePage(
                  state,
                  DetailPage(
                    itemId: state.pathParameters['id']!,
                    seed: state.extra is BaseItem
                        ? state.extra as BaseItem
                        : null,
                    returnToSeriesId:
                        state.uri.queryParameters['returnToSeries'],
                    routeAccountId: state.uri.queryParameters['account'],
                  ),
                ),
              ),
              motion: _Motion.detail,
            ),
          ),
          GoRoute(
            path: '/live',
            pageBuilder: (context, state) => _MotionPage(
              context,
              state,
              _sourcePage(
                state,
                SmoothScroll(
                  child: LivePage(
                    title: state.uri.queryParameters['title'] ?? '',
                  ),
                ),
              ),
              motion: _Motion.drilldown,
            ),
          ),
          GoRoute(
            path: '/list',
            pageBuilder: (context, state) {
              final query = state.uri.queryParameters;
              return _MotionPage(
                context,
                state,
                _sourcePage(
                  state,
                  SmoothScroll(
                    child: ItemListPage(
                      title: query['title'] ?? '',
                      parentId: query['parentId'],
                      personId: query['personId'],
                      collectionType: query['collectionType'],
                      genre: query['genre'],
                      tag: query['tag'],
                      library: query['library'] == '1',
                    ),
                  ),
                ),
                motion: _Motion.drilldown,
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: loginPath,
        pageBuilder: (context, state) => const NoTransitionPage(
          child: StandaloneWindow(extendBody: true, child: LoginPage()),
        ),
      ),
      // Player pages are transparent where the video shows. They sit outside the shell on an
      // opaque route, so the pages beneath them are not painted while they are up.
      GoRoute(
        path: '/play/offline/:downloadId',
        pageBuilder: (context, state) => NoTransitionPage(
          key: state.pageKey,
          child: PlayerPage(
            itemId: '',
            downloadId: state.pathParameters['downloadId'],
          ),
        ),
      ),
      GoRoute(
        path: '/play/:id',
        pageBuilder: (context, state) => NoTransitionPage(
          key: state.pageKey,
          child: _sourcePage(
            state,
            PlayerPage(
              itemId: state.pathParameters['id']!,
              launch: state.extra is RoomLaunch
                  ? state.extra as RoomLaunch
                  : null,
              startTicks:
                  int.tryParse(state.uri.queryParameters['start'] ?? '') ?? 0,
              selection: PlaybackSelection.fromQuery(state.uri.queryParameters),
            ),
          ),
        ),
      ),
      if (kDebugMode)
        GoRoute(
          path: debugPlayerPath,
          pageBuilder: (context, state) => const NoTransitionPage(
            child: StandaloneWindow(child: DebugPlayerPage()),
          ),
        ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
