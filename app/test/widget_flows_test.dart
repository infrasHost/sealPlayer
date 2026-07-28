import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/l10n/app_localizations.dart';
import 'package:sealplayer/player/playback_service.dart';
import 'package:sealplayer/player/player_launcher.dart';
import 'package:sealplayer/ui/aggregate_screen.dart';
import 'package:sealplayer/ui/detail_screen.dart';
import 'package:sealplayer/ui/favorites_screen.dart';
import 'package:sealplayer/ui/home_screen.dart';
import 'package:sealplayer/ui/home_shell.dart';
import 'package:sealplayer/ui/library_screen.dart';
import 'package:sealplayer/ui/search_screen.dart';
import 'package:sealplayer/ui/series_screen.dart';
import 'package:sealplayer/ui/settings_screen.dart';
import 'package:sealplayer/ui/theme.dart';
import 'package:sealplayer/ui/widgets/adaptive_horizontal_scroller.dart';
import 'package:sealplayer/ui/widgets/scoped_media_grid.dart';

import 'support/fake_emby.dart';

Widget _app({
  required AppState state,
  required Widget home,
  Locale locale = const Locale('zh'),
}) =>
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildSealTheme(),
        home: Material(
          color: SealColors.background,
          child: home,
        ),
      ),
    );

ServerSession _session(
  String id,
  String name,
  StubHttpAdapter adapter, {
  ServerSessionStatus status = ServerSessionStatus.online,
  bool playback = false,
}) {
  final client = stubClient(
    adapter,
    server: 'http://$id.test',
    userId: 'user',
    token: 'token-$id',
  );
  return ServerSession(
    profile: ServerProfile(
      id: id,
      displayName: name,
      serverUrl: 'http://$id.test',
      username: 'tester',
      userId: 'user',
    ),
    status: status,
    client: client,
    playback: playback
        ? PlaybackService(
            client: client,
            launcher: PlayerLauncher(executablePath: 'not-used-in-widget-test'),
          )
        : null,
  );
}

void _useDesktopView(WidgetTester tester,
    {Size size = const Size(1280, 1000)}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('server switching and responsive sidebar state', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 900);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final empty = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return <Object?>[];
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', empty),
        _session('b', 'Server B', empty),
      ],
      activeServerId: 'a',
    );

    await tester.pumpWidget(_app(state: state, home: const HomeShell()));
    await tester.pumpAndSettle();
    final sidebar = find.byType(ServerSidebar);
    expect(
      find.descendant(of: sidebar, matching: find.text('Server A')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('Server B')),
      findsOneWidget,
    );
    expect(
      tester
          .getTopLeft(
            find.descendant(of: sidebar, matching: find.text('首页')),
          )
          .dy,
      lessThan(
        tester
            .getTopLeft(
              find.descendant(of: sidebar, matching: find.text('Server A')),
            )
            .dy,
      ),
    );

    await tester.tap(
      find.descendant(of: sidebar, matching: find.text('Server B')),
    );
    await tester.pumpAndSettle();
    expect(state.activeServerId, 'b');

    tester.view.physicalSize = const Size(900, 700);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sidebar, matching: find.text('Server A')),
      findsNothing,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('Server B')),
      findsNothing,
    );
  });

  testWidgets('global search waits 350ms and keeps cross-server duplicates',
      (tester) async {
    StubHttpAdapter adapterFor(String id) => StubHttpAdapter((request) {
          if (request.queryParameters['SearchTerm'] != null) {
            return {
              'Items': [
                {
                  'Id': '$id-item',
                  'Name': 'Same title',
                  'Type': 'Movie',
                },
              ],
              'TotalRecordCount': 1,
            };
          }
          return emptyItems();
        });
    final a = adapterFor('a');
    final b = adapterFor('b');
    final state = AppState.test(sessions: [
      _session('a', 'Server A', a),
      _session('b', 'Server B', b),
    ]);

    await tester.pumpWidget(_app(state: state, home: const SearchScreen()));
    await tester.enterText(find.byType(TextField).first, 'same');
    await tester.pump(const Duration(milliseconds: 349));
    expect(a.requests, isEmpty);
    expect(b.requests, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(a.requests, hasLength(1));
    expect(b.requests, hasLength(1));
    expect(find.text('Same title'), findsNWidgets(2));
    expect(find.text('Server A'), findsOneWidget);
    expect(find.text('Server B'), findsOneWidget);
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
  });

  testWidgets('home content rows use adaptive horizontal scrolling',
      (tester) async {
    _useDesktopView(tester, size: const Size(960, 900));
    final library = BaseItem(
      id: 'movies',
      name: 'Movies',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Items/Resume')) {
        return {
          'Items': [
            for (var i = 0; i < 12; i++)
              {
                'Id': 'resume-$i',
                'Name': 'Resume $i',
                'Type': 'Movie',
              },
          ],
          'TotalRecordCount': 12,
        };
      }
      if (request.path.endsWith('/Items/Latest')) {
        return [
          for (var i = 0; i < 12; i++)
            {
              'Id': 'latest-$i',
              'Name': 'Latest $i',
              'Type': 'Movie',
            },
        ];
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const HomeScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveHorizontalScroller), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey('horizontal-scroll-forward')),
      findsNWidgets(2),
    );
  });

  testWidgets('aggregate groups media libraries by server instead of items',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    StubHttpAdapter adapterFor(String serverId) => StubHttpAdapter((request) {
          if (request.path.endsWith('/Views')) {
            return {
              'Items': [
                {
                  'Id': '$serverId-movies',
                  'Name': '$serverId Movies',
                  'Type': 'CollectionFolder',
                  'CollectionType': 'movies',
                  'IsFolder': true,
                },
                {
                  'Id': '$serverId-tv',
                  'Name': '$serverId TV',
                  'Type': 'CollectionFolder',
                  'CollectionType': 'tvshows',
                  'IsFolder': true,
                },
              ],
              'TotalRecordCount': 2,
            };
          }
          if (request.queryParameters['ParentId'] == 'b-tv') {
            return {
              'Items': [
                {'Id': 'b-show', 'Name': 'Only on Server B', 'Type': 'Series'},
              ],
              'TotalRecordCount': 1,
            };
          }
          return emptyItems();
        });
    final a = adapterFor('a');
    final b = adapterFor('b');
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', a),
        _session('b', 'Server B', b),
      ],
    );

    await tester.pumpWidget(
      _app(state: state, home: const AggregateScreen()),
    );
    await tester.pumpAndSettle();

    final serverA = find.byKey(const ValueKey('aggregate-server:a'));
    final serverB = find.byKey(const ValueKey('aggregate-server:b'));
    expect(
      find.byKey(const ValueKey('aggregate-library-row:a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('aggregate-library-row:b')),
      findsOneWidget,
    );
    expect(find.byType(AdaptiveHorizontalScroller), findsNWidgets(2));
    expect(find.descendant(of: serverA, matching: find.text('a Movies')),
        findsOneWidget);
    expect(find.descendant(of: serverA, matching: find.text('a TV')),
        findsOneWidget);
    expect(find.descendant(of: serverB, matching: find.text('b Movies')),
        findsOneWidget);
    expect(find.descendant(of: serverB, matching: find.text('b TV')),
        findsOneWidget);
    expect(find.byType(ScopedMediaGrid), findsNothing);
    expect(
      a.requests.where((request) => request.path.endsWith('/Views')),
      hasLength(1),
    );
    expect(
      b.requests.where((request) => request.path.endsWith('/Views')),
      hasLength(1),
    );

    await tester.tap(
      find.byKey(const ValueKey('aggregate-library:b:b-tv')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Only on Server B'), findsOneWidget);
    expect(
      b.requests.any(
        (request) => request.queryParameters['ParentId'] == 'b-tv',
      ),
      isTrue,
    );
  });

  testWidgets('library sorting and filters apply immediately to scoped queries',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    final library = BaseItem(
      id: 'movies',
      name: 'Movie Library',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Years')) {
        return {
          'Items': [
            {'Id': '2026', 'Name': '2026'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Studios')) {
        return {
          'Items': [
            {'Id': 'studio-1', 'Name': 'Studio One'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/OfficialRatings')) {
        return {
          'Items': [
            {'Name': 'PG-13'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Users/user/Items')) {
        return {
          'Items': [
            {'Id': 'movie-1', 'Name': 'Movie One', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 26,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: LibraryScreen(serverId: 'a', initialLibrary: library),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Movie Library'), findsWidgets);
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
    for (final tab in [
      'all',
      'resume',
      'favorites',
      'genres',
      'tags',
      'collections',
      'folders',
    ]) {
      expect(find.byKey(ValueKey('library-tab-$tab')), findsOneWidget);
    }
    expect(find.text('26 项'), findsOneWidget);
    var query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['ParentId'], 'movies');
    expect(query['SortBy'], 'DateCreated');
    expect(query['SortOrder'], 'Descending');

    await tester.tap(find.byKey(const ValueKey('library-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题').last);
    await tester.pumpAndSettle();
    query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['SortBy'], 'SortName');
    expect(query['SortOrder'], 'Ascending');

    await tester.tap(find.byKey(const ValueKey('library-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标题').last);
    await tester.pumpAndSettle();
    query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['SortOrder'], 'Descending');

    await tester.tap(find.byKey(const ValueKey('library-filter')));
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-filter-playback')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续观看').last);
    await tester.pumpAndSettle();
    expect(find.text('筛选'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-filter-favorite')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter-year')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter-studio')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Studio One').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter-rating')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PG-13').last);
    await tester.pumpAndSettle();

    query = adapter.requests
        .where((request) => request.path.endsWith('/Users/user/Items'))
        .last
        .queryParameters;
    expect(query['Filters'], 'IsResumable');
    expect(query['IsFavorite'], 'true');
    expect(query['Years'], '2026');
    expect(query['StudioIds'], 'studio-1');
    expect(query['OfficialRatings'], 'PG-13');
    expect(find.text('筛选'), findsOneWidget);
  });

  testWidgets('genre tab renders mosaic categories and opens filtered items',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    final library = BaseItem(
      id: 'movies',
      name: 'Movie Library',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Genres')) {
        return {
          'Items': [
            {'Id': 'genre-drama', 'Name': '剧情'},
            {'Id': 'genre-action', 'Name': '动作'},
          ],
          'TotalRecordCount': 2,
        };
      }
      if (request.path.endsWith('/Users/user/Items')) {
        final genre = request.queryParameters['Genres'];
        final preview = request.queryParameters['Limit'] == 4;
        if (genre == '剧情') {
          return {
            'Items': [
              {
                'Id': preview ? 'preview-drama' : 'drama-movie',
                'Name': preview ? 'Preview Drama' : 'Drama Movie',
                'Type': 'Movie',
              },
            ],
            'TotalRecordCount': 1,
          };
        }
        if (genre == '动作') {
          return {
            'Items': [
              {
                'Id': 'preview-action',
                'Name': 'Preview Action',
                'Type': 'Movie'
              },
            ],
            'TotalRecordCount': 1,
          };
        }
        return {
          'Items': [
            {'Id': 'movie-1', 'Name': 'Movie One', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: LibraryScreen(serverId: 'a', initialLibrary: library),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-tab-genres')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('library-facet-genres:genre-drama')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('library-facet-genres:genre-action')),
      findsOneWidget,
    );
    expect(find.text('2 项'), findsOneWidget);
    expect(
      adapter.requests.any(
        (request) =>
            request.queryParameters['Genres'] == '剧情' &&
            request.queryParameters['Limit'] == 4,
      ),
      isTrue,
    );

    await tester.tap(
      find.byKey(const ValueKey('library-facet-genres:genre-drama')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Drama Movie'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('library-back-to-categories')),
      findsOneWidget,
    );
    expect(
      adapter.requests.any(
        (request) =>
            request.queryParameters['Genres'] == '剧情' &&
            request.queryParameters['Limit'] == 60,
      ),
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('library-back-to-categories')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-facet-genres:genre-drama')),
      findsOneWidget,
    );
  });

  testWidgets('newer filter query wins when an older response completes later',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1000));
    final library = BaseItem(
      id: 'movies',
      name: 'Movie Library',
      type: 'CollectionFolder',
      collectionType: 'movies',
      isFolder: true,
    );
    final delayedUnplayed = Completer<Object?>();
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [library.toJson()],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Years') ||
          request.path.endsWith('/Studios') ||
          request.path.endsWith('/OfficialRatings')) {
        return emptyItems();
      }
      if (request.path.endsWith('/Users/user/Items')) {
        if (request.queryParameters['Filters'] == 'IsUnplayed') {
          return delayedUnplayed.future;
        }
        if (request.queryParameters['Filters'] == 'IsPlayed') {
          return {
            'Items': [
              {'Id': 'played', 'Name': 'Played Result', 'Type': 'Movie'},
            ],
            'TotalRecordCount': 1,
          };
        }
        return {
          'Items': [
            {'Id': 'initial', 'Name': 'Initial Result', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: LibraryScreen(serverId: 'a', initialLibrary: library),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('library-filter')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('library-filter-playback')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未播放').last);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('library-filter-playback')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('已观看').last);
    await tester.pumpAndSettle();
    expect(find.text('Played Result'), findsOneWidget);

    delayedUnplayed.complete({
      'Items': [
        {'Id': 'old', 'Name': 'Old Unplayed Result', 'Type': 'Movie'},
      ],
      'TotalRecordCount': 1,
    });
    await tester.pumpAndSettle();
    expect(find.text('Played Result'), findsOneWidget);
    expect(find.text('Old Unplayed Result'), findsNothing);
  });

  testWidgets('media version selection changes in place', (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'MediaSources': [
            {
              'Id': 'source-a',
              'Name': 'Version A',
              'MediaStreams': <Object?>[]
            },
            {
              'Id': 'source-b',
              'Name': 'Version B',
              'MediaStreams': <Object?>[]
            },
          ],
        };
      }
      return emptyItems();
    });
    final session = _session('a', 'Server A', adapter, playback: true);
    final state = AppState.test(sessions: [session]);
    final item = BaseItem(
      id: 'item',
      name: 'Movie',
      type: 'Movie',
      mediaSources: [
        MediaSourceInfo(id: 'source-a', name: 'Version A'),
        MediaSourceInfo(id: 'source-b', name: 'Version B'),
      ],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(item: item, serverId: 'a'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('媒体版本 · Version A'), findsOneWidget);
    await tester.tap(find.text('媒体版本 · Version A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Version B').last);
    await tester.pumpAndSettle();
    expect(find.text('媒体版本 · Version B'), findsOneWidget);
  });

  testWidgets('detail chapters cast and similar content use adaptive rails',
      (tester) async {
    _useDesktopView(tester, size: const Size(1400, 1200));
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/item')) {
        return {
          'Id': 'item',
          'Name': 'Movie',
          'Type': 'Movie',
          'Chapters': [
            for (var i = 0; i < 8; i++)
              {
                'Name': 'Chapter ${i + 1}',
                'ChapterIndex': i,
                'StartPositionTicks': i * 600000000,
              },
          ],
          'People': [
            for (var i = 0; i < 20; i++)
              {
                'Id': 'person-$i',
                'Name': 'Person $i',
                'Role': 'Role $i',
                'Type': 'Actor',
              },
          ],
        };
      }
      if (request.path.endsWith('/Items/item/Similar')) {
        return {
          'Items': [
            for (var i = 0; i < 12; i++)
              {
                'Id': 'similar-$i',
                'Name': 'Similar $i',
                'Type': 'Movie',
              },
          ],
          'TotalRecordCount': 12,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveHorizontalScroller), findsNWidgets(3));
    expect(
      find.byKey(const ValueKey('horizontal-scroll-forward')),
      findsNWidgets(3),
    );
  });

  testWidgets('series season opens episode list and Back restores overview',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/series')) {
        return {
          'Id': 'series',
          'Name': 'Test Series',
          'Type': 'Series',
          'Overview': 'Overview text',
          'People': [
            for (var i = 0; i < 20; i++)
              {
                'Id': 'person-$i',
                'Name': 'Person $i',
                'Role': 'Role $i',
                'Type': 'Actor',
              },
          ],
        };
      }
      if (request.path.endsWith('/Shows/series/Seasons')) {
        return {
          'Items': [
            {'Id': 'season-1', 'Name': 'Season 1', 'Type': 'Season'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (request.path.endsWith('/Shows/series/Episodes')) {
        return {
          'Items': [
            {
              'Id': 'episode-1',
              'Name': 'Episode One',
              'Type': 'Episode',
              'IndexNumber': 1,
            },
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: SeriesScreen(
          series: BaseItem(id: 'series', name: 'Test Series', type: 'Series'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
    expect(
      find.byKey(const ValueKey('horizontal-scroll-forward')),
      findsOneWidget,
    );
    await tester.tap(find.text('Season 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Episode One'), findsOneWidget);
    expect(find.text('返回剧集概览'), findsOneWidget);

    await tester.tap(find.text('返回剧集概览'));
    await tester.pumpAndSettle();
    expect(find.text('季'), findsOneWidget);
    expect(find.text('Season 1'), findsOneWidget);
  });

  testWidgets('settings render in Chinese and English', (tester) async {
    final state = AppState.test();
    await tester.pumpWidget(
      _app(state: state, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('通用'), findsOneWidget);
    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);

    await tester.pumpWidget(
      _app(
        state: state,
        home: const SettingsScreen(),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('General'), findsOneWidget);
  });

  testWidgets('settings use horizontal categories at minimum-window width',
      (tester) async {
    _useDesktopView(tester, size: const Size(880, 700));
    final state = AppState.test();

    await tester.pumpWidget(
      _app(state: state, home: const SettingsScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AdaptiveHorizontalScroller), findsOneWidget);
  });

  testWidgets('about shows package version and Git build identity',
      (tester) async {
    _useDesktopView(tester);
    PackageInfo.setMockInitialValues(
      appName: 'SealPlayer',
      packageName: 'sealplayer',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
    final state = AppState.test();

    await tester.pumpWidget(
      _app(
        state: state,
        home: const SettingsScreen(),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('about-build-info')),
      findsOneWidget,
    );
    expect(find.text('v1.2.3+45 · dev'), findsOneWidget);
  });

  testWidgets('long detail titles use compact two-line typography',
      (tester) async {
    _useDesktopView(tester);
    const title = '倒练三年，我乱改功法修成仙 S02 · S02E01 倒练三年，我乱改功法修成仙 S02 - S02E01';
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/episode')) {
        return {
          'Id': 'episode',
          'Name': title,
          'Type': 'Episode',
          'RunTimeTicks': 600000000,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'episode', name: title, type: 'Episode'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleWidget = tester.widget<Text>(
      find.byKey(const ValueKey('detail-title')),
    );
    expect(titleWidget.maxLines, 2);
    expect(titleWidget.overflow, TextOverflow.ellipsis);
    expect(titleWidget.style?.fontSize, 24);
    expect(find.text('1 分钟'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'detail and series posters can overlap their hero without clipping',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/item')) {
        return {'Id': 'item', 'Name': 'Movie', 'Type': 'Movie'};
      }
      if (request.path.endsWith('/Items/series')) {
        return {'Id': 'series', 'Name': 'Series', 'Type': 'Series'};
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final detailSliver = find.byKey(const ValueKey('detail-overlap-sliver'));
    final detailHero = find.byKey(const ValueKey('detail-hero'));
    final detailPoster = find.byKey(const ValueKey('detail-poster'));
    expect(find.byType(SliverAppBar), findsNothing);
    expect(find.descendant(of: detailSliver, matching: detailHero), findsOne);
    expect(find.descendant(of: detailSliver, matching: detailPoster), findsOne);
    expect(tester.getTopLeft(detailPoster).dy,
        closeTo(tester.getBottomLeft(detailHero).dy - 72, .01));
    expect(tester.getSize(detailPoster), const Size(190, 285));

    await tester.pumpWidget(
      _app(
        state: state,
        home: SeriesScreen(
          series: BaseItem(id: 'series', name: 'Series', type: 'Series'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final seriesSliver = find.byKey(const ValueKey('series-overlap-sliver'));
    final seriesHero = find.byKey(const ValueKey('series-hero'));
    final seriesPoster = find.byKey(const ValueKey('series-poster'));
    expect(find.byType(SliverAppBar), findsNothing);
    expect(find.descendant(of: seriesSliver, matching: seriesHero), findsOne);
    expect(find.descendant(of: seriesSliver, matching: seriesPoster), findsOne);
    expect(tester.getTopLeft(seriesPoster).dy,
        closeTo(tester.getBottomLeft(seriesHero).dy - 64, .01));
    expect(tester.getSize(seriesPoster), const Size(176, 264));
  });

  testWidgets('media settings persist enabled libraries per server',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Views')) {
        return {
          'Items': [
            {
              'Id': 'movies',
              'Name': 'Movies Library',
              'Type': 'CollectionFolder',
              'CollectionType': 'movies',
              'IsFolder': true,
            },
            {
              'Id': 'tv',
              'Name': 'TV Library',
              'Type': 'CollectionFolder',
              'CollectionType': 'tvshows',
              'IsFolder': true,
            },
          ],
          'TotalRecordCount': 2,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('媒体库').first);
    await tester.pumpAndSettle();
    expect(find.text('全部媒体库已启用'), findsOneWidget);

    await tester.tap(find.text('Server A'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(CheckboxListTile, 'Movies Library'),
    );
    await tester.pumpAndSettle();

    expect(state.activeSession!.profile.enabledLibraryIds, ['tv']);
    expect(find.text('已启用 1 个媒体库'), findsOneWidget);
  });

  testWidgets('person results browse the scoped server instead of active one',
      (tester) async {
    _useDesktopView(tester);
    final activeAdapter = StubHttpAdapter((_) => emptyItems());
    final scopedAdapter = StubHttpAdapter((request) {
      if (request.queryParameters['PersonIds'] == 'person-1') {
        return {
          'Items': [
            {'Id': 'credit-1', 'Name': 'Credit Movie', 'Type': 'Movie'},
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [
        _session('a', 'Server A', activeAdapter),
        _session('b', 'Server B', scopedAdapter),
      ],
      activeServerId: 'a',
    );
    final person = ScopedMediaItem(
      serverId: 'b',
      item: BaseItem(id: 'person-1', name: 'Actor One', type: 'Person'),
    );

    await tester.pumpWidget(
      _app(
        state: state,
        home: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => openScopedMedia(context, person),
              child: const Text('Open person'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open person'));
    await tester.pumpAndSettle();

    expect(find.text('Actor One'), findsOneWidget);
    expect(find.text('Credit Movie'), findsOneWidget);
    expect(activeAdapter.requests, isEmpty);
    expect(
        scopedAdapter.requests.single.queryParameters['PersonIds'], 'person-1');
  });

  testWidgets('favorites refresh after returning from a detail mutation',
      (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Users/user/Items/favorite')) {
        return {
          'Id': 'favorite',
          'Name': 'Favorite Movie',
          'Type': 'Movie',
          'UserData': {'IsFavorite': true},
        };
      }
      if (request.path.endsWith('/Items/favorite/Similar')) {
        return emptyItems();
      }
      if (request.path.endsWith('/FavoriteItems/favorite')) {
        return <String, Object?>{};
      }
      if (request.queryParameters['IsFavorite'] == 'true') {
        return {
          'Items': [
            {
              'Id': 'favorite',
              'Name': 'Favorite Movie',
              'Type': 'Movie',
              'UserData': {'IsFavorite': true},
            },
          ],
          'TotalRecordCount': 1,
        };
      }
      return emptyItems();
    });
    final state = AppState.test(
      sessions: [_session('a', 'Server A', adapter)],
    );

    await tester.pumpWidget(_app(state: state, home: const FavoritesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorite Movie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消收藏'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    final favoriteLoads = adapter.requests
        .where((request) => request.queryParameters['IsFavorite'] == 'true');
    expect(favoriteLoads, hasLength(2));
  });

  testWidgets('offline detail blocks writes and explains why', (tester) async {
    _useDesktopView(tester);
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items/item')) {
        return {'Id': 'item', 'Name': 'Offline Movie', 'Type': 'Movie'};
      }
      return emptyItems();
    });
    final session = _session(
      'a',
      'Server A',
      adapter,
      status: ServerSessionStatus.offline,
      playback: true,
    );
    final state = AppState.test(sessions: [session]);
    await tester.pumpWidget(
      _app(
        state: state,
        home: DetailScreen(
          item: BaseItem(id: 'item', name: 'Offline Movie', type: 'Movie'),
          serverId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('收藏'));
    await tester.pump();
    expect(find.text('服务器离线时不能修改收藏或观看状态'), findsOneWidget);
  });
}
