import 'package:flutter_test/flutter_test.dart';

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
}
