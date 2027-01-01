import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/features/seerr/seerr_api.dart';
import 'package:sealplayer2/features/seerr/seerr_client.dart';
import 'package:sealplayer2/features/seerr/seerr_detail_info.dart';
import 'package:sealplayer2/features/seerr/seerr_detail_page.dart';
import 'package:sealplayer2/features/seerr/seerr_models.dart';
import 'package:sealplayer2/features/seerr/seerr_providers.dart';
import 'package:sealplayer2/features/seerr/seerr_requests_view.dart';
import 'package:sealplayer2/features/seerr/seerr_widgets.dart';
import 'package:sealplayer2/features/servers/server_dialog.dart';

typedef _Json = Map<String, dynamic>;

class _OfflineImages extends Fake implements BaseCacheManager {
  final urls = <String>[];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    urls.add(url);
    throw StateError('offline');
  }
}

class _Client extends Fake implements SeerrClient {
  final reads = <String>[];
  final responses = <String, _Json>{};
  final writes = <String>[];
  final queries = <_Json>[];
  final bodies = <_Json>[];
  int permissions = 32;
  bool partial = true;
  String? failure;
  Completer<void>? saving;
  Completer<void>? approving;
  final rows = <_Json>[];

  void request(int id, {int owner = 8, int status = 1, bool movie = false}) {
    rows.add({
      'id': id,
      'status': status,
      'requestedBy': {'id': owner, 'displayName': 'User $owner'},
      'media': {
        'tmdbId': movie ? 23 : 42,
        'title': 'Title $id',
        'posterPath': '/poster.jpg',
        'mediaType': movie ? 'movie' : 'tv',
        'status': movie ? 5 : 4,
      },
      if (!movie)
        'seasons': [
          {'seasonNumber': 2},
        ],
      'serverId': 0,
      'profileId': 11,
      'rootFolder': '/shows',
      'tags': [2],
    });
  }

  @override
  Future<Object?> get(String path, {Map<String, dynamic>? query}) async {
    reads.add(path);
    if (failure == path) throw Exception('HTTP 502 backend');
    if (responses[path] case final response?) return response;
    switch (path) {
      case '/settings/public':
        return {
          'series4kEnabled': true,
          'movie4kEnabled': true,
          'partialRequestsEnabled': partial,
        };
      case '/auth/me':
        return {'permissions': permissions, 'id': 8};
      case '/tv/42':
        return {
          'id': 42,
          'name': '人生切割术',
          'originalName': 'Severance',
          'voteAverage': 8.7,
          'firstAirDate': '2022-01-01',
          'lastAirDate': '2026-02-25',
          'episodeRunTime': [42],
          'genres': [
            {'id': 6, 'name': 'Science Fiction'},
          ],
          'overview':
              'An unusually long description of the series and how it was made.',
          'seasons': [
            for (var i = 0; i < 7; i++)
              {'seasonNumber': i, 'episodeCount': i == 6 ? 0 : 10},
          ],
          'mediaInfo': {
            'status': 4,
            'seasons': [
              {'seasonNumber': 1, 'status': 5},
              {'seasonNumber': 2, 'status': 2},
              {'seasonNumber': 3, 'status': 3},
              {'seasonNumber': 4, 'status4k': 5},
            ],
          },
        };
      case '/tv/42/season/1':
        return {
          'seasonNumber': 1,
          'episodes': [
            {
              'episodeNumber': 1,
              'name': 'Good News About Hell',
              'airDate': '2022-02-18',
              'overview': 'A first day.',
            },
          ],
        };
      case '/movie/23':
        return {
          'id': 23,
          'title': 'A movie with a very long title',
          'runtime': 118,
          'mediaInfo': {'status': 5},
        };
      case '/request':
        queries.add(query!);
        return {
          'pageInfo': {'pages': 2, 'results': 12},
          'results': rows,
        };
      case '/service/radarr':
      case '/service/sonarr':
        return [
          {'id': 0, 'name': 'Main', 'isDefault': true},
          {'id': 1, 'name': 'Second'},
          {'id': 2, 'name': 'Ultra HD', 'is4k': true},
        ];
      case '/service/sonarr/0':
      case '/service/sonarr/1':
      case '/service/radarr/2':
        final id = int.parse(path.split('/').last);
        return {
          'server': {
            'id': id,
            'activeProfileId': 10,
            'activeDirectory': '/main',
            'activeLanguageProfileId': 4,
          },
          'profiles': [
            {'id': 10, 'name': 'HD $id'},
            {'id': 11, 'name': 'WEB'},
          ],
          'rootFolders': [
            {'path': '/main'},
            {'path': '/shows'},
          ],
          'languageProfiles': [
            {'id': 4, 'name': 'English'},
            {'id': 6, 'name': 'French'},
          ],
          'tags': [
            {'id': 2, 'label': 'Drama'},
            {'id': 5, 'label': 'Sci-Fi'},
          ],
        };
      default:
        if (path.endsWith('/similar') || path.endsWith('/recommendations')) {
          return {
            'results': [
              {'id': 9, 'name': 'Related', 'title': 'Related'},
            ],
          };
        }
        throw StateError(path);
    }
  }

  _Json _write(String path, _Json? data) {
    writes.add(path);
    if (data != null) bodies.add(data);
    if (path == failure) throw Exception('HTTP 409 backend');
    return {'id': 1};
  }

  @override
  Future<Object?> post(String path, {_Json? data}) async {
    final result = _write(path, data);
    await approving?.future;
    return result;
  }

  @override
  Future<Object?> put(String path, {_Json? data}) async {
    final result = _write('PUT $path', data);
    await saving?.future;
    return result;
  }

  @override
  Future<Object?> delete(String path) async => _write('DELETE $path', null);
}

const _series = SeerrDetailPage(type: SeerrType.tv, tmdbId: 42);
const _movie = SeerrDetailPage(type: SeerrType.movie, tmdbId: 23);
const _requests = SingleChildScrollView(
  padding: EdgeInsets.symmetric(horizontal: 24),
  child: SeerrRequestsView(),
);

Future<AppLocalizations> _show(
  WidgetTester tester,
  _Client client,
  Widget child, {
  String language = 'en',
  double width = 360,
  double scale = 1,
  _OfflineImages? images,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 680));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final api = SeerrApi(client, language: language);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentServerProvider.overrideWithValue(
          images == null
              ? null
              : const Server(
                  id: 'fixture',
                  name: 'Library',
                  username: 'viewer',
                  userId: '1',
                  routes: [ServerRoute(name: '', url: 'https://library.test')],
                  seerrUrl: 'https://seerr.test',
                ),
        ),
        if (images != null) imageCacheManagerProvider.overrideWithValue(images),
        seerrApiProvider.overrideWithValue(api),
      ],
      child: FluentApp(
        theme: sealTheme,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: child!,
        ),
        locale: Locale(language),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) => ref.watch(seerrSessionProvider).hasValue
              ? child
              : const SizedBox(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return AppLocalizations.of(tester.element(find.byWidget(child)));
}

Finder _dialog(String text) =>
    find.descendant(of: find.byType(ServerDialog), matching: find.text(text));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

// Let the transient status message enter and leave the overlay.
Future<void> _dismissNotice(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 4));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'detail links dispatch only the two verified title URLs on click',
    (tester) async {
      final client = _Client();
      final opened = <String>[];
      final info = SeerrDetailInfo(
        media: SeerrMedia.fromJson({
          'id': 42,
          'name': 'Series',
          'externalIds': {'imdbId': 'tt1234'},
          'homepage': 'https://unknown.test',
        }, type: SeerrType.tv),
        openLink: (context, url) async => opened.add(url),
      );
      await _show(tester, client, info);
      expect(opened, isEmpty);
      await _tap(tester, find.text('TMDB'));
      await _tap(tester, find.text('IMDb'));
      expect(opened, [
        'https://www.themoviedb.org/tv/42',
        'https://www.imdb.com/title/tt1234/',
      ]);
      expect(client.reads, ['/settings/public', '/auth/me']);
    },
  );

  testWidgets(
    'refresh maps the five edition labels independently under read-only permissions',
    (t) async {
      final client = _Client()..permissions = 0;
      void status(int code) {
        client.responses['/movie/23'] = {
          'id': 23,
          'title': 'Five states',
          'mediaInfo': {'status': code, 'status4k': 6 - code},
        };
      }

      status(1);
      final l = await _show(t, client, _movie, language: 'zh');
      const labels = ['未入库', '已请求', '处理中', '部分入库', '已入库'];
      for (int code = 1; code <= 5; code++) {
        if (code > 1) {
          status(code);
          await _tap(t, find.byIcon(FluentIcons.refresh));
        }
        expect(
          find.text('${l.seerrDetailStandard} · ${labels[code - 1]}'),
          findsOneWidget,
        );
        expect(find.text('4K · ${labels[5 - code]}'), findsOneWidget);
        expect(find.text(l.seerrRequest), findsNothing);
        expect(find.text(l.seerrRequest4k), findsNothing);
      }
      expect(client.writes, isEmpty);
    },
  );

  for (final language in ['zh', 'en']) {
    testWidgets('$language • full movie, two editions, crew, cast and links', (
      tester,
    ) async {
      final client = _Client()..permissions = 32 | 2048;
      client.responses['/movie/23'] = {
        'id': 23,
        'title': 'Morning Tide',
        'originalTitle': 'Marée haute',
        'tagline': 'On the horizon',
        'overview': 'Out on the water. ' * 24,
        'status': 'Released',
        'voteAverage': 7.82,
        'releaseDate': '2025-06-12',
        'runtime': 117,
        'genres': [
          {'id': 1, 'name': 'Adventure'},
        ],
        'releases': {
          'results': [
            {
              'iso_3166_1': 'CA',
              'release_dates': [
                {'certification': 'PG'},
              ],
            },
          ],
        },
        'mediaInfo': {'status': 5, 'status4k': 1},
        'budget': 6500000,
        'revenue': 12000000,
        'originalLanguage': 'fr',
        'productionCompanies': [
          {'name': 'Ocean Studio'},
        ],
        'productionCountries': [
          {'name': 'France'},
        ],
        'collection': {'name': 'Sea Stories'},
        'externalIds': {'imdbId': 'tt1234567'},
        'keywords': [
          {'name': 'coast'},
          {'name': 'island'},
        ],
        'watchProviders': [
          {
            'iso_3166_1': 'US',
            'flatrate': [
              {'name': 'Stream One'},
            ],
          },
        ],
        'credits': {
          'crew': [
            for (var i = 0; i < 6; i++) {'name': 'Writer $i', 'job': 'Writer'},
            {'name': 'Lee', 'job': 'Director'},
          ],
          'cast': [
            {
              'name': 'Marin',
              'character': 'Captain',
              'profilePath': '/marin.jpg',
            },
            {'name': 'Lu'},
          ],
        },
      };
      final wide = language == 'zh';
      final images = _OfflineImages();
      final l = await _show(
        tester,
        client,
        _movie,
        language: language,
        width: wide ? 1320 : 360,
        scale: wide ? 1 : 1.5,
        images: images,
      );
      for (final text in [
        'Morning Tide',
        '(2025)',
        'Marée haute',
        'On the horizon',
        l.seerrDetailReleased,
        '${l.seerrDetailStandard} · ${l.seerrAvailable}',
        '4K · ${l.seerrDetailUnavailable}',
        r'US$6,500,000',
        r'US$12,000,000',
        'fr',
        'Ocean Studio',
        'France',
        'Sea Stories',
        'coast',
        'island',
        'Stream One',
        l.director,
        'Lee',
        'Writer 4',
        'Marin',
        'Captain',
        'Lu',
        wide ? '2025年6月12日' : 'Jun 12, 2025',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining('PG (CA)'), findsOneWidget);
      expect(find.textContaining('7.8'), findsOneWidget);
      expect(
        find.byTooltip('https://www.themoviedb.org/movie/23'),
        findsOneWidget,
      );
      expect(
        find.byTooltip('https://www.imdb.com/title/tt1234567/'),
        findsOneWidget,
      );
      final portrait = find.byWidgetPredicate(
        (w) => w is SeerrImage && w.path == '/marin.jpg',
      );
      expect(images.urls, ['https://image.tmdb.org/t/p/w500/marin.jpg']);
      expect(tester.widget<SeerrImage>(portrait).avatar, isFalse);
      expect(tester.getSize(portrait), const Size.square(90));
      expect(
        find.descendant(
          of: portrait,
          matching: find.byIcon(FluentIcons.contact),
        ),
        findsOneWidget,
      );
      final primary = tester
          .widgetList<SeerrButton>(find.byType(SeerrButton))
          .singleWhere((b) => b.primary);
      expect(primary.label, l.seerrWatch);
      expect(find.text(l.seerrRequest4k), findsOneWidget);
      final details = tester.getTopLeft(find.text(l.seerrDetailOriginalTitle));
      final keywords = tester.getTopLeft(find.text('coast'));
      if (wide) {
        expect(details.dx, greaterThan(920));
        expect(details.dy, lessThan(keywords.dy));
        expect(
          tester.getBottomLeft(find.byType(SeerrImage).at(1)).dy,
          closeTo(tester.getBottomLeft(find.byWidget(primary)).dy, 1),
        );
      } else {
        expect(details.dy, greaterThan(keywords.dy));
      }
      expect(find.text('Writer 5'), findsNothing);
      await _tap(tester, find.text(l.seerrDetailFullCrew));
      expect(find.text('Writer 5'), findsOneWidget);
      await _tap(tester, find.text(l.overviewCollapse));
      expect(find.text('Writer 5'), findsNothing);
      await _tap(tester, find.text(l.overviewExpand));
      expect(find.text(('Out on the water. ' * 24).trim()), findsOneWidget);
      expect(client.reads, [
        '/settings/public',
        '/auth/me',
        '/movie/23',
        '/movie/23/recommendations',
        '/movie/23/similar',
      ]);
      expect(client.writes, isEmpty);
    });

    testWidgets('$language • sparse movie hides empty sections and rows', (
      tester,
    ) async {
      final client = _Client()..permissions = 0;
      client.responses.addAll({
        '/movie/23': {
          'id': 23,
          'title': 'Sparse',
          'originalTitle': 'Sparse',
          'tagline': 'null',
          'releaseDate': '2025-02-30',
          'budget': 0,
          'revenue': -12,
          'voteAverage': 0,
          'imdbId': 'ttbad',
          'credits': {
            'cast': [
              {'name': '  '},
            ],
          },
        },
        '/movie/23/recommendations': {'results': []},
        '/movie/23/similar': {'results': []},
      });
      final l = await _show(tester, client, _movie, language: language);
      expect(find.text('Sparse'), findsOneWidget);
      expect(find.text('TMDB'), findsOneWidget);
      for (final text in [
        'IMDb',
        'null',
        l.seerrDetailOverview,
        l.seerrDetailOriginalTitle,
        l.seerrDetailCast,
        l.seerrDetailReleaseDate,
        l.seerrDetailRevenue,
        l.seerrDetailBudget,
        l.seerrDetailRecommended,
        l.sectionSimilar,
        l.seerrRequest,
      ]) {
        expect(find.text(text), findsNothing);
      }
      expect(find.byType(SeerrTag), findsNothing);
      expect(find.byType(SeerrRail), findsNothing);
      expect(find.textContaining('★'), findsNothing);
    });
    testWidgets(
      '$language • series facts and seasons load in place, newest first',
      (tester) async {
        final wide = language == 'en';
        final images = _OfflineImages();
        final client = _Client();
        client.responses.addAll({
          '/settings/public': {
            'series4kEnabled': true,
            'enableSpecialEpisodes': true,
          },
          '/tv/42': {
            'id': 42,
            'name': 'Tides',
            'originalName': '潮汐',
            'status': 'Returning Series',
            'firstAirDate': '2021-01-21',
            'lastAirDate': '2025-06-17',
            'contentRatings': {
              'results': [
                {'iso_3166_1': 'US', 'rating': 'TV-14'},
              ],
            },
            'createdBy': [
              {'name': 'Lee'},
            ],
            'credits': {
              'crew': [
                {'name': 'Lee', 'job': 'Creator'},
              ],
              'cast': [
                {'name': 'Ari'},
              ],
            },
            'networks': [
              {'name': 'North TV'},
            ],
            'watchProviders': [
              {
                'iso_3166_1': 'US',
                'flatrate': [
                  {'name': 'Stream North'},
                ],
              },
            ],
            'keywords': [
              {'name': 'sea'},
            ],
            'numberOfSeasons': 31,
            'numberOfEpisodes': 300,
            'episodeRunTime': [48],
            'lastEpisodeToAir': {
              'seasonNumber': 30,
              'episodeNumber': 10,
              'name': 'Tonight',
              'airDate': '2025-06-17',
            },
            'nextEpisodeToAir': {
              'seasonNumber': 31,
              'episodeNumber': 1,
              'name': 'Tomorrow',
              'airDate': '2026-01-13',
            },
            'mediaInfo': {
              'status': 4,
              'status4k': 1,
              'seasons': [
                {'seasonNumber': 30, 'status': 5, 'status4k': 1},
              ],
              'requests': [
                for (final is4k in [false, true])
                  {
                    'status': 2,
                    'is4k': is4k,
                    'seasons': [
                      {'seasonNumber': 30},
                    ],
                  },
              ],
            },
            'seasons': [
              for (var i = 0; i < 30; i++)
                {'seasonNumber': i, 'episodeCount': i == 2 ? 0 : 10},
              {
                'seasonNumber': 30,
                'episodeCount': 10,
                'name': 'Deep Water',
                'posterPath': '/season.jpg',
                'airDate': '2025-05-01',
                'overview': 'A remote station.',
              },
            ],
          },
          '/tv/42/season/30': {
            'seasonNumber': 30,
            'episodes': [
              {
                'episodeNumber': 2,
                'name': 'Early',
                'airDate': '2025-02-30',
                'overview': 'No still.',
              },
              {
                'episodeNumber': 10,
                'name': 'Late',
                'airDate': '2025-06-17',
                'overview': 'A long day. ' * 18,
                'stillPath': '/late.jpg',
              },
              {'episodeNumber': 4, 'name': 'Middle'},
              {'episodeNumber': 0, 'name': 'null'},
            ],
          },
          '/tv/42/season/29': {
            'seasonNumber': 29,
            'airDate': '2024-03-03',
            'overview': 'Earlier.',
            'episodes': [],
          },
        });
        final l = await _show(
          tester,
          client,
          _series,
          language: language,
          width: wide ? 1280 : 360,
          scale: wide ? 1 : 1.5,
          images: images,
        );
        final season = find.text(l.seerrDetailSeason(30));
        final previous = find.text(l.seerrDetailSeason(29));
        final calls = client.reads.where((s) => s.contains('/season/'));
        expect(calls, isEmpty);
        expect(images.urls, isEmpty);
        for (final text in [
          l.seerrDetailReturning,
          l.seerrDetailFirstAirDate,
          l.seerrDetailLastAirDate,
          wide ? 'Jan 21, 2021' : '2021年1月21日',
          wide ? 'Jun 17, 2025' : '2025年6月17日',
          'North TV',
          'Stream North',
          l.seerrDetailCreator,
          'Lee',
          l.episodeCount(300),
          l.seerrDetailLatestEpisode,
          l.playerNextEpisode,
          'Deep Water',
          '${l.seerrDetailStandard} · ${l.seerrDetailPartial}',
          '4K · ${l.seerrDetailUnavailable}',
          '${l.seerrDetailStandard} · ${l.seerrAvailable}',
          '4K · ${l.seerrProcessing}',
        ]) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        for (final field in [
          'TV-14 (US)',
          l.seerrDetailSeasonCount(31),
          l.seerrDetailEpisodeRuntime(48),
          'Tonight',
          wide ? 'Jan 13, 2026' : '2026年1月13日',
          'Tomorrow',
        ]) {
          expect(find.textContaining(field), findsOneWidget, reason: field);
        }
        expect(find.text(l.episodeCount(0)), findsNothing);
        expect(find.text('A remote station.'), findsNothing);
        double top(Finder finder) => tester.getTopLeft(finder).dy;
        expect(top(find.text('sea')), lessThan(top(season)));
        expect(top(season), lessThan(top(previous)));
        expect(
          top(find.text(l.seerrDetailSeason(1))),
          lessThan(top(find.text(l.seerrDetailSpecials))),
        );
        expect(
          top(find.text(l.seerrDetailSpecials)),
          lessThan(top(find.text(l.seerrDetailCast))),
        );
        if (wide) {
          expect(
            tester.getTopLeft(find.text(l.seerrDetailNetworks)).dx,
            greaterThan(900),
          );
          expect(tester.getTopLeft(season).dx, lessThan(80));
        } else {
          expect(top(find.text(l.playerNextEpisode)), lessThan(top(season)));
        }
        await _tap(tester, season);
        expect(calls, ['/tv/42/season/30']);
        expect(find.text('2025'), findsOneWidget);
        expect(find.text('A remote station.'), findsOneWidget);
        expect(find.textContaining(l.seerrDetailEpisode(0)), findsNothing);
        final newest = find.text('${l.seerrDetailEpisode(10)} · Late');
        final middle = find.text('${l.seerrDetailEpisode(4)} · Middle');
        final earliest = find.text('${l.seerrDetailEpisode(2)} · Early');
        expect(top(newest), lessThan(top(middle)));
        expect(top(middle), lessThan(top(earliest)));
        expect(top(earliest), lessThan(top(previous)));
        expect(find.text('No still.'), findsOneWidget);
        expect(
          images.urls,
          unorderedEquals([
            'https://image.tmdb.org/t/p/w500/season.jpg',
            'https://image.tmdb.org/t/p/w500/late.jpg',
          ]),
        );
        final still = find.byWidgetPredicate(
          (w) => w is SeerrImage && w.path == '/late.jpg',
        );
        final size = tester.getSize(still);
        expect(size.width / size.height, closeTo(16 / 9, .001));
        if (wide) {
          expect(
            tester.getTopLeft(still).dx,
            greaterThan(tester.getTopRight(newest).dx),
          );
          expect(top(still), closeTo(top(newest), 3));
        } else {
          expect(top(still), greaterThan(top(newest)));
        }
        await tester.binding.setSurfaceSize(Size(wide ? 360 : 1280, 680));
        await tester.pumpAndSettle();
        expect(newest, findsOneWidget);
        expect(calls, hasLength(1));
        client.failure = '/tv/42/season/29';
        await _tap(tester, previous);
        expect(previous.hitTestable(), findsOneWidget);
        expect(newest, findsNothing);
        expect(find.text(l.seerrLoadFailed), findsOneWidget);
        client.failure = null;
        await _tap(tester, find.text(l.retry));
        expect(find.text('Earlier.'), findsOneWidget);
        expect(find.text('2024'), findsOneWidget);
        expect(find.text(l.seasonEmpty), findsOneWidget);
        await _tap(tester, previous);
        expect(find.text('Earlier.'), findsNothing);
        expect(calls, [
          '/tv/42/season/30',
          '/tv/42/season/29',
          '/tv/42/season/29',
        ]);
        expect(client.writes, isEmpty);
      },
    );

    testWidgets(
      '$language • sparse series has no empty season or airing rows',
      (tester) async {
        final client = _Client();
        client.responses['/tv/42'] = {
          'id': 42,
          'name': 'Quiet',
          'status': 'Ended',
          'numberOfSeasons': 0,
          'numberOfEpisodes': 0,
          'contentRatings': {
            'results': [
              {'iso_3166_1': 'CA', 'rating': 'TV-PG'},
            ],
          },
          'watchProviders': [
            {
              'iso_3166_1': 'CA',
              'flatrate': [
                {'name': 'Hidden'},
              ],
            },
          ],
          'lastEpisodeToAir': {'episodeNumber': 0, 'name': 'null'},
          'nextEpisodeToAir': {'airDate': '2023-02-31'},
          'seasons': [
            {'seasonNumber': 0, 'name': 'Hidden'},
          ],
        };
        final l = await _show(tester, client, _series, language: language);
        expect(find.text(l.seerrDetailEnded), findsOneWidget);
        for (final text in [
          'Hidden',
          'TV-PG',
          l.seerrDetailSeasons,
          l.seerrDetailSpecials,
          l.seerrDetailNetworks,
          l.playerNextEpisode,
          l.seerrDetailLatestEpisode,
          l.seerrDetailTotalEpisodes,
          l.seerrDetailSeasonCount(0),
        ]) {
          expect(find.textContaining(text), findsNothing);
        }
        expect(client.reads.where((s) => s.contains('/season/')), isEmpty);
      },
    );

    testWidgets('$language • 360px detail, episodes and locked seasons', (
      tester,
    ) async {
      final client = _Client();
      final l = await _show(tester, client, _series, language: language);
      for (final text in [
        '人生切割术',
        'Severance',
        l.seerrDetailRecommended,
        l.sectionSimilar,
        l.seerrWatch,
        l.seerrDetailRemaining,
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      final cover = find.byType(SeerrImage).at(1);
      expect(tester.getSize(cover), const Size(100, 150));
      final clip = find
          .ancestor(of: cover, matching: find.byType(ClipRRect))
          .first;
      expect(
        tester.widget<ClipRRect>(clip).borderRadius,
        BorderRadius.circular(8),
      );
      expect(find.text('(2022–2026)'), findsOneWidget);
      final meta = tester.widget<Text>(find.textContaining('Science Fiction'));
      expect(meta.data, contains(l.seerrDetailEpisodeRuntime(42)));
      expect(meta.data, contains(l.seerrDetailSeasonCount(5)));
      final score = tester.widget<Text>(find.textContaining('8.7'));
      final spans = (score.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(score.style!.color, SealColors.textPrimary);
      expect(
        spans.singleWhere((s) => s.text == '★').style!.color,
        SealColors.ratingStar,
      );
      expect(find.text(l.seerrRequest4k), findsNothing);
      await _tap(tester, find.text(l.seerrDetailSeason(1)));
      expect(find.textContaining('Good News About Hell'), findsOneWidget);
      await _tap(tester, find.text(l.seerrDetailRemaining));
      expect(_dialog(l.seerrReqAdvanced), findsNothing);
      expect(
        tester.getSize(find.byType(PanelCloseButton)),
        const Size.square(30),
      );
      expect(_dialog('人生切割术'), findsOneWidget);
      expect(
        find.ancestor(
          of: _dialog(l.seerrReqSubmit),
          matching: find.byType(FilledButton),
        ),
        findsOneWidget,
      );
      expect(_dialog(l.seerrDetailSpecials), findsNothing);
      for (final n in [1, 2, 3, 6]) {
        final button = find
            .ancestor(
              of: _dialog(l.seerrDetailSeason(n)),
              matching: find.byType(HoverButton),
            )
            .first;
        expect(tester.widget<HoverButton>(button).onPressed, isNull);
      }
      await _tap(tester, _dialog(l.seerrDetailSeason(5)));
      await _tap(tester, _dialog(l.seerrDetailSeason(4)));
      await _tap(tester, _dialog(l.seerrReqSubmit));
      expect(client.bodies.single, {
        'mediaId': 42,
        'mediaType': 'tv',
        'is4k': false,
        'seasons': [4, 5],
      });
      expect(client.reads.where((s) => s == '/tv/42'), hasLength(2));
      await _dismissNotice(tester);
    });

    testWidgets(
      '$language • 360px request filters, pagination and owner cancellation',
      (tester) async {
        final client = _Client()
          ..request(1)
          ..request(2, owner: 9);
        final l = await _show(tester, client, _requests, language: language);
        expect(find.text('Title 2'), findsNothing);
        expect(find.text(l.seerrReqApprove), findsNothing);
        expect(find.text(l.seerrReqDelete), findsNothing);
        await _tap(tester, find.byKey(const ValueKey('seerrPage:1')));
        expect(client.queries.last['skip'], 10);
        await _tap(tester, find.text(l.seerrPending).first);
        await _tap(tester, find.text(l.seerrTv));
        final query = client.queries.last;
        expect(query['requestedBy'], 8);
        expect(query['filter'], 'pending');
        expect(query['mediaType'], 'tv');
        expect(query['skip'], 0);
        await _tap(tester, find.text(l.seerrReqCancel));
        client.rows.clear();
        await _tap(tester, _dialog(l.seerrReqCancel).last);
        expect(client.writes, ['DELETE /request/1']);
        expect(find.text(l.seerrReqEmpty), findsOneWidget);
        expect(find.text(l.seerrRequestEmptyHint), findsOneWidget);
        await _dismissNotice(tester);
      },
    );
  }

  testWidgets(
    'keyboard season toggle rejects misrouted episodes and retries in place',
    (tester) async {
      final client = _Client();
      const path = '/tv/42/season/6';
      client.responses[path] = {
        'seasonNumber': 5,
        'episodes': [
          {'episodeNumber': 1, 'name': 'Wrong season'},
        ],
      };
      final l = await _show(tester, client, _series, width: 840);
      final title = find.text(l.seerrDetailSeason(6));
      Future<void> toggle() async {
        await Scrollable.ensureVisible(tester.element(title), alignment: .5);
        Focus.of(tester.element(title)).requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }

      await toggle();
      expect(find.textContaining('Wrong season'), findsNothing);
      expect(find.text(l.seerrLoadFailed), findsOneWidget);
      client.responses[path] = {
        'seasonNumber': 6,
        'episodes': [
          {'episodeNumber': 1, 'name': 'Right season'},
        ],
      };
      await _tap(tester, find.text(l.retry));
      expect(find.textContaining('Right season'), findsOneWidget);
      expect(find.text(l.episodeCount(1)), findsOneWidget);
      await toggle();
      expect(find.textContaining('Right season'), findsNothing);
      expect(client.reads.where((s) => s.contains('/season/')), [path, path]);
    },
  );

  testWidgets(
    'switching resolution uses the other season locks and enforces complete requests',
    (tester) async {
      final client = _Client()
        ..permissions = 32 | 4096
        ..partial = false;
      final l = await _show(tester, client, _series);
      await _tap(tester, find.text(l.seerrDetailRemaining));
      await _tap(tester, _dialog(l.seerrReqStandard));
      await _tap(tester, find.text('4K'));
      await _tap(tester, _dialog(l.seerrReqSubmit));
      expect(client.bodies.single['seasons'], [1, 2, 3, 5]);
      expect(client.bodies.single['is4k'], true);
      await _dismissNotice(tester);
    },
  );

  testWidgets('4K movie request retries service and submission errors', (
    tester,
  ) async {
    final client = _Client()
      ..permissions = 32 | 2048 | 8192
      ..failure = '/service/radarr/2';
    final l = await _show(tester, client, _movie);
    expect(find.text(l.seerrWatch), findsOneWidget);
    expect(find.text(l.seerrRequest).hitTestable(), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SeerrRail),
        matching: find.text(l.seerrRequest),
      ),
      findsNWidgets(2),
    );
    await _tap(tester, find.text(l.seerrRequest4k));
    expect(_dialog(l.seerrReqServicesFailed), findsOneWidget);
    expect(find.textContaining('HTTP'), findsNothing);
    client.failure = '/request';
    await _tap(tester, _dialog(l.retry));
    expect(_dialog('Ultra HD'), findsOneWidget);
    await _tap(tester, _dialog('Sci-Fi'));
    await _tap(tester, _dialog(l.seerrReqSubmit));
    expect(_dialog(l.seerrReqSubmitFailed), findsOneWidget);
    expect(find.textContaining('HTTP'), findsNothing);
    client.failure = null;
    await _tap(tester, _dialog(l.seerrReqSubmit));
    expect(client.bodies.last['is4k'], true);
    expect(client.bodies.last['tags'], [5]);
    expect(client.bodies.last['serverId'], 2);
    await _dismissNotice(tester);
  });

  testWidgets(
    'Failed detail, episode and related refreshes retain the visible content',
    (tester) async {
      final client = _Client();
      final l = await _show(tester, client, _series);
      await _tap(tester, find.text(l.seerrDetailSeason(1)));
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(SeerrDetailPage)),
        listen: false,
      );
      for (final path in ['/tv/42', '/tv/42/season/1', '/tv/42/similar']) {
        client.failure = path;
        scope.read(seerrRefreshProvider.notifier).state++;
        await tester.pumpAndSettle();
        expect(find.text(l.seerrLoadFailed), findsOneWidget);
        expect(find.text('Severance'), findsOneWidget);
        expect(find.textContaining('Good News About Hell'), findsOneWidget);
        expect(find.text('Related'), findsNWidgets(2));
        client.failure = null;
        await _tap(tester, find.text(l.retry));
        expect(find.text(l.seerrLoadFailed), findsNothing);
      }
    },
  );

  testWidgets(
    'A pending request keeps its height while approving and keeps its thumbnail on a failed refresh',
    (tester) async {
      final client = _Client()
        ..permissions = 16
        ..request(15, owner: 1)
        ..approving = Completer<void>();
      final l = await _show(tester, client, _requests);
      final grid = find.byType(SeerrRequestGrid);
      final image = find
          .descendant(of: grid, matching: find.byType(SeerrImage))
          .first;
      expect(tester.getSize(image), const Size(66, 99));
      final actions = tester.widgetList<SeerrButton>(
        find.descendant(of: grid, matching: find.byType(SeerrButton)),
      );
      expect(
        actions.singleWhere((action) => action.primary).label,
        l.seerrReqApprove,
      );
      expect(actions.every((action) => action.color == null), isTrue);
      final height = tester.getSize(grid).height;
      final approve = find.text(l.seerrReqApprove);
      await tester.ensureVisible(approve);
      await tester.tap(approve);
      await tester.pump();
      expect(
        find.descendant(of: grid, matching: find.byType(ProgressBar)),
        findsOneWidget,
      );
      expect(tester.getSize(grid).height, height);
      client.failure = '/request';
      client.approving!.complete();
      await tester.pumpAndSettle();
      expect(find.text(l.seerrLoadFailed), findsOneWidget);
      expect(find.text('Title 15'), findsOneWidget);
      expect(tester.getSize(image), const Size(66, 99));
      client.failure = null;
      await _tap(tester, find.text(l.retry));
      await _dismissNotice(tester);
      expect(find.text(l.seerrLoadFailed), findsNothing);
    },
  );

  testWidgets('management controls and retry depend on request status', (
    tester,
  ) async {
    final client = _Client()
      ..permissions = 16
      ..request(9, owner: 1)
      ..request(4, status: 4, movie: true);
    final l = await _show(tester, client, _requests, width: 1100);
    expect(find.text(l.seerrReqApprove), findsOneWidget);
    expect(find.text(l.seerrReqEdit), findsOneWidget);
    expect(find.text(l.seerrReqDecline), findsOneWidget);
    expect(find.text(l.seerrReqDelete), findsNWidgets(2));
    await _tap(tester, find.text(l.retry));
    await _dismissNotice(tester);
    await _tap(tester, find.text(l.seerrReqApprove));
    await _dismissNotice(tester);
    await _tap(tester, find.text(l.seerrReqDecline));
    await _dismissNotice(tester);
    await _tap(tester, find.text(l.seerrReqDelete).last);
    await _tap(tester, _dialog(l.seerrReqDelete).last);
    await _dismissNotice(tester);
    expect(client.writes, [
      '/request/4/retry',
      '/request/9/approve',
      '/request/9/decline',
      'DELETE /request/4',
    ]);
  });

  testWidgets(
    'view permission only allows cancellation of own pending requests',
    (tester) async {
      final client = _Client()
        ..permissions = 16384
        ..request(1, owner: 9)
        ..request(2)
        ..request(3, status: 4);
      final l = await _show(tester, client, _requests);
      expect(find.text('Title 1'), findsOneWidget);
      expect(find.text(l.seerrReqScopeView), findsOneWidget);
      expect(find.text(l.seerrReqCancel), findsOneWidget);
      for (final label in [
        l.seerrReqApprove,
        l.seerrReqDecline,
        l.seerrReqEdit,
        l.retry,
        l.seerrReqDelete,
      ]) {
        expect(find.text(label), findsNothing);
      }
      await _tap(tester, find.text(l.seerrReqCancel));
      await _tap(tester, _dialog(l.seerrReqKeep));
      expect(client.writes, isEmpty);
      await _tap(tester, find.text(l.seerrReqCancel));
      await _tap(tester, _dialog(l.seerrReqCancel).last);
      expect(client.writes, ['DELETE /request/2']);
      await _dismissNotice(tester);
    },
  );

  testWidgets(
    'save without approving clears tags and waits for the write before dismissal',
    (tester) async {
      final client = _Client()
        ..permissions = 16
        ..request(7)
        ..saving = Completer<void>();
      final l = await _show(tester, client, _requests, language: 'zh');
      await _tap(tester, find.text(l.seerrReqEdit));
      await _tap(tester, _dialog('Drama'));
      await _tap(tester, _dialog('WEB'));
      await _tap(tester, find.text('HD 0'));
      await _tap(tester, _dialog('/shows'));
      await _tap(tester, find.text('/main'));
      await tester.tap(_dialog(l.seerrReqSave));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ServerDialog), findsOneWidget);
      client.saving!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ServerDialog), findsNothing);
      expect(client.writes, ['PUT /request/7']);
      final body = client.bodies.single;
      expect(body['serverId'], 0);
      expect(body['tags'], isEmpty);
      expect(body['profileId'], 10);
      expect(body['rootFolder'], '/main');
      expect(client.queries, hasLength(2));
      await _dismissNotice(tester);
    },
  );

  testWidgets(
    'administrator edits seasons and service defaults before approval',
    (tester) async {
      final client = _Client()
        ..permissions = 2
        ..request(5, owner: 9);
      final l = await _show(tester, client, _requests);
      await _tap(tester, find.text(l.seerrReqEdit));
      final buttons = tester.widgetList<SeerrButton>(
        find.descendant(
          of: find.byType(ServerDialog),
          matching: find.byType(SeerrButton),
        ),
      );
      expect(
        buttons.singleWhere((button) => button.primary).label,
        l.seerrReqSaveApprove,
      );
      expect(
        buttons.singleWhere((button) => button.label == l.seerrReqSave).color,
        isNull,
      );
      expect(_dialog('WEB'), findsOneWidget);
      expect(_dialog('/shows'), findsOneWidget);
      await _tap(tester, _dialog(l.seerrDetailSeason(4)));
      await _tap(tester, _dialog('Main'));
      await _tap(tester, find.text('Second'));
      expect(_dialog('HD 1'), findsOneWidget);
      expect(_dialog('/main'), findsOneWidget);
      await _tap(tester, _dialog('English'));
      await _tap(tester, find.text('French'));
      await _tap(tester, _dialog('Sci-Fi'));
      await _tap(tester, _dialog(l.seerrReqSaveApprove));
      expect(client.writes, ['PUT /request/5', '/request/5/approve']);
      expect(client.bodies.single, {
        'mediaType': 'tv',
        'is4k': false,
        'seasons': [2, 4],
        'serverId': 1,
        'profileId': 10,
        'rootFolder': '/main',
        'languageProfileId': 6,
        'tags': [5],
      });
      await _dismissNotice(tester);
    },
  );

  testWidgets(
    'failed save stops approval, failed approval refreshes saved request',
    (tester) async {
      final client = _Client()
        ..permissions = 16
        ..request(5)
        ..failure = 'PUT /request/5';
      final l = await _show(tester, client, _requests, language: 'zh');
      await _tap(tester, find.text(l.seerrReqEdit));
      await _tap(tester, _dialog(l.seerrReqSaveApprove));
      expect(client.writes, ['PUT /request/5']);
      expect(_dialog(l.seerrReqSaveFailed), findsOneWidget);
      client.failure = '/request/5/approve';
      await _tap(tester, _dialog(l.seerrReqSaveApprove));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(l.seerrReqApprovalFailed), findsOneWidget);
      expect(client.queries, hasLength(2));
      await _dismissNotice(tester);
    },
  );
}
