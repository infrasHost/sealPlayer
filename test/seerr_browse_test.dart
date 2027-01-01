import 'dart:convert';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/content_motion.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/core/widgets/media.dart' show SectionTitle;
import 'package:sealplayer2/core/widgets/section_rail.dart';
import 'package:sealplayer2/features/detail/detail_page.dart';
import 'package:sealplayer2/features/library/library_menu.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/seerr/seerr_auth.dart';
import 'package:sealplayer2/features/seerr/seerr_client.dart';
import 'package:sealplayer2/features/seerr/seerr_detail_page.dart';
import 'package:sealplayer2/features/seerr/seerr_models.dart';
import 'package:sealplayer2/features/seerr/seerr_page.dart';
import 'package:sealplayer2/features/seerr/seerr_posters.dart';
import 'package:sealplayer2/features/seerr/seerr_providers.dart';
import 'package:sealplayer2/features/seerr/seerr_watch.dart';
import 'package:sealplayer2/features/servers/login_page.dart';

import 'support/fake_emby.dart';
import 'support/fonts.dart';

const _server = Server(
  id: 's1:user-1',
  name: 'Home Emby',
  username: 'Mina',
  userId: 'user-1',
  routes: [ServerRoute(name: '', url: 'https://library.test')],
  seerrUrl: 'https://requests.test/web',
  seerrIgnoreCertificateErrors: true,
  proxyPrivate: true,
  routeOverride: NetworkRoute.direct,
);

typedef _Json = Map<String, dynamic>;

class _Client extends Fake implements SeerrClient {
  final calls = <(String, _Json)>[];
  final responses = <String, _Json>{};
  bool verify = false;
  int count = 1;
  String? poster;
  String? failure;
  int logins = 0;

  @override
  Future<void> login(String password) async {
    logins++;
    if (password == 'tls') throw const SeerrException(badCertificate: true);
    if (password == 'connection') throw const SeerrException();
    if (password != 'valid') throw const SeerrPasswordRequired();
    verify = false;
  }

  @override
  Future<Object?> get(String path, {_Json? query}) async {
    calls.add((path, query ?? {}));
    if (path == failure) throw const SeerrException();
    if (responses[path] case final data?) return data;
    switch (path) {
      case '/settings/public':
        return {'movie4kEnabled': true, 'series4kEnabled': true};
      case '/auth/me':
        if (verify) throw const SeerrPasswordRequired();
        return {'id': 8, 'permissions': 2};
      case '/request/count':
        return {'pending': 16};
      case '/request':
        return {'results': []};
      case '/genres/movie':
      case '/genres/tv':
        return [
          {'id': 9, 'name': 'Drama'},
        ];
      case '/media':
        return {
          'results': [
            {
              'tmdbId': 1,
              'mediaType': 'movie',
              'status': 5,
              'jellyfinMediaId': 'm1',
            },
          ],
        };
      case '/movie/1':
        return {
          'id': 1,
          'title': 'Clayface',
          'runtime': 118,
          'mediaInfo': {'status': 5, 'jellyfinMediaId': 'm1'},
        };
      case '/tv/2':
        return {
          'id': 2,
          'name': 'Severance',
          'seasons': [
            {'seasonNumber': 1, 'episodeCount': 9},
          ],
        };
      case '/search' when query?['query'] == 'none':
        return {'results': []};
      default:
        final tv = path.startsWith('/discover/tv');
        return {
          'page': query?['page'] ?? 1,
          'totalPages': 2,
          'results': [
            for (var i = 0; i < count; i++)
              {
                'id': tv ? 2 + i : 1 + i,
                'mediaType': tv ? 'tv' : 'movie',
                'title': 'Clayface',
                'name': 'Severance',
                'voteAverage': 7.8,
                if (i == 0) 'posterPath': poster,
                'releaseDate': '2026-01-01',
                'mediaInfo': {'status': 4, 'status4k': 5},
              },
          ],
        };
    }
  }
}

Future<AppLocalizations> _open(
  WidgetTester t,
  _Client client, {
  String locale = 'zh',
  double width = 1220,
  Server server = _server,
  Map<Server, _Client> alternates = const {},
  StubHttpAdapter? emby,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 800);
  addTearDown(t.view.reset);
  final state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
  final cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  addTearDown(Hive.close);
  state.putAll({
    'servers': jsonEncode([server, ...alternates.keys]),
    'locale': locale,
    'search.history.${server.id}': ['Emby term'],
  });
  await t.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        deviceIdProvider.overrideWithValue('device'),
        diskProbeProvider.overrideWithValue(
          (_) async => const DiskSpace(8 << 30),
        ),
        accountClientProvider.overrideWith(
          (ref, id) => stubClient(
            emby ??
                StubHttpAdapter(
                  (r) => r.path.endsWith('/Items/Latest') ? [] : emptyItems(),
                ),
          ),
        ),
        seerrClientProvider.overrideWith((ref) {
          final id = ref.watch(currentServerProvider)?.id;
          for (final entry in alternates.entries) {
            if (entry.key.id == id) return entry.value;
          }
          return client;
        }),
        seerrPasswordRequiredProvider.overrideWithValue(false),
      ],
      child: const SealApp(),
    ),
  );
  await t.pumpAndSettle();
  final dock = find.byKey(const ValueKey(AppDestination.discover));
  await t.tap(dock);
  await t.pumpAndSettle();
  expect(t.getRect(find.byKey(const Key('dockIndicator'))), t.getRect(dock));
  if (server.seerrUrl.isNotEmpty) {
    final scope = ProviderScope.containerOf(
      t.element(find.byType(SeerrPage)),
      listen: false,
    );
    final session = scope.read(seerrSessionProvider);
    if (session.hasError && session.error is! SeerrPasswordRequired) {
      Error.throwWithStackTrace(session.error!, session.stackTrace!);
    }
  }
  return AppLocalizations.of(t.element(find.byType(SeerrPage)));
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> _reveal(WidgetTester t, Finder target) async {
  await Scrollable.ensureVisible(t.element(target), alignment: .5);
  await t.pumpAndSettle();
}

ScrollPosition _position(WidgetTester t, Finder view) => t
    .state<ScrollableState>(
      find.descendant(of: view, matching: find.byType(Scrollable)).first,
    )
    .position;

_Client _catalogue() {
  final client = _Client();
  final source = {
    'totalPages': 3,
    'results': [
      for (var i = 0; i < 20; i++)
        {'mediaType': 'tv', 'id': i + 1, 'name': 'Source $i'},
    ],
  };
  client.responses['/discover/tv'] = source;
  client.responses['/search'] = source;
  for (final id in [16, 116, 216]) {
    final path = '/tv/$id';
    client.responses[path] = {
      'id': id,
      'name': 'Show $id',
      'overview': 'Chapter $id. ' * 20,
      'seasons': [
        {'seasonNumber': 2, 'episodeCount': 1},
      ],
      'credits': {
        'cast': [
          for (var i = 0; i < 18; i++) {'name': 'Actor $id-$i'},
        ],
      },
    };
    client.responses['$path/season/2'] = {
      'seasonNumber': 2,
      'episodes': [
        {'episodeNumber': 1, 'name': 'Opening $id'},
      ],
    };
    for (final rail in ['recommendations', 'similar']) {
      client.responses['$path/$rail'] = {
        'results': [
          for (var i = 0; i < 18; i++)
            {'id': id + 94 + i, 'name': '$rail $id-$i'},
        ],
      };
    }
  }
  return client;
}

Finder _rail(String name) => find.byKey(
  PageStorageKey(name == 'recommendations' ? 'recommended' : name),
);

Future<void> _scrollRail(WidgetTester t, String name, double distance) async {
  final row = _rail(name);
  await _reveal(t, row);
  await t.timedDrag(row, Offset(-distance, 0), const Duration(seconds: 1));
  await t.pumpAndSettle();
  expect(_position(t, row).pixels, greaterThan(0));
}

List<double> _detailOffsets(WidgetTester t) => [
  _position(t, find.byType(SeerrDetailPage)).pixels,
  for (final name in ['cast', 'recommendations', 'similar'])
    _position(t, _rail(name)).pixels,
];

void main() {
  for (final search in [false, true]) {
    testWidgets(
      'nested Discover returns preserve ${search ? 'query' : 'filters'} and all four offsets',
      (t) async {
        final client = _catalogue();
        final l = await _open(
          t,
          client,
          locale: search ? 'en' : 'zh',
          width: 1100,
        );
        final tab = find.byKey(const ValueKey('seerrTab:tv'));
        final input = find.byKey(const Key('browseSearch'));
        if (search) {
          await _tap(t, input);
          await t.enterText(input, 'coast');
          await t.testTextInput.receiveAction(TextInputAction.search);
          await t.pumpAndSettle();
        } else {
          await _tap(t, tab);
          await _tap(t, find.byKey(const Key('seerrSort')));
          await _tap(t, find.text(l.seerrSortRating).last);
          await _tap(t, find.byKey(const Key('seerrGenre')));
          await _tap(t, find.text('Drama').last);
        }
        for (var page = 2; page <= 3; page++) {
          await _tap(t, find.byKey(const ValueKey('seerrPage:1')).first);
          expect(find.text('$page / 3'), findsNWidgets(2));
        }
        final source = find.byKey(const Key('seerrScroll'));
        final start = find.text('Source 15');
        await _reveal(t, start);
        final before = _position(t, source).pixels;
        expect(before, greaterThan(0));
        final query = client.calls
            .lastWhere((c) => c.$1 == (search ? '/search' : '/discover/tv'))
            .$2;
        expect(query['page'], 3);
        if (search) {
          expect(query['query'], 'coast');
        } else {
          expect(query['sortBy'], 'vote_average.desc');
          expect(query['genre'], 9);
        }
        client.calls.clear();
        await _tap(t, start);
        final first = search ? 'similar' : 'recommendations';
        final second = search ? 'recommendations' : 'similar';
        final snapshots = <int, List<double>>{};
        for (final (id, opened, other) in [
          (16, first, second),
          (116, second, first),
        ]) {
          expect(find.text('Show $id'), findsOneWidget);
          await _tap(t, find.text(l.overviewExpand));
          final season = find.text(l.seerrDetailSeason(2));
          await _reveal(t, season);
          await _tap(t, season);
          expect(find.textContaining('Opening $id'), findsOneWidget);
          await _scrollRail(t, 'cast', 230 + id.toDouble());
          await _scrollRail(t, other, 350 + id.toDouble());
          await _scrollRail(t, opened, 500 + id.toDouble());
          snapshots[id] = _detailOffsets(t);
          final card = find.text('$opened $id-6').hitTestable();
          expect(card, findsOneWidget);
          await _tap(t, card);
        }
        expect(find.text('Show 216'), findsOneWidget);
        expect(_detailOffsets(t), [0, 0, 0, 0]);
        await _scrollRail(t, 'cast', 400);
        for (final (id, opened) in [(116, second), (16, first)]) {
          await _tap(t, find.byIcon(FluentIcons.back));
          expect(_detailOffsets(t), snapshots[id]);
          expect(find.text('$opened $id-6').hitTestable(), findsOneWidget);
          expect(find.text(('Chapter $id. ' * 20).trim()), findsOneWidget);
          expect(find.textContaining('Opening $id'), findsOneWidget);
        }
        await _tap(t, find.byIcon(FluentIcons.back));
        expect(_position(t, source).pixels, before);
        expect(start.hitTestable(), findsOneWidget);
        expect(find.text('3 / 3'), findsNWidgets(2));
        if (search) {
          expect(find.text(l.seerrSearchTitle('coast')), findsOneWidget);
          expect(
            find.descendant(of: input, matching: find.text('coast')),
            findsOneWidget,
          );
        } else {
          expect(
            t.getCenter(tab).dx,
            closeTo(t.getCenter(find.byKey(const Key('seerrIndicator'))).dx, 1),
          );
          expect(
            t
                .widget<LibraryMenu<String>>(find.byKey(const Key('seerrSort')))
                .value,
            'vote_average.desc',
          );
          expect(
            t
                .widget<LibraryMenu<int?>>(find.byKey(const Key('seerrGenre')))
                .value,
            9,
          );
        }
        expect(
          client.calls.map((c) => c.$1),
          unorderedEquals([
            for (final id in [16, 116, 216]) ...[
              '/tv/$id',
              '/tv/$id/recommendations',
              '/tv/$id/similar',
              if (id != 216) '/tv/$id/season/2',
            ],
          ]),
        );
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'detail refresh, retry, empty rails and account changes keep independent offsets',
    (t) async {
      final client = _catalogue();
      final second = _catalogue();
      final nextUser = _catalogue();
      final other = Server.fromJson({
        ..._server.toJson(),
        'id': 's2:user-1',
        'seerrUrl': 'https://other.test',
      });
      final account = Server.fromJson({
        ...other.toJson(),
        'id': 's2:user-2',
        'userId': 'user-2',
      });
      second.responses['/tv/16']!['name'] = 'Other library';
      nextUser.responses['/tv/16']!['name'] = 'Other account';
      nextUser.responses['/auth/me'] = {'id': 9, 'permissions': 0};
      final l = await _open(
        t,
        client,
        alternates: {other: second, account: nextUser},
      );
      await _tap(t, find.byKey(const ValueKey('seerrTab:tv')));
      final start = find.text('Source 15');
      await _reveal(t, start);
      await _tap(t, start);
      final root = ProviderScope.containerOf(
        t.element(find.byType(SeerrDetailPage)),
        listen: false,
      );
      await _tap(t, find.text(l.overviewExpand));
      await _tap(t, find.text(l.seerrDetailSeason(2)));
      for (final (rail, amount) in [
        ('cast', 220.0),
        ('recommendations', 320.0),
        ('similar', 460.0),
      ]) {
        await _scrollRail(t, rail, amount);
      }
      final offsets = _detailOffsets(t).skip(1).toList();
      Future<void> refresh() async {
        await _tap(t, find.byIcon(FluentIcons.refresh));
        expect(t.takeException(), isNull);
        expect(find.textContaining('Opening 16'), findsOneWidget);
        expect(find.text(l.overviewCollapse), findsOneWidget);
      }

      const path = '/tv/16/recommendations';
      client.failure = path;
      await refresh();
      expect(_detailOffsets(t).skip(1), offsets);
      client.failure = null;
      final retry = find.text(l.retry);
      await _reveal(t, retry);
      await _tap(t, retry);
      expect(find.text(l.seerrLoadFailed), findsNothing);
      expect(_detailOffsets(t).skip(1), offsets);
      final data = client.responses[path]!;
      client.responses[path] = {'results': []};
      final credits = client.responses['/tv/16']!.remove('credits');
      await refresh();
      expect(find.text(l.seerrDetailRecommended), findsNothing);
      expect(find.text(l.seerrDetailCast), findsNothing);
      expect(_position(t, _rail('similar')).pixels, offsets.last);
      client.responses[path] = data;
      client.responses['/tv/16']!['credits'] = credits;
      await refresh();
      expect(_detailOffsets(t).skip(1), offsets);
      for (final (server, name, newClient) in [
        (other, 'Other library', second),
        (account, 'Other account', nextUser),
      ]) {
        root.read(prefCurrentServer.provider.notifier).set(server.id);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.text(name), findsOneWidget);
        expect(_detailOffsets(t), [0, 0, 0, 0]);
        expect(find.textContaining('Opening 16'), findsNothing);
        expect(find.text(l.overviewExpand), findsOneWidget);
        expect(newClient.calls.map((c) => c.$1), [
          '/settings/public',
          '/auth/me',
          '/tv/16',
          '/tv/16/recommendations',
          '/tv/16/similar',
        ]);
        if (server == other) {
          await _tap(t, find.text(l.seerrDetailSeason(2)));
          await _scrollRail(t, 'similar', 425);
        }
      }
      await _tap(t, find.byIcon(FluentIcons.back));
      expect(find.text(l.seerrTrending), findsOneWidget);
      expect(find.byKey(const Key('seerrGenre')), findsNothing);
      expect(_position(t, find.byKey(const Key('seerrScroll'))).pixels, 0);
    },
  );

  testWidgets(
    'poster action opens its request only, watch actions select the matching library edition',
    (t) async {
      final client = _catalogue();
      client.responses['/auth/me'] = {'id': 8, 'permissions': 32};
      client.responses['/tv/16']!['mediaInfo'] = {
        'status': 5,
        'status4k': 5,
        'jellyfinMediaId': 'std',
        'jellyfinMediaId4k': 'ultra',
        'seasons': [
          {'seasonNumber': 2, 'status': 5, 'status4k': 5},
        ],
      };
      client.responses['/tv/110'] = {
        'id': 110,
        'name': 'Requested',
        'seasons': [
          {'seasonNumber': 1, 'episodeCount': 3},
        ],
      };
      final adapter = StubHttpAdapter((request) {
        if (request.path.endsWith('/Items/Latest')) return [];
        if (request.path.endsWith('/Items/std') ||
            request.path.endsWith('/Items/ultra')) {
          return {
            'Id': request.path.split('/').last,
            'Name': 'Library show',
            'Type': 'Series',
            'ProviderIds': {'Tmdb': '16'},
          };
        }
        return emptyItems();
      });
      final l = await _open(t, client, emby: adapter);
      await _tap(t, find.byKey(const ValueKey('seerrTab:tv')));
      final start = find.text('Source 15');
      await _reveal(t, start);
      await _tap(t, start);
      for (final (label, item) in [
        (l.seerrWatch, 'std'),
        (l.seerrDetailWatch4k, 'ultra'),
      ]) {
        await _tap(t, find.text(label).hitTestable());
        final detail = t.widget<DetailPage>(find.byType(DetailPage));
        expect(detail.itemId, item);
        expect(detail.seed?.id, item);
        expect(detail.routeAccountId, _server.id);
        await _tap(t, find.byIcon(FluentIcons.back).first);
        expect(find.text('Show 16'), findsOneWidget);
      }
      final row = _rail('recommendations');
      await _reveal(t, row);
      final cover = find
          .descendant(of: row, matching: find.byType(SeerrImage))
          .first;
      final manager = FocusManager.instance;
      final previous = manager.highlightStrategy;
      addTearDown(() => manager.highlightStrategy = previous);
      manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(t.getCenter(cover));
      await t.pumpAndSettle();
      final action = find
          .descendant(of: row, matching: find.text(l.seerrRequest))
          .first;
      expect(action.hitTestable(), findsOneWidget);
      await mouse.down(t.getCenter(action));
      await mouse.up();
      await t.pumpAndSettle();
      expect(find.text(l.seerrReqCreateTv), findsOneWidget);
      expect(
        client.calls.where((c) => c.$1.startsWith('/tv/110')).map((c) => c.$1),
        ['/tv/110'],
      );
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(
        t.widget<SeerrDetailPage>(find.byType(SeerrDetailPage)).tmdbId,
        16,
      );
      await mouse.removePointer();
      expect(t.takeException(), isNull);
    },
  );

  for (final locale in ['zh', 'en']) {
    testWidgets(
      '$locale • breakpoint and actor images at fractional DPI with reduced motion',
      (t) async {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final client = _catalogue();
        client.responses['/settings/public'] = {
          'cacheImages': true,
          'series4kEnabled': true,
        };
        client.responses['/tv/16']!['credits'] = {
          'cast': [
            {
              'name': 'Actor',
              'profilePath': '/actor.png',
              'character': 'The observer',
            },
            {'name': 'Unknown portrait'},
          ],
        };
        client.responses['/tv/16']!['originalName'] = 'Original';
        final l = await _open(t, client, locale: locale);
        const path = '/actor.png';
        final art = seerrArtwork(_server, path, cacheImages: true)!;
        expect(
          art.url,
          'https://requests.test/web/imageproxy/tmdb/t/p/w500/actor.png',
        );
        final image = (await t.runAsync(
          () => createTestImage(width: 90, height: 110),
        ))!;
        final key = CachedNetworkImageProvider(
          art.url,
          cacheKey: 'seerr/${_server.id}/${art.url}',
        );
        t.binding.imageCache.putIfAbsent(
          key,
          () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: image)),
          ),
        );
        await _tap(t, find.byKey(const ValueKey('seerrTab:tv')));
        final start = find.text('Source 15');
        await _reveal(t, start);
        await _tap(t, start);
        await _tap(t, find.text(l.seerrDetailSeason(2)));
        final season = find.text(l.seerrDetailSeason(2));
        final glass = find
            .ancestor(of: season, matching: find.byType(WindowGlass))
            .first;
        final arrow = find.descendant(
          of: glass,
          matching: find.byType(AnimatedRotation),
        );
        expect(t.widget<AnimatedRotation>(arrow).duration, Duration.zero);
        final actor = find.byWidgetPredicate(
          (w) => w is SeerrImage && w.path == path,
        );
        final pixels = find.descendant(
          of: actor,
          matching: find.byType(RawImage),
        );
        expect(t.widget<RawImage>(pixels).image!.width, 90);
        expect(find.byIcon(FluentIcons.contact), findsOneWidget);
        for (final scale in [1.25, 1.5]) {
          t.view.devicePixelRatio = scale;
          for (final width in [767.0, 768.0, 769.0]) {
            t.view.physicalSize = Size(width * scale, 800 * scale);
            await t.pumpAndSettle();
            final context = t.element(find.byType(SeerrDetailPage));
            expect(MediaQuery.devicePixelRatioOf(context), scale);
            expect(MediaQuery.textScalerOf(context).scale(14), 14);
            expect(
              t.getSize(find.byType(SeerrImage).at(1)).width,
              width < 768 ? 100 : 156,
            );
            final facts = t.getTopLeft(find.text(l.seerrDetailOriginalTitle));
            final overview = t.getTopLeft(find.text(l.seerrDetailOverview));
            expect(
              facts.dx - overview.dx,
              width < 768 ? lessThan(30) : greaterThan(400),
            );
            expect(find.textContaining('Opening 16'), findsOneWidget);
            expect(t.getSize(actor), const Size.square(90));
            expect(t.takeException(), isNull);
          }
        }
        expect(
          client.calls.where((c) => c.$1.contains('/season/')),
          hasLength(1),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  test(
    'only artwork served by Seerr inherits the server route and TLS policy',
    () {
      final cover = seerrArtwork(_server, '/art.jpg', cacheImages: true)!;
      expect(
        cover.url,
        'https://requests.test/web/imageproxy/tmdb/t/p/w500/art.jpg',
      );
      expect(cover.headers, {
        imageServerOrigin: _server.seerrUrl,
        imageRouteOverride: 'direct',
        imageProxyPrivate: '1',
        imageAllowBadCert: '1',
      });
      expect(
        seerrArtwork(
          _server,
          '/back.jpg',
          cacheImages: true,
          backdrop: true,
        )!.url,
        endsWith('w1280/back.jpg'),
      );
      final direct = seerrArtwork(_server, '/art.jpg', cacheImages: false)!;
      expect(direct.url, 'https://image.tmdb.org/t/p/w500/art.jpg');
      expect(direct.headers, isEmpty);
      expect(
        seerrArtwork(
          _server,
          '/avatarproxy/1',
          cacheImages: false,
          avatar: true,
        )!.url,
        'https://requests.test/web/avatarproxy/1',
      );
      expect(
        seerrArtwork(
          _server,
          'https://external.test/p.png',
          cacheImages: true,
          avatar: true,
        )!.headers,
        isEmpty,
      );
      expect(
        seerrArtwork(
          _server,
          'file:///secret',
          cacheImages: true,
          avatar: true,
        ),
        isNull,
      );
    },
  );

  test(
    'watch checks 4K ID then matches the TMDB ID on a single scoped fallback',
    () async {
      const media = SeerrMedia(
        type: SeerrType.movie,
        tmdbId: 91,
        title: 'A film',
        status: SeerrStatus.available,
        status4k: SeerrStatus.available,
        jellyfinMediaId: 'old',
        jellyfinMediaId4k: 'ultra',
      );
      const item = {
        'Name': 'A film',
        'Type': 'Movie',
        'ProviderIds': {'Tmdb': '91'},
      };
      final adapter = StubHttpAdapter((r) {
        if (r.path.endsWith('/ultra')) return {...item, 'Id': 'ultra'};
        if (r.path.endsWith('/old')) return (403, {});
        return {
          'Items': [
            {
              ...item,
              'Id': 'other',
              'ProviderIds': {'Tmdb': '1'},
            },
            {...item, 'Id': 'replacement'},
          ],
          'TotalRecordCount': 2,
        };
      });
      final emby = stubClient(adapter);
      expect(
        (await resolveSeerrItem(emby, media, is4k: true)).item?.id,
        'ultra',
      );
      expect(adapter.requests, hasLength(1));
      final resolved = await resolveSeerrItem(emby, media);
      expect(resolved.item?.id, 'replacement');
      expect(resolved.fallback, isTrue);
      expect(adapter.requests, hasLength(3));
      expect(adapter.requests.last.queryParameters['SearchTerm'], 'A film');
      expect(
        adapter.requests.last.queryParameters['IncludeItemTypes'],
        'Movie',
      );
    },
  );

  testWidgets(
    'unconfigured Discover opens the current server editor and keeps Emby search',
    (t) async {
      final client = _Client();
      final l = await _open(t, client, server: _server.copyWith(seerrUrl: ''));
      expect(client.calls, isEmpty);
      expect(find.text(l.seerrSetup), findsOneWidget);
      expect(find.byKey(const Key('searchScope')), findsOneWidget);
      await _tap(t, find.text(l.seerrEditServer));
      expect(
        t.widget<ServerLoginForm>(find.byType(ServerLoginForm)).editing?.id,
        _server.id,
      );
      await _tap(t, find.textContaining(l.serverDetailsStep));
      expect(find.byKey(const Key('serverSeerrUrl')), findsOneWidget);
    },
  );

  testWidgets(
    'password prompt identifies the destination and retries in English at 360px',
    (t) async {
      final client = _Client()..verify = true;
      final l = await _open(t, client, locale: 'en', width: 360);
      expect(find.text(l.seerrVerify), findsOneWidget);
      expect(find.text(_server.username), findsOneWidget);
      expect(find.text(_server.seerrUrl), findsOneWidget);
      final input = find.byKey(const Key('seerrPassword'));
      expect(t.widget<TextBox>(input).obscureText, isTrue);
      for (final (value, expected) in [
        ('wrong', l.seerrVerifyRejected),
        ('tls', l.seerrConfigCertificate),
        ('connection', l.seerrConfigUnavailable),
        ('valid', null),
      ]) {
        await t.enterText(input, value);
        await _tap(t, find.text(l.seerrVerifyAction));
        if (expected != null) {
          expect(
            find.descendant(
              of: find.byType(InfoBar),
              matching: find.text(expected),
            ),
            findsOneWidget,
          );
        }
      }
      expect(client.logins, 4);
      expect(find.text(l.seerrTrending), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Discover search uses submit, refresh, clear and independent history',
    (t) async {
      final client = _Client();
      final l = await _open(t, client);
      expect(find.text(l.seerrSearchHint), findsOneWidget);
      expect(find.byKey(const Key('searchScope')), findsNothing);
      expect(find.text('16'), findsOneWidget);
      expect(find.text(l.seerrModerator), findsOneWidget);
      expect(find.text(l.discoverSearchScope), findsWidgets);
      final search = find.byKey(const Key('browseSearch'));
      await _tap(t, search);
      expect(find.text('Emby term'), findsNothing);
      await t.enterText(search, 'none');
      await t.pump(const Duration(milliseconds: 600));
      expect(client.calls.where((c) => c.$1 == '/search'), isEmpty);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.text(l.searchEmpty('none')), findsOneWidget);
      expect(find.byKey(const Key('seerrIndicator')), findsNothing);
      await _tap(t, find.byKey(const Key('refreshRotation')));
      expect(client.calls.where((c) => c.$1 == '/search'), hasLength(2));
      expect(Hive.box<Object?>('state').get('search.history.seerr.s1:user-1'), [
        'none',
      ]);
      await _tap(t, find.byKey(const Key('clearSearch')));
      expect(find.text('none'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey(AppDestination.home)));
      expect(find.byKey(const Key('searchScope')), findsOneWidget);
      await _tap(t, search);
      expect(find.text('Emby term'), findsOneWidget);
      expect(find.text('none'), findsNothing);
    },
  );

  testWidgets(
    'Discover uses full viewport, shared titles and a sliding indicator',
    (t) async {
      final l = await _open(t, _Client());
      final scroll = find.byKey(const Key('seerrScroll'));
      expect(t.getRect(scroll), const Rect.fromLTWH(0, 0, 1220, 800));
      expect(
        t.widget<SingleChildScrollView>(scroll).padding,
        const EdgeInsets.fromLTRB(24, 74, 24, 96),
      );
      final title = find.text(l.seerrTrending);
      expect(
        find.ancestor(of: title, matching: find.byType(SectionTitle)),
        findsOneWidget,
      );
      expect(t.getTopLeft(title).dx, 24);
      final rail = t.widget<SectionRail>(find.byType(SectionRail).first);
      expect(rail.itemWidth, 148);
      expect(rail.separator, 16);
      final tab = find.byKey(const ValueKey('seerrTab:movies'));
      final indicator = find.byKey(const Key('seerrIndicator'));
      final motion = find.descendant(
        of: scroll,
        matching: find.byType(ContentMotion),
      );
      final state = t.state(motion);
      final start = t.getRect(indicator);
      await t.tap(tab);
      await t.pump();
      await t.pump(const Duration(milliseconds: 80));
      final end = t.getRect(tab).deflate(4);
      expect(t.getRect(indicator).left, inExclusiveRange(start.left, end.left));
      expect(t.state(motion), same(state));
      await t.pumpAndSettle();
      expect(t.getRect(indicator), end);
      expect(t.getSize(tab).height, 40);
      expect(t.widget<DecoratedBox>(indicator).decoration, navigationIndicator);
      expect(find.byType(LibraryMenu<String>), findsOneWidget);
      expect(t.getSize(find.byKey(const Key('seerrSort'))).height, 40);
      final year = find.text('2026');
      expect(t.widget<Text>(year).style!.color, SealColors.textSecondary);
      expect(
        t.widget<Text>(find.text('7.8')).style!.color,
        SealColors.textPrimary,
      );
      expect(
        t.widget<Icon>(find.byIcon(FluentIcons.favorite_star_fill)).color,
        SealColors.ratingStar,
      );
      final image = find.byType(SeerrImage);
      final cover = t.getSize(image);
      expect(cover.width, inInclusiveRange(148, 184));
      expect(cover.height, closeTo(cover.width * 1.5, .01));
      final clip = find
          .ancestor(of: image, matching: find.byType(ClipRRect))
          .first;
      expect(t.widget<ClipRRect>(clip).borderRadius, BorderRadius.circular(8));
      expect(t.getRect(clip), t.getRect(image));
      expect(t.getTopLeft(year).dy, greaterThan(t.getBottomLeft(clip).dy));
      final manager = FocusManager.instance;
      final previous = manager.highlightStrategy;
      addTearDown(() => manager.highlightStrategy = previous);
      manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(t.getCenter(image));
      await t.pumpAndSettle();
      expect(
        t
            .widget<AnimatedScale>(
              find.ancestor(of: image, matching: find.byType(AnimatedScale)),
            )
            .scale,
        1.04,
      );
      await mouse.removePointer();
      await t.pumpAndSettle();
      Focus.of(t.element(year)).requestFocus();
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      expect(
        Focus.of(t.element(find.text(l.seerrWatch))).hasPrimaryFocus,
        isTrue,
      );
    },
  );

  testWidgets('bright and missing posters clip cleanly at fractional DPI', (
    t,
  ) async {
    const path = '/bright.jpg';
    final source = seerrArtwork(_server, path, cacheImages: false)!;
    final key = CachedNetworkImageProvider(
      source.url,
      cacheKey: 'seerr/${_server.id}/${source.url}',
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xFFFFEE55), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final bright = (await t.runAsync(() => picture.toImage(16, 24)))!;
    picture.dispose();
    t.binding.imageCache.putIfAbsent(
      key,
      () =>
          OneFrameImageStreamCompleter(Future.value(ImageInfo(image: bright))),
    );
    final client = _Client()
      ..count = 2
      ..poster = path;
    final l = await _open(t, client);
    final covers = find.descendant(
      of: find.widgetWithText(SeerrRail, l.seerrTrending),
      matching: find.byType(SeerrImage),
    );
    for (final scale in [1.25, 1.5]) {
      t.view.devicePixelRatio = scale;
      t.view.physicalSize = Size(1220 * scale, 800 * scale);
      await t.pumpAndSettle();
      await Scrollable.ensureVisible(t.element(covers.first), alignment: .5);
      await t.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        final cover = covers.at(i);
        final layer = t.renderObject<RenderRepaintBoundary>(
          find
              .ancestor(of: cover, matching: find.byType(RepaintBoundary))
              .first,
        );
        final size = t.getSize(cover) * scale;
        final image = (await t.runAsync(
          () => layer.toImage(pixelRatio: scale),
        ))!;
        final data = (await t.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        int pixel(int x, int y) => data.getUint32((image.width * y + x) * 4);
        final right = size.width.floor() - 1;
        final bottom = size.height.floor() - 1;
        for (final x in [0, right]) {
          for (final y in [0, bottom]) {
            expect(pixel(x, y), 0, reason: 'corner $x,$y at $scale');
          }
          expect(pixel(x, bottom ~/ 2), i == 0 ? 0xFFEE55FF : 0x252525FF);
        }
        expect(pixel(right ~/ 2, 0), i == 0 ? 0xFFEE55FF : 0x252525FF);
        image.dispose();
      }
    }
  });

  testWidgets(
    '360px paging clears the floating toolbar and preserves content on refresh failure',
    (t) async {
      final client = _Client()..count = 8;
      final l = await _open(t, client, width: 360);
      t.view.devicePixelRatio = 1.25;
      t.view.physicalSize = const Size(450, 1000);
      await t.pumpAndSettle();
      final tab = find.byKey(const ValueKey('seerrTab:movies'));
      await _tap(t, tab);
      final posters = find.byType(SeerrImage);
      expect(t.getTopLeft(posters.first).dx, 16);
      expect(t.getSize(posters.first), const Size(156, 234));
      expect(
        t.getTopLeft(posters.at(1)).dx - t.getTopRight(posters.first).dx,
        16,
      );
      final next = find.byKey(const ValueKey('seerrPage:1')).last;
      final glass = find
          .ancestor(of: next, matching: find.byType(WindowGlass))
          .first;
      expect(t.getSize(next), const Size.square(36));
      expect(t.getSize(glass), const Size.square(36));
      expect(t.widget<WindowGlass>(glass).radius, 18);
      expect(
        FocusTheme.of(t.element(next)).borderRadius,
        BorderRadius.circular(18),
      );
      await Scrollable.ensureVisible(t.element(next), alignment: .5);
      await t.pumpAndSettle();
      await _tap(t, next);
      expect(t.getTopLeft(tab).dy, 122);
      expect(find.text('2 / 2'), findsNWidgets(2));
      client.failure = '/discover/movies';
      await _tap(t, find.byKey(const Key('refreshRotation')));
      expect(find.text(l.seerrLoadFailed), findsOneWidget);
      expect(posters, findsNWidgets(8));
      client.failure = null;
      await _tap(t, find.text(l.retry));
      expect(find.text(l.seerrLoadFailed), findsNothing);
      expect(posters, findsNWidgets(8));
    },
  );

  for (final locale in ['zh', 'en']) {
    testWidgets(
      '148px posters show compact single-line actions in $locale',
      (t) async {
        await loadMiSans(t, weight: 'Semibold');
        const session = SeerrSession(
          user: SeerrUser(id: 8, permissions: SeerrPermissions(32 | 1024)),
          settings: SeerrSettings(movie4kEnabled: true),
        );
        SeerrMedia movie(
          int id,
          SeerrStatus status, {
          SeerrStatus status4k = SeerrStatus.unknown,
        }) => SeerrMedia(
          type: SeerrType.movie,
          tmdbId: id,
          title: 'Movie $id',
          status: status,
          status4k: status4k,
        );
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              currentServerProvider.overrideWithValue(null),
              seerrSessionProvider.overrideWith((_) => session),
            ],
            child: FluentApp(
              theme: sealTheme.copyWith(visualDensity: VisualDensity.compact),
              locale: Locale(locale),
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                FluentLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: SeerrRail(
                title: 'Movies',
                items: [
                  movie(1, SeerrStatus.available),
                  movie(2, SeerrStatus.unknown),
                  movie(3, SeerrStatus.pending),
                  movie(
                    4,
                    SeerrStatus.failed,
                    status4k: SeerrStatus.processing,
                  ),
                ],
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final l = AppLocalizations.of(t.element(find.byType(SeerrRail)));
        final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer();
        addTearDown(mouse.removePointer);
        for (final label in [
          locale == 'zh' ? '去观看' : 'Watch',
          l.seerrRequest,
          l.seerrRequest4k,
          l.seerrMore,
        ]) {
          final button = find.widgetWithText(FilledButton, label);
          final clip = find
              .ancestor(of: button, matching: find.byType(ClipRRect))
              .first;
          final cover = t.getRect(clip);
          expect(cover.size, const Size(148, 222));
          expect(
            t.widget<ClipRRect>(clip).borderRadius,
            BorderRadius.circular(8),
          );
          expect(button.hitTestable(), findsNothing);
          await mouse.moveTo(t.getCenter(button));
          await t.pumpAndSettle();
          expect(button.hitTestable(), findsOneWidget);
          final rect = t.getRect(button);
          expect(rect.bottomLeft, cover.bottomLeft + const Offset(8, -8));
          expect(rect.width, 132);
          expect(rect.height, inInclusiveRange(28, 30));
          final style = t.widget<FilledButton>(button).style!;
          expect(
            style.shape!.resolve({WidgetState.hovered}),
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          );
          expect(
            style.padding!.resolve({WidgetState.hovered}),
            const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          );
          final text = t.renderObject<RenderParagraph>(find.text(label));
          expect(text.text.style!.fontSize, 12);
          expect(text.text.style!.fontWeight, FontWeight.w600);
          expect(text.maxLines, 1);
          expect(text.overflow, TextOverflow.ellipsis);
          expect(text.didExceedMaxLines, isFalse);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'all Discover shelves, filters, paging and TV details at 360px in $locale',
      (t) async {
        final client = _Client();
        final l = await _open(t, client, locale: locale, width: 360);
        for (final label in [
          l.seerrRecentMedia,
          l.seerrRecentRequests,
          l.seerrTrending,
          l.seerrPopularMovies,
          l.seerrUpcomingMovies,
          l.seerrPopularShows,
          l.seerrUpcomingShows,
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        Finder tab(String key) => find.byKey(ValueKey('seerrTab:$key'));
        await _tap(t, tab('movies'));
        await _tap(t, find.byKey(const Key('seerrSort')));
        await _tap(t, find.text(l.seerrSortRating).last);
        await _tap(t, find.byKey(const Key('seerrGenre')));
        await _tap(t, find.text('Drama').last);
        await _tap(t, find.byKey(const ValueKey('seerrPage:1')).first);
        final page = client.calls
            .lastWhere((c) => c.$1 == '/discover/movies')
            .$2;
        expect(page['page'], 2);
        expect(page['genre'], 9);
        expect(page['sortBy'], 'vote_average.desc');
        await Scrollable.ensureVisible(
          t.element(tab('requests')),
          alignment: 1,
        );
        await t.pumpAndSettle();
        await _tap(t, tab('requests'));
        expect(find.text(l.seerrReqEmpty), findsOneWidget);
        await _tap(t, tab('tv'));
        await _tap(t, find.text('Severance').first);
        final detail = t.widget<SeerrDetailPage>(find.byType(SeerrDetailPage));
        expect(detail.type, SeerrType.tv);
        expect(detail.tmdbId, 2);
        expect(t.takeException(), isNull);
      },
    );
  }
}
