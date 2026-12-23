import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/features/seerr/seerr_models.dart';

void main() {
  group('Seerr permissions', () {
    test('standard, 4K and automatic approval flags are independent', () {
      for (final (bits, request, approve) in [
        (0, '0000', '0000'),
        (-1, '0000', '0000'),
        (2, '1111', '1111'),
        (16, '0000', '1111'),
        (32, '1100', '0000'),
        (262144, '1000', '0000'),
        (524288, '0100', '0000'),
        (1024, '0011', '0000'),
        (2048, '0010', '0000'),
        (4096, '0001', '0000'),
        (128, '0000', '1100'),
        (256, '0000', '1000'),
        (512, '0000', '0100'),
        (32768, '0000', '0011'),
        (65536, '0000', '0010'),
        (131072, '0000', '0001'),
        (262144 | 4096 | 256 | 8192, '1001', '1000'),
      ]) {
        final permissions = SeerrPermissions(bits);
        var i = 0;
        for (final is4k in [false, true]) {
          for (final type in [SeerrType.movie, SeerrType.tv]) {
            final reason = 'bits=$bits, $type, is4k=$is4k';
            expect(
              permissions.canRequest(type, is4k: is4k),
              request[i] == '1',
              reason: reason,
            );
            expect(
              permissions.autoApprove(type, is4k: is4k),
              approve[i] == '1',
              reason: reason,
            );
            i++;
          }
        }
      }
    });

    test('only managers and admins have request management', () {
      for (final bits in [0, 2, 4, 8, 16, 32, 8192, 16384, 67108864]) {
        final p = SeerrPermissions(bits);
        expect(p.admin, bits == 2);
        expect(p.manageRequests, [2, 16].contains(bits));
        expect(p.viewRequests, [2, 16, 16384].contains(bits));
        expect(p.advanced, [2, 16, 8192].contains(bits));
        expect(p.viewRecent, [2, 67108864].contains(bits));
      }
    });
  });

  test('public settings and user preferences tolerate missing fields', () {
    final settings = SeerrSettings.fromJson({
      'cacheImages': true,
      'movie4kEnabled': true,
      'enableSpecialEpisodes': true,
      'partialRequestsEnabled': false,
      'mediaServerType': 3,
      'discoverRegion': 'US',
    });
    expect(settings.cacheImages, isTrue);
    expect(settings.supports4k(SeerrType.movie), isTrue);
    expect(settings.supports4k(SeerrType.tv), isFalse);
    expect(settings.enableSpecialEpisodes, isTrue);
    expect(settings.partialRequestsEnabled, isFalse);
    expect(settings.mediaServerType, 3);
    expect(settings.discoverRegion, 'US');
    final user = SeerrUser.fromJson({
      'id': 22,
      'displayName': '  ',
      'jellyfinUsername': 'Olivia',
      'avatar': '/avatarproxy/22',
      'permissions': 16384,
      'settings': {
        'locale': 'zh-CN',
        'discoverRegion': 'all',
        'originalLanguage': 'zh',
      },
    });
    expect(user.id, 22);
    expect(user.displayName, 'Olivia');
    expect(user.avatar, '/avatarproxy/22');
    expect(user.permissions.viewRequests, isTrue);
    expect(user.locale, 'zh-CN');
    expect(user.discoverRegion, 'all');
    expect(user.originalLanguage, 'zh');
    expect(SeerrUser.fromJson({}).permissions.admin, isFalse);
  });

  test('TMDB and Seerr pages keep server totals after filtering', () {
    final discovery = SeerrPageResult<int>.fromJson(
      {'page': 4, 'totalPages': 617, 'totalResults': 12333},
      results: [8, 9],
    );
    expect(discovery.page, 4);
    expect(discovery.totalPages, 500);
    expect(discovery.totalResults, 12333);
    final requests = SeerrPageResult<int>.fromJson(
      {
        'pageInfo': {'page': 2, 'pages': 820, 'results': 8194, 'pageSize': 10},
      },
      results: [4],
    );
    expect(requests.page, 2);
    expect(requests.totalPages, 820);
    expect(requests.totalResults, 8194);
    final missing = SeerrPageResult<int>.fromJson(
      {
        'pageInfo': {'results': 13},
      },
      results: [],
      page: 3,
      take: 6,
    );
    expect(missing.page, 3);
    expect(missing.totalPages, 3);
    final empty = SeerrPageResult<int>.fromJson({
      'pageInfo': {'page': 0, 'pages': 0, 'results': 0},
    }, results: []);
    expect((empty.page, empty.totalPages, empty.totalResults), (1, 1, 0));
  });

  test('request status codes are distinct from media status codes', () {
    expect(
      [for (var i = 0; i < 8; i++) SeerrStatus.media(i)],
      [
        SeerrStatus.unknown,
        SeerrStatus.unknown,
        SeerrStatus.pending,
        SeerrStatus.processing,
        SeerrStatus.partial,
        SeerrStatus.available,
        SeerrStatus.unknown,
        SeerrStatus.unknown,
      ],
    );
    expect(
      [for (var i = 0; i < 7; i++) SeerrStatus.request(i)],
      [
        SeerrStatus.unknown,
        SeerrStatus.pending,
        SeerrStatus.processing,
        SeerrStatus.declined,
        SeerrStatus.failed,
        SeerrStatus.available,
        SeerrStatus.unknown,
      ],
    );
    expect(SeerrStatus.values.where((v) => v.canWatch), [
      SeerrStatus.partial,
      SeerrStatus.available,
    ]);
    expect(SeerrStatus.values.where((v) => v.canRequest), [
      SeerrStatus.unknown,
      SeerrStatus.declined,
    ]);
  });

  test('movie details use TMDB identity and independent library editions', () {
    final media = SeerrMedia.fromJson({
      'id': 284,
      'title': '  ',
      'originalTitle': 'Cinema',
      'releaseDate': '2024-01-06',
      'voteAverage': 7,
      'overview': 'A film',
      'status': 'Released',
      'runtime': 132,
      'posterPath': '/p.jpg',
      'backdropPath': '/b.jpg',
      'genres': [
        {'id': 18, 'name': 'Drama'},
        null,
        {'id': 99},
      ],
      'mediaInfo': {
        'id': 705,
        'tmdbId': 284,
        'status': 2,
        'status4k': 5,
        'jellyfinMediaId': '123',
        'jellyfinMediaId4k': 456,
      },
    }, type: SeerrType.movie);
    expect(media.tmdbId, 284);
    expect(media.title, 'Cinema');
    expect(media.year, '2024');
    expect(media.overview, 'A film');
    expect(media.rating, 7.0);
    expect(media.runtime, 132);
    expect(media.posterPath, '/p.jpg');
    expect(media.backdropPath, '/b.jpg');
    expect(media.genres.single.name, 'Drama');
    expect(media.statusFor(false), SeerrStatus.pending);
    expect(media.statusFor(true), SeerrStatus.available);
    expect(media.canWatch, isTrue);
    expect(media.jellyfinMediaId, '123');
    expect(media.jellyfinMediaId4k, '456');
    final sparse = SeerrMedia.fromJson({
      'mediaType': 'movie',
      'id': 1,
      'voteAverage': 0,
    });
    expect(sparse.year, isEmpty);
    expect(sparse.rating, isNull);
    expect(sparse.canWatch, isFalse);
    expect(
      () => SeerrMedia.fromJson({'id': 1, 'mediaType': 'person'}),
      throwsFormatException,
    );
  });

  test('series joins library seasons and active requests per edition', () {
    final show = SeerrMedia.fromJson({
      'id': 90,
      'name': '生活',
      'originalName': 'Life',
      'type': 'Scripted',
      'firstAirDate': '2015-06-23',
      'lastAirDate': '2022-02-14',
      'episodeRunTime': [44],
      'keywords': [
        {'id': 210024},
      ],
      'seasons': [
        for (final n in [0, 1, 2, 3, 4, 5])
          {'seasonNumber': n, 'episodeCount': 8, 'airDate': '2016-01-18'},
        {'id': 1},
      ],
      'mediaInfo': {
        'status': 4,
        'status4k': 3,
        'seasons': [
          {'seasonNumber': 2, 'status': 1, 'status4k': 4},
          {'seasonNumber': 1, 'status': 5, 'status4k': 1},
        ],
        'requests': [
          {
            'status': 1,
            'is4k': false,
            'seasons': [
              {'seasonNumber': 1},
              {'seasonNumber': 2},
            ],
          },
          {
            'status': 2,
            'is4k': true,
            'seasons': [
              {'seasonNumber': 0, 'status': 1},
              {'seasonNumber': 1},
              {'seasonNumber': 3},
              {'seasonNumber': 5, 'status': 5},
            ],
          },
          {
            'status': 3,
            'is4k': false,
            'seasons': [
              {'seasonNumber': 2},
              {'seasonNumber': 3},
            ],
          },
          {
            'status': 4,
            'is4k': true,
            'seasons': [
              {'seasonNumber': 4, 'status': 2},
            ],
          },
          {
            'status': 5,
            'is4k': true,
            'seasons': [
              {'seasonNumber': 5},
            ],
          },
        ],
      },
    }, type: SeerrType.tv);
    expect(show.title, '生活');
    expect(show.originalTitle, 'Life');
    expect(show.year, '2015');
    expect(show.endYear, '2022');
    expect(show.runtime, 44);
    expect(show.isAnime, isTrue);
    expect(show.canWatch, isTrue);
    expect(show.seasons.first.seasonNumber, 0);
    expect(show.seasons[1].episodeCount, 8);
    expect(show.seasons[1].year, '2016');
    expect(show.seasons.map((s) => s.statusFor(false)), [
      SeerrStatus.unknown,
      SeerrStatus.available,
      SeerrStatus.pending,
      SeerrStatus.declined,
      SeerrStatus.unknown,
      SeerrStatus.unknown,
    ]);
    expect(show.seasons.map((s) => s.statusFor(true)), [
      SeerrStatus.pending,
      SeerrStatus.processing,
      SeerrStatus.partial,
      SeerrStatus.processing,
      SeerrStatus.failed,
      SeerrStatus.unknown,
    ]);
  });

  test(
    'request options distinguish service zero and cleared tags from defaults',
    () {
      final request = SeerrRequest.fromJson({
        'id': 80,
        'type': 'tv',
        'status': 2,
        'is4k': true,
        'media': {'id': 999, 'tmdbId': 123, 'status': 5, 'status4k': 3},
        'requestedBy': {'id': 9, 'displayName': 'Rita'},
        'seasons': [
          {'seasonNumber': 5},
          {'seasonNumber': 0},
          {'seasonNumber': 5},
        ],
        'serverId': 0,
        'profileId': 1,
        'rootFolder': '/tv',
        'languageProfileId': 22,
        'tags': [],
      });
      expect(request.status, SeerrStatus.processing);
      expect(request.is4k, isTrue);
      expect(request.media.tmdbId, 123);
      expect(request.media.type, SeerrType.tv);
      expect(request.requestedBy.displayName, 'Rita');
      expect(request.seasons, [0, 5]);
      expect(request.options.toJson(), {
        'serverId': 0,
        'profileId': 1,
        'rootFolder': '/tv',
        'languageProfileId': 22,
        'tags': [],
      });
      expect(SeerrRequestOptions.fromJson({'tags': null}).toJson(), isEmpty);
      expect(
        () => SeerrRequest.fromJson({
          'id': 1,
          'type': 'tv',
          'media': {'id': 2},
        }),
        throwsFormatException,
      );
    },
  );
}
