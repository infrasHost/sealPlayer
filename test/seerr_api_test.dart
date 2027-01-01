import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/features/seerr/seerr_api.dart';
import 'package:sealplayer2/features/seerr/seerr_client.dart';
import 'package:sealplayer2/features/seerr/seerr_models.dart';

typedef _Json = Map<String, dynamic>;

class _Client extends Fake implements SeerrClient {
  final calls = <(String, String)>[];
  final params = <_Json>[];
  final replies = <String, Object?>{};
  FutureOr<Object?> Function(String, _Json)? read;

  Future<Object?> _send(String method, String path, _Json? data) async {
    calls.add((method, path));
    params.add(data ?? {});
    if (method == 'GET' && read != null) return read!(path, params.last);
    if (method == 'GET' && !replies.containsKey(path)) {
      fail('Unexpected GET $path');
    }
    return replies[path];
  }

  @override
  Future<Object?> get(String path, {_Json? query}) => _send('GET', path, query);
  @override
  Future<Object?> post(String path, {_Json? data}) => _send('POST', path, data);
  @override
  Future<Object?> put(String path, {_Json? data}) => _send('PUT', path, data);
  @override
  Future<Object?> delete(String path) => _send('DELETE', path, null);
}

_Json _library(int id, {String type = 'movie'}) => {
  'id': id + 1000,
  'tmdbId': id,
  'mediaType': type,
  'status': 5,
  'jellyfinMediaId': 'item-$id',
};

_Json _request(int id, {int owner = 7, int status = 1, _Json? media}) => {
  'id': id,
  'type': media?['mediaType'] ?? 'movie',
  'status': status,
  'requestedBy': {'id': owner, 'displayName': 'User $owner'},
  'media':
      media ?? {..._library(id), 'title': 'Film $id', 'posterPath': '/$id.jpg'},
};

void main() {
  late _Client client;
  late SeerrApi api;
  const movie = SeerrType.movie;
  const tv = SeerrType.tv;

  setUp(() {
    client = _Client();
    api = SeerrApi(client, language: 'zh-CN');
  });

  test(
    'search and trending retain only valid films and series in order',
    () async {
      final mixed = {
        'page': 3,
        'totalResults': 118,
        'totalPages': 6,
        'results': [
          {'mediaType': 'person', 'id': 7, 'name': 'Actor'},
          {'mediaType': 'movie', 'id': 7, 'title': 'A'},
          {'mediaType': 'collection', 'id': 3, 'title': 'Collection'},
          {'mediaType': 'tv', 'id': 7, 'name': 'B'},
          {'mediaType': 'movie', 'id': 0},
          {'mediaType': 'tv'},
          {'id': 8, 'name': 'Person'},
          null,
        ],
      };
      client.replies['/search'] = mixed;
      client.replies['/discover/trending'] = mixed;
      expect((await api.search('  ')).results, isEmpty);
      expect(client.calls, isEmpty);
      final page = await api.search('  春 & 夏?  ', page: 3);
      expect(client.params.single, {
        'query': '春 & 夏?',
        'page': 3,
        'language': 'zh-CN',
      });
      expect((page.page, page.totalPages, page.totalResults), (3, 6, 118));
      expect(page.results.map((m) => m.title), ['A', 'B']);
      expect((await api.trending()).map((m) => m.type), [movie, tv]);
      expect(client.params.last, {'page': 1, 'language': 'zh-CN'});
      expect(client.calls.length, 2);
    },
  );

  test(
    'browse separates original language and region from localized metadata',
    () async {
      client.replies.addAll({
        '/settings/public': {'originalLanguage': 'ja', 'discoverRegion': 'JP'},
        '/auth/me': {
          'id': 7,
          'settings': {
            'locale': 'en_GB',
            'originalLanguage': 'all',
            'streamingRegion': 'GB',
          },
        },
        '/genres/movie': [
          {'id': 1, 'name': 'Drama'},
        ],
        '/genres/tv': [
          {'id': 2, 'name': 'Mystery'},
        ],
        for (final path in [
          '/discover/movies',
          '/discover/tv',
          '/discover/movies/upcoming',
          '/discover/tv/upcoming',
        ])
          path: {
            'results': [
              {'id': 10},
              {'id': 99, 'mediaType': 'person'},
            ],
          },
      });
      await api.settings();
      final movies = await api.browse(
        movie,
        genre: 18,
        sortBy: 'vote_average.desc',
        page: 2,
      );
      expect(movies.results.single.type, movie);
      expect(client.params.last, {
        'language': 'ja',
        'watchRegion': 'JP',
        'genre': 18,
        'sortBy': 'vote_average.desc',
        'page': 2,
      });
      await api.me();
      final shows = await api.browse(tv, page: 900);
      expect(shows.results.single.type, tv);
      expect(client.params.last, {
        'language': 'all',
        'watchRegion': 'GB',
        'sortBy': 'popularity.desc',
        'page': 500,
      });
      expect((await api.genres(movie)).single.id, 1);
      expect((await api.genres(tv)).single.name, 'Mystery');
      expect(client.params.last, {'language': 'en-GB'});
      for (final type in [movie, tv]) {
        await api.browse(type, upcoming: true);
        expect(
          client.calls.last.$2,
          type == tv ? '/discover/tv/upcoming' : '/discover/movies/upcoming',
        );
        expect(client.params.last, {'language': 'en-GB', 'page': 1});
        await api.browse(type, upcoming: true, genre: 9);
        expect(client.params.last['genre'], 9);
        expect(
          client.params.last[type == tv
              ? 'firstAirDateGte'
              : 'primaryReleaseDateGte'],
          matches(r'^\d{4}-\d\d-\d\d$'),
        );
      }
    },
  );

  test(
    'detail, episodes, recommendations and similar follow typed routes',
    () async {
      client.replies.addAll({
        '/movie/5': {'id': 5, 'title': 'Movie'},
        '/tv/5': {'id': 5, 'name': 'Show'},
        '/tv/5/season/0': {
          'seasonNumber': 0,
          'name': 'Specials',
          'episodes': [
            {
              'episodeNumber': 1,
              'name': 'One',
              'stillPath': '/one.jpg',
              'airDate': '2024-01-01',
            },
          ],
        },
        '/tv/5/recommendations': {
          'results': [
            {'id': 7, 'name': 'Another show'},
          ],
        },
        '/movie/5/similar': {
          'results': [
            {'id': 8, 'title': 'Another movie'},
          ],
        },
      });
      expect((await api.detail(movie, 5)).title, 'Movie');
      expect((await api.detail(tv, 5)).title, 'Show');
      expect(client.calls, [('GET', '/movie/5'), ('GET', '/tv/5')]);
      final season = await api.season(5, 0);
      expect(season.episodeCount, 1);
      expect(season.episodes.single.name, 'One');
      expect(season.episodes.single.stillPath, '/one.jpg');
      expect(season.episodes.single.airDate, '2024-01-01');
      expect((await api.recommendations(tv, 5)).single.type, tv);
      expect((await api.similar(movie, 5)).single.title, 'Another movie');
      expect(client.params.map((p) => p['language']), everyElement('zh-CN'));
      expect(client.calls, [
        ('GET', '/movie/5'),
        ('GET', '/tv/5'),
        ('GET', '/tv/5/season/0'),
        ('GET', '/tv/5/recommendations'),
        ('GET', '/movie/5/similar'),
      ]);
    },
  );

  test(
    'detail selects regional ratings and subscriptions without extra reads',
    () async {
      final platforms = [
        for (final code in ['US', 'GB', 'HK'])
          {
            'iso_3166_1': code,
            'buy': [
              {'name': 'Shop'},
            ],
            'flatrate': [
              {'name': 'Stream $code'},
              {'name': 'Stream $code'},
            ],
          },
      ];
      client.replies.addAll({
        '/settings/public': {'discoverRegion': 'GB', 'streamingRegion': 'US'},
        '/auth/me': {
          'id': 8,
          'settings': {'discoverRegion': 'hk', 'streamingRegion': 'GB'},
        },
        '/movie/5': {
          'id': 5,
          'releases': {
            'results': [
              for (final (code, rating) in [
                ('US', 'PG'),
                ('GB', '12'),
                ('HK', 'IIA'),
              ])
                {
                  'iso_3166_1': code,
                  'release_dates': [
                    {'certification': ' '},
                    {'certification': rating},
                  ],
                },
            ],
          },
          'watchProviders': platforms,
        },
        '/tv/5': {
          'id': 5,
          'contentRatings': {
            'results': [
              {'iso_3166_1': 'US', 'rating': 'TV-PG'},
              {'iso_3166_1': 'HK', 'rating': 'M'},
            ],
          },
          'watchProviders': platforms,
          'seasons': [
            for (var n = 1; n <= 30; n++) {'seasonNumber': n},
          ],
        },
      });
      await api.settings();
      final defaults = await api.detail(movie, 5);
      expect(defaults.certification, (region: 'GB', rating: '12'));
      expect(defaults.streaming!.providers, ['Stream US']);
      await api.me();
      final film = await api.detail(movie, 5);
      final series = await api.detail(tv, 5);
      expect(film.certification, (region: 'HK', rating: 'IIA'));
      expect(series.certification, (region: 'HK', rating: 'M'));
      expect(series.seasons, hasLength(30));
      for (final item in [film, series]) {
        expect(item.streaming!.region, 'GB');
        expect(item.streaming!.providers, ['Stream GB']);
      }
      expect(client.calls, [
        ('GET', '/settings/public'),
        ('GET', '/movie/5'),
        ('GET', '/auth/me'),
        ('GET', '/movie/5'),
        ('GET', '/tv/5'),
      ]);
      expect(client.params.last, {'language': 'zh-CN'});
    },
  );

  test(
    'only movies can fall back to a labeled out-of-region certificate',
    () async {
      client.replies['/settings/public'] = {
        'discoverRegion': 'CA',
        'streamingRegion': 'CA',
      };
      await api.settings();
      final providers = [
        {
          'iso_3166_1': 'CA',
          'buy': [
            {'name': 'Store'},
          ],
        },
        {
          'iso_3166_1': 'US',
          'flatrate': [
            {'name': 'Stream US'},
          ],
        },
      ];
      client.replies['/movie/8'] = {
        'id': 8,
        'releases': {
          'results': [
            {
              'release_dates': [
                {'certification': 'Unknown country'},
              ],
            },
            {
              'iso_3166_1': 'CA',
              'release_dates': [
                {'certification': 'null'},
              ],
            },
            {
              'iso_3166_1': 'GB',
              'release_dates': [
                {'certification': 'PG'},
              ],
            },
          ],
        },
        'watchProviders': providers,
      };
      client.replies['/tv/8'] = {
        'id': 8,
        'contentRatings': {
          'results': [
            {'iso_3166_1': 'US', 'rating': 'TV-PG'},
          ],
        },
        'watchProviders': providers,
      };
      final film = await api.detail(movie, 8);
      final show = await api.detail(tv, 8);
      expect(film.certification, (region: 'GB', rating: 'PG'));
      expect(show.certification, isNull);
      expect(film.streaming, isNull);
      expect(show.streaming, isNull);
    },
  );

  test(
    'recent and request hydration share bounded typed lookups and preserve row state',
    () async {
      final gate = Completer<void>();
      var active = 0, peak = 0;
      client.read = (path, query) async {
        if (path == '/media') {
          expect(query, {
            'filter': 'allavailable',
            'take': 20,
            'sort': 'mediaAdded',
          });
          return {
            'results': [
              for (var i = 1; i <= 12; i++) _library(i),
              _library(9, type: 'person'),
              {'mediaType': 'tv', 'id': 105},
              {..._library(17), 'title': 'Complete', 'posterPath': '/17.jpg'},
            ],
          };
        }
        if (path == '/request') {
          return {
            'results': [
              _request(1, media: _library(1)),
              _request(2, media: _library(1, type: 'tv')),
              _request(
                3,
                media: {..._library(1), 'status': 2, 'jellyfinMediaId': null},
              ),
            ],
          };
        }
        active++;
        if (active > peak) peak = active;
        await gate.future;
        active--;
        final id = int.parse(path.split('/').last);
        return {
          'id': id,
          'name': 'Show $id',
          'title': 'Movie $id',
          'posterPath': '/$id.jpg',
          'mediaInfo': {'status': 3, 'jellyfinMediaId': 'other'},
        };
      };
      final recent = api.recentMedia();
      final requests = api.requests();
      await Future<void>.delayed(Duration.zero);
      expect(active, inInclusiveRange(1, 4));
      gate.complete();
      final library = await recent;
      final items = (await requests).results;
      expect(peak, lessThanOrEqualTo(4));
      expect(library.map((i) => i.tmdbId), [
        for (var i = 1; i <= 12; i++) i,
        17,
      ]);
      expect(library.first.status, SeerrStatus.available);
      expect(library.first.jellyfinMediaId, 'item-1');
      expect(library.last.title, 'Complete');
      expect(items.map((r) => r.media.title), ['Movie 1', 'Show 1', 'Movie 1']);
      expect(items[1].media.posterPath, '/1.jpg');
      expect(items.last.media.status, SeerrStatus.pending);
      expect(items.last.media.jellyfinMediaId, isNull);
      await api.requests();
      expect(client.calls.where((c) => c.$2 == '/movie/1'), hasLength(1));
      expect(client.calls.where((c) => c.$2 == '/tv/1'), hasLength(1));
      expect(
        client.calls.where((c) => c.$2.startsWith('/movie/')),
        hasLength(12),
      );
      expect((await api.detail(movie, 1)).status, SeerrStatus.processing);
    },
  );

  test(
    'a write separates pre-write details from the refreshed request state',
    () async {
      final before = Completer<_Json>();
      final after = Completer<_Json>();
      var reads = 0;
      client.read = (path, query) =>
          ++reads == 1 ? before.future : after.future;
      final old = api.detail(movie, 5);
      await api.approve(7);
      final refresh = api.detail(movie, 5);
      expect(reads, 2);
      before.complete({
        'id': 5,
        'mediaInfo': {'status': 2},
      });
      expect((await old).status, SeerrStatus.pending);
      final sameRefresh = api.detail(movie, 5);
      after.complete({
        'id': 5,
        'mediaInfo': {'status': 3},
      });
      expect((await refresh).status, SeerrStatus.processing);
      expect((await sameRefresh).status, SeerrStatus.processing);
      expect(reads, 2);
    },
  );

  test('failed artwork can retry and password prompts propagate', () async {
    var tries = 0;
    client.read = (path, query) {
      if (path == '/request') {
        return {
          'results': [_request(22, media: _library(8))],
        };
      }
      if (tries++ == 0) throw const SeerrException();
      if (tries == 2) throw const SeerrPasswordRequired();
      return {'id': 8, 'title': 'Recovered'};
    };
    expect((await api.requests()).results.single.id, 22);
    await expectLater(api.requests(), throwsA(isA<SeerrPasswordRequired>()));
    expect((await api.requests()).results.single.media.title, 'Recovered');
  });

  test(
    'ordinary user counts and request pages stay within the account',
    () async {
      client.replies['/auth/me'] = {'id': 7, 'permissions': 32};
      client.replies['/request'] = {
        'pageInfo': {'results': 11, 'pageSize': 1, 'pages': 11, 'page': 1},
        'results': [_request(8, media: _library(9))],
      };
      await api.me();
      expect(await api.pendingCount(), 11);
      expect(client.calls.last.$2, '/request');
      expect(client.params.last, {
        'take': 1,
        'skip': 0,
        'sort': 'added',
        'filter': 'pending',
        'requestedBy': 7,
      });
      client.replies['/request'] = {
        'pageInfo': {'results': 21, 'pageSize': 8, 'pages': 3, 'page': 2},
        'results': [
          _request(18),
          _request(17, owner: 42),
          _request(16, media: _library(5, type: 'person')),
          _request(15, media: _library(5, type: 'tv')),
        ],
      };
      final page = await api.requests(
        page: 2,
        take: 8,
        filter: 'pending',
        type: movie,
      );
      expect(page.results.single.id, 18);
      expect((page.page, page.totalPages, page.totalResults), (2, 3, 21));
      expect(client.params.last, {
        'filter': 'pending',
        'sort': 'added',
        'take': 8,
        'skip': 8,
        'mediaType': 'movie',
        'requestedBy': 7,
      });
    },
  );

  test(
    'viewers and managers use server-wide counts and request lists',
    () async {
      for (final bits in [2, 16, 16384]) {
        client.replies['/auth/me'] = {'id': 7, 'permissions': bits};
        client.replies['/request/count'] = {'pending': 8, 'total': 30};
        client.replies['/request'] = {
          'results': [_request(7, owner: 88)],
        };
        await api.me();
        expect(await api.pendingCount(), 8);
        expect((await api.requests()).results.single.requestedBy.id, 88);
        expect(client.params.last, {
          'sort': 'added',
          'filter': 'all',
          'take': 10,
          'skip': 0,
        });
      }
    },
  );

  test(
    'declined filter pages scoped batches without enriching skipped titles',
    () async {
      client.read = (path, query) {
        expect(path, '/request');
        expect(query['filter'], 'all');
        expect(query['mediaType'], 'movie');
        return {
          'pageInfo': {'pages': 2, 'results': 104},
          'results': query['skip'] == 0
              ? [
                  for (var i = 1; i < 100; i++) _request(i, media: _library(i)),
                  _request(100, status: 3),
                ]
              : [for (var i = 101; i <= 104; i++) _request(i, status: 3)],
        };
      };
      final first = await api.requests(
        take: 3,
        filter: 'declined',
        type: movie,
      );
      expect(first.results.map((r) => r.id), [100, 101, 102]);
      expect(first.totalPages, 2);
      final second = await api.requests(
        take: 3,
        page: 2,
        filter: 'declined',
        type: movie,
      );
      expect(second.results.map((r) => r.id), [103, 104]);
      expect(client.params.map((q) => q['skip']), [0, 100]);
    },
  );

  test(
    'declined totals include later batches and refresh on the current page',
    () async {
      var lastId = 104;
      client.read = (path, query) {
        final offset = query['skip'] as int;
        return {
          'pageInfo': {'pages': 2, 'results': lastId},
          'results': [
            for (var i = offset + 1; i <= offset + 100 && i <= lastId; i++)
              _request(i, status: i > 96 ? 3 : 2),
          ],
        };
      };
      Future<SeerrPageResult<SeerrRequest>> page(int n) =>
          api.requests(filter: 'declined', take: 3, page: n);
      final first = await Future.wait([page(1), page(1)]);
      expect(first.first.totalResults, 8);
      expect(first.last.totalPages, 3);
      expect((await page(2)).results.map((r) => r.id), [100, 101, 102]);
      expect(client.params.map((p) => p['skip']), [0, 100]);
      lastId = 102;
      expect((await page(2)).totalPages, 2);
      expect(client.params.map((p) => p['skip']), [0, 100, 0, 100]);
      await api.deleteRequest(102);
      lastId = 101;
      expect((await page(1)).totalResults, 5);
    },
  );

  test(
    'Radarr and Sonarr service lists and profiles preserve valid zero IDs',
    () async {
      const server = {
        'id': 0,
        'name': 'Main',
        'isDefault': true,
        'is4k': true,
        'activeProfileId': 10,
        'activeDirectory': '/films',
        'activeAnimeProfileId': 11,
        'activeAnimeDirectory': '/anime',
        'activeLanguageProfileId': 7,
        'activeTags': [12],
      };
      for (final (type, path) in [
        (movie, '/service/radarr'),
        (tv, '/service/sonarr'),
      ]) {
        client.replies[path] = [server];
        client.replies['$path/0'] = {
          'server': server,
          'profiles': [
            {'id': 10, 'name': 'High'},
          ],
          'languageProfiles': type == tv
              ? [
                  {'id': 7, 'name': 'English'},
                ]
              : null,
          'rootFolders': [
            {'path': '/films', 'freeSpace': 123456789000},
          ],
          'tags': [
            {'id': 12, 'label': 'Shared'},
          ],
        };
        final s = (await api.services(type)).single;
        expect(s.isDefault && s.is4k, isTrue);
        expect(s.activeAnimeProfileId, 11);
        expect(s.activeAnimeDirectory, '/anime');
        expect(s.activeTags, [12]);
        final options = await api.service(type, s.id);
        expect(options.server.id, 0);
        expect(options.profiles.single.name, 'High');
        expect(
          options.languageProfiles.map((p) => p.id),
          type == tv ? [7] : isEmpty,
        );
        expect(options.rootFolders.single.freeSpace, 123456789000);
        expect(options.tags.single.name, 'Shared');
      }
    },
  );

  const show = SeerrMedia(type: tv, tmdbId: 70, title: 'Test');
  const options = SeerrRequestOptions(
    serverId: 0,
    profileId: 4,
    languageProfileId: 5,
    rootFolder: '/tv',
    tags: [3, 6],
  );
  const pending = SeerrRequest(
    id: 8,
    media: show,
    status: SeerrStatus.pending,
    requestedBy: SeerrUser(id: 7),
    is4k: true,
    seasons: [2, 3],
    options: options,
  );

  test(
    'create, edit and moderation write the expected bodies and paths',
    () async {
      await api.createRequest(
        const SeerrMedia(type: movie, tmdbId: 6, title: 'Film'),
      );
      expect(client.params.last, {
        'mediaType': 'movie',
        'mediaId': 6,
        'is4k': false,
      });
      await api.createRequest(
        show,
        is4k: true,
        seasons: [3, 0, 3, 2],
        options: options,
      );
      expect(client.params.last, {
        'mediaType': 'tv',
        'mediaId': 70,
        'is4k': true,
        'seasons': [0, 2, 3],
        'serverId': 0,
        'profileId': 4,
        'languageProfileId': 5,
        'rootFolder': '/tv',
        'tags': [3, 6],
      });
      await api.editRequest(pending);
      expect(client.params.last, {
        'mediaType': 'tv',
        'is4k': true,
        'seasons': [2, 3],
        ...options.toJson(),
      });
      await api.editRequest(
        pending,
        seasons: [4],
        options: const SeerrRequestOptions(serverId: 1, tags: []),
      );
      expect(client.params.last, {
        'mediaType': 'tv',
        'is4k': true,
        'seasons': [4],
        'serverId': 1,
        'tags': [],
      });
      await api.approve(8);
      await api.decline(9);
      await api.retry(10);
      await api.deleteRequest(11);
      expect(client.calls, [
        ('POST', '/request'),
        ('POST', '/request'),
        ('PUT', '/request/8'),
        ('PUT', '/request/8'),
        ('POST', '/request/8/approve'),
        ('POST', '/request/9/decline'),
        ('POST', '/request/10/retry'),
        ('DELETE', '/request/11'),
      ]);
    },
  );

  test(
    'reject invalid writes and stop approval after a no-op update',
    () async {
      await expectLater(api.createRequest(show), throwsArgumentError);
      await expectLater(
        api.editRequest(pending, seasons: [-1]),
        throwsArgumentError,
      );
      await expectLater(
        api.editRequest(
          const SeerrRequest(
            id: 9,
            media: show,
            status: SeerrStatus.processing,
            requestedBy: SeerrUser(id: 7),
            seasons: [2],
          ),
        ),
        throwsArgumentError,
      );
      expect(client.calls, isEmpty);
      client.replies['/request/8'] = {
        'message': 'No seasons available to request',
      };
      await expectLater(
        api.editRequest(pending).then((_) => api.approve(8)),
        throwsFormatException,
      );
      expect(client.calls.single, ('PUT', '/request/8'));
    },
  );
}
