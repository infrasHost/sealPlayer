import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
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
  bool verify = false;
  int logins = 0;

  @override
  Future<void> login(String password) async {
    logins++;
    if (password != 'valid') throw const SeerrPasswordRequired();
    verify = false;
  }

  @override
  Future<Object?> get(String path, {_Json? query}) async {
    calls.add((path, query ?? {}));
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
            {
              'id': tv ? 2 : 1,
              'mediaType': tv ? 'tv' : 'movie',
              'title': 'Clayface',
              'name': 'Severance',
              'voteAverage': 7.8,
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
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 800);
  addTearDown(t.view.reset);
  final state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
  final cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  addTearDown(Hive.close);
  state.putAll({
    'servers': jsonEncode([server]),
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
            StubHttpAdapter(
              (r) => r.path.endsWith('/Items/Latest') ? [] : emptyItems(),
            ),
          ),
        ),
        seerrClientProvider.overrideWithValue(client),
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

void main() {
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
      expect(find.textContaining(l.seerrConfigTitle), findsOneWidget);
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
      for (final value in ['wrong', 'valid']) {
        await t.enterText(input, value);
        await _tap(t, find.text(l.seerrVerifyAction));
        if (value == 'wrong') {
          expect(find.text(l.seerrVerifyRejected), findsOneWidget);
        }
      }
      expect(client.logins, 2);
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
      final search = find.byKey(const Key('browseSearch'));
      await _tap(t, search);
      expect(find.text('Emby term'), findsNothing);
      await t.enterText(search, 'none');
      await t.pump(const Duration(milliseconds: 600));
      expect(client.calls.where((c) => c.$1 == '/search'), isEmpty);
      await t.testTextInput.receiveAction(TextInputAction.search);
      await t.pumpAndSettle();
      expect(find.text(l.searchEmpty('none')), findsOneWidget);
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

  for (final locale in ['zh', 'en']) {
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
