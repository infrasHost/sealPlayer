import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/detail/detail_page.dart';
import '../../features/home/home_page.dart';
import '../../features/library/library_page.dart';
import '../../features/live/live_page.dart';
import '../../features/search/search_page.dart';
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
import 'app_shell.dart';

/// Pages shown inside the navigation shell, in pane order.
enum AppDestination {
  home('/home', FluentIcons.home),
  library('/library', FluentIcons.library),
  favorites('/favorites', FluentIcons.favorite_star),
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
    search => l10n.navSearch,
    settings => l10n.navSettings,
  };

  Widget get _page => switch (this) {
    home => const HomePage(),
    library => const LibraryPage(),
    favorites => const FavoritesPage(),
    search => const SearchPage(),
    settings => const SettingsPage(),
  };
}

const debugPlayerPath = '/debug/player';
const loginPath = '/login';

const licensesPath = '/licenses';

String itemPath(String id) => '/item/$id';

String playPath(
  String id, {
  int startTicks = 0,
  PlaybackSelection selection = PlaybackSelection.none,
}) => Uri(
  path: '/play/$id',
  queryParameters: {'start': '$startTicks', ...selection.toQuery()},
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
        : _debugStart ?? AppDestination.home.path,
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
              pageBuilder: (context, state) =>
                  NoTransitionPage(child: destination._page),
            ),
          GoRoute(
            path: licensesPath,
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const LicensesPage(),
            ),
          ),
          GoRoute(
            path: '/item/:id',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: _sourcePage(
                state,
                DetailPage(
                  itemId: state.pathParameters['id']!,
                  seed: state.extra is BaseItem
                      ? state.extra as BaseItem
                      : null,
                  returnToSeriesId: state.uri.queryParameters['returnToSeries'],
                  routeAccountId: state.uri.queryParameters['account'],
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/live',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: _sourcePage(
                state,
                LivePage(title: state.uri.queryParameters['title'] ?? ''),
              ),
            ),
          ),
          GoRoute(
            path: '/list',
            pageBuilder: (context, state) {
              final query = state.uri.queryParameters;
              return NoTransitionPage(
                key: state.pageKey,
                child: _sourcePage(
                  state,
                  ItemListPage(
                    title: query['title'] ?? '',
                    parentId: query['parentId'],
                    personId: query['personId'],
                    collectionType: query['collectionType'],
                    genre: query['genre'],
                    tag: query['tag'],
                    library: query['library'] == '1',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      GoRoute(
        path: loginPath,
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: LoginPage()),
      ),
      // Player pages are transparent where the video shows. They sit outside the shell on an
      // opaque route, so the pages beneath them are not painted while they are up.
      GoRoute(
        path: '/play/:id',
        pageBuilder: (context, state) => NoTransitionPage(
          key: state.pageKey,
          child: _sourcePage(
            state,
            PlayerPage(
              itemId: state.pathParameters['id']!,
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
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: DebugPlayerPage()),
        ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
