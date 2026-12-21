import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';

import 'support/fake_emby.dart';

void main() {
  test('getItems maps all supported filters to Emby query parameters',
      () async {
    final adapter = StubHttpAdapter((_) => emptyItems());
    final client = stubClient(adapter);

    await client.getItems(
      parentId: 'library-1',
      includeItemTypes: const ['Movie', 'Series'],
      recursive: true,
      startIndex: 20,
      limit: 40,
      sortBy: 'DateCreated',
      sortOrder: 'Descending',
      searchTerm: 'seal',
      filters: const ['IsNotFolder'],
      genres: const ['Drama', 'Action'],
      tags: const ['4K', 'HDR'],
      years: const [2025, 2026],
      officialRatings: const ['PG-13', 'TV-MA'],
      studioIds: const ['studio-a', 'studio-b'],
      isFavorite: true,
      isPlayed: false,
    );

    final query = adapter.requests.single.queryParameters;
    expect(query['ParentId'], 'library-1');
    expect(query['IncludeItemTypes'], 'Movie,Series');
    expect(query['Recursive'], 'true');
    expect(query['StartIndex'], 20);
    expect(query['Limit'], 40);
    expect(query['SortBy'], 'DateCreated');
    expect(query['SortOrder'], 'Descending');
    expect(query['SearchTerm'], 'seal');
    expect(query['Filters'], 'IsNotFolder');
    expect(query['Genres'], 'Drama|Action');
    expect(query['Tags'], '4K|HDR');
    expect(query['Years'], '2025,2026');
    expect(query['OfficialRatings'], 'PG-13|TV-MA');
    expect(query['StudioIds'], 'studio-a|studio-b');
    expect(query['IsFavorite'], 'true');
    expect(query['IsPlayed'], 'false');
  });

  test('episode queries omit chapter payloads', () async {
    final adapter = StubHttpAdapter((_) => emptyItems());
    await stubClient(adapter).getEpisodes('series');
    expect(
      adapter.requests.single.queryParameters['Fields'],
      'Overview,PrimaryImageAspectRatio,RunTimeTicks,IndexNumber,CommunityRating,ParentLogoItemId,ParentLogoImageTag',
    );
  });

  test('library filter metadata is scoped and normalizes missing ids',
      () async {
    final adapter = StubHttpAdapter((request) {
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
      return {
        'Items': [
          {'Name': 'PG-13'},
        ],
        'TotalRecordCount': 1,
      };
    });
    final client = stubClient(adapter);

    final years = await client.getYears(
      parentId: 'library-1',
      includeItemTypes: const ['Movie'],
    );
    final studios = await client.getStudios(
      parentId: 'library-1',
      includeItemTypes: const ['Movie'],
    );
    final ratings = await client.getOfficialRatings(
      parentId: 'library-1',
      includeItemTypes: const ['Movie'],
    );

    for (final request in adapter.requests) {
      expect(request.queryParameters['ParentId'], 'library-1');
      expect(request.queryParameters['IncludeItemTypes'], 'Movie');
      expect(request.queryParameters['Recursive'], 'true');
    }
    expect(years.single.id, '2026');
    expect(studios.single.id, 'studio-1');
    expect(ratings.single.id, 'PG-13');
    expect(ratings.single.name, 'PG-13');
  });

  test('home poster queries request and parse community ratings', () async {
    final adapter = StubHttpAdapter((request) {
      final item = {
        'Id': 'movie-1',
        'Name': 'Movie One',
        'Type': 'Movie',
        'CommunityRating': 8.36,
      };
      if (request.path.endsWith('/Items/Latest')) return [item];
      return {
        'Items': [item],
        'TotalRecordCount': 1,
      };
    });
    final client = stubClient(adapter);

    final resume = await client.getResumeItems();
    final latest = await client.getLatestItems(parentId: 'library-1');

    expect(resume.items.single.communityRating, 8.36);
    expect(latest.single.communityRating, 8.36);
    for (final request in adapter.requests) {
      expect(
        request.queryParameters['Fields'].toString().split(','),
        contains('CommunityRating'),
      );
    }
  });

  test('image URLs never contain the access token', () {
    final adapter = StubHttpAdapter((_) => emptyItems());
    final client = stubClient(adapter, token: 'super-secret');
    final url = client.imageUrl('item', 'Primary', tag: 'tag-1');
    expect(url, isNot(contains('super-secret')));
    expect(url, isNot(contains('api_key')));
    expect(client.imageHeaders['X-Emby-Token'], 'super-secret');
  });

  test('studio ids and last played date survive a cache round trip', () {
    final item = BaseItem.fromJson({
      'Id': 'movie',
      'Name': 'Movie',
      'Studios': [
        {'Name': 'Acme', 'Id': 'studio-1'},
        {'Name': 'NoId'},
        {'Id': 'nameless'},
      ],
      'UserData': {'LastPlayedDate': '2026-09-10T12:00:00.0000000Z'},
    });
    expect(item.studios, ['Acme', 'NoId']);
    expect(item.studioIds, ['studio-1', '']);
    expect(item.userData!.lastPlayedDate, DateTime.utc(2026, 9, 10, 12));

    final copy = BaseItem.fromJson(item.toJson());
    expect(copy.studios, item.studios);
    expect(copy.studioIds, item.studioIds);
    expect(copy.userData!.lastPlayedDate, item.userData!.lastPlayedDate);
  });

  test('hideFromResume and setPlaybackPosition hit the Emby write endpoints',
      () async {
    final adapter = StubHttpAdapter((_) => <String, Object?>{});
    final client = stubClient(adapter);

    await client.hideFromResume('item-1');
    await client.setPlaybackPosition('item-1', positionTicks: 1234);

    final hide = adapter.requests[0];
    expect(hide.method, 'POST');
    expect(hide.path, endsWith('/Users/user-1/Items/item-1/HideFromResume'));
    expect(hide.queryParameters['Hide'], 'true');

    final stop = adapter.requests[1];
    expect(stop.path, endsWith('/Sessions/Playing/Stopped'));
    expect((stop.data as Map)['ItemId'], 'item-1');
    expect((stop.data as Map)['MediaSourceId'], 'item-1');
    expect((stop.data as Map)['PositionTicks'], 1234);
  });
}
