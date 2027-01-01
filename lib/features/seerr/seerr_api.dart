import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'seerr_client.dart';
import 'seerr_models.dart';

typedef _Json = Map<String, dynamic>;
typedef _MediaKey = (SeerrType, int, String);

_Json _object(Object? value) {
  if (value is! _Json) throw const FormatException();
  return value;
}

Iterable<_Json> _list(Object? value) {
  if (value is! List) throw const FormatException();
  return value.whereType<_Json>();
}

/// One instance per signed-in server account. All calls go through its client.
class SeerrApi {
  SeerrApi(this._client, {required this._language});

  final SeerrClient _client;
  final String _language;
  SeerrUser? _user;
  SeerrSettings? _settings;

  String get _locale => (_user?.locale ?? _language).replaceAll('_', '-');

  Future<_Json> _get(String path, {_Json? query}) async =>
      _object(await _client.get(path, query: query));

  Future<SeerrSettings> settings() async =>
      _settings = SeerrSettings.fromJson(await _get('/settings/public'));

  Future<SeerrUser> me() async {
    final user = SeerrUser.fromJson(await _get('/auth/me'));
    if (user.id <= 0) throw const FormatException();
    _user = user;
    return user;
  }

  Future<List<SeerrGenre>> genres(SeerrType type) async {
    final data = await _client.get(
      '/genres/${type.name}',
      query: {'language': _locale},
    );
    if (data is! List) throw const FormatException();
    return SeerrGenre.parseList(data);
  }

  Future<SeerrPageResult<SeerrMedia>> _catalogue(
    String path, {
    int page = 1,
    SeerrType? type,
    _Json? query,
  }) async {
    // TMDB may report thousands of pages but only accepts the first 500.
    page = page.clamp(1, 500);
    final data = await _get(path, query: {'page': page, ...?query});
    final items = <SeerrMedia>[];
    for (final row in _list(data['results'])) {
      final kind = SeerrType.parse(row['mediaType'] ?? type?.name);
      if (kind == null || (type != null && kind != type)) continue;
      if ((int.tryParse('${row['id']}') ?? 0) <= 0) continue;
      items.add(SeerrMedia.fromJson(row, type: kind));
    }
    return SeerrPageResult.fromJson(data, results: items, page: page);
  }

  Future<SeerrPageResult<SeerrMedia>> browse(
    SeerrType type, {
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genre,
    bool upcoming = false,
  }) {
    final movie = type == SeerrType.movie;
    final path = movie ? '/discover/movies' : '/discover/tv';
    // The dedicated upcoming routes only accept page and display language.
    if (upcoming && genre == null && sortBy == 'popularity.desc') {
      return _catalogue(
        '$path/upcoming',
        type: type,
        page: page,
        query: {'language': _locale},
      );
    }
    // On the regular discovery routes Seerr localizes with req.locale, and
    // treats 'language' as the original-language filter for the entire list.
    final language = _user?.originalLanguage ?? _settings?.originalLanguage;
    final region =
        _user?.streamingRegion ??
        _user?.discoverRegion ??
        _settings?.streamingRegion ??
        _settings?.discoverRegion;
    return _catalogue(
      path,
      type: type,
      page: page,
      query: {
        'sortBy': sortBy,
        'genre': ?genre,
        'language': ?language,
        if (region != null && region != 'all') 'watchRegion': region,
        if (upcoming)
          (movie ? 'primaryReleaseDateGte' : 'firstAirDateGte'): DateTime.now()
              .toIso8601String()
              .split('T')
              .first,
      },
    );
  }

  Future<List<SeerrMedia>> trending() async => (await _catalogue(
    '/discover/trending',
    query: {'language': _locale},
  )).results;

  Future<SeerrPageResult<SeerrMedia>> search(
    String query, {
    int page = 1,
  }) async {
    final term = query.trim();
    if (term.isEmpty) return const SeerrPageResult(results: []);
    return _catalogue(
      '/search',
      page: page,
      query: {'query': term, 'language': _locale},
    );
  }

  Future<List<SeerrMedia>> recommendations(SeerrType type, int tmdbId) async =>
      (await _catalogue(
        '/${type.name}/$tmdbId/recommendations',
        type: type,
        query: {'language': _locale},
      )).results;

  Future<List<SeerrMedia>> similar(SeerrType type, int tmdbId) async =>
      (await _catalogue(
        '/${type.name}/$tmdbId/similar',
        type: type,
        query: {'language': _locale},
      )).results;

  Future<SeerrSeason> season(int tmdbId, int seasonNumber) async {
    final data = await _get(
      '/tv/$tmdbId/season/$seasonNumber',
      query: {'language': _locale},
    );
    return SeerrSeason.fromJson(data);
  }

  // Recent additions and requests can load in parallel and reference the same
  // movie or show many times. Share both the queue and the in-flight lookup.
  final _loading = <_MediaKey, Future<_Json>>{};
  final _waiting = Queue<Completer<void>>();
  int _active = 0;
  final _summaries = <_MediaKey, _Json>{};

  Future<_Json> _detail(_MediaKey key) async {
    final pending = _loading[key];
    if (pending != null) return pending;
    final request = _loading[key] = _fetchDetail(key);
    try {
      return await request;
    } finally {
      if (identical(_loading[key], request)) _loading.remove(key);
    }
  }

  Future<_Json> _fetchDetail(_MediaKey key) async {
    if (_active < 4) {
      _active++;
    } else {
      final ready = Completer<void>();
      _waiting.add(ready);
      await ready.future;
    }
    try {
      final (type, id, locale) = key;
      final data = await _get('/${type.name}/$id', query: {'language': locale});
      if (data['id'] != id) throw const FormatException();
      // Cache only display metadata. Library state and request permissions
      // must be refreshed after a mutation, including one on another device.
      _summaries[key] = {
        for (final field in const [
          'title',
          'originalTitle',
          'name',
          'originalName',
          'releaseDate',
          'firstAirDate',
          'lastAirDate',
          'voteAverage',
          'posterPath',
          'backdropPath',
          'overview',
          'genres',
          'runtime',
          'episodeRunTime',
          'keywords',
          'seasons',
        ])
          field: ?data[field],
      };
      if (_summaries.length > 64) _summaries.remove(_summaries.keys.first);
      return data;
    } finally {
      if (_waiting.isEmpty) {
        _active--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }

  Future<SeerrMedia> detail(SeerrType type, int tmdbId) async =>
      SeerrMedia.fromJson(
        await _detail((type, tmdbId, _locale)),
        type: type,
        discoverRegion: _user?.discoverRegion ?? _settings?.discoverRegion,
        streamingRegion: _user?.streamingRegion ?? _settings?.streamingRegion,
      );

  Future<SeerrMedia?> _libraryMedia(_Json row, {SeerrType? type}) async {
    final kind = SeerrType.parse(row['mediaType'] ?? type?.name);
    final id = int.tryParse('${row['tmdbId']}');
    if (kind == null ||
        id == null ||
        id < 1 ||
        (type != null && kind != type)) {
      return null;
    }
    final media = SeerrMedia.fromJson(row, type: kind, library: row);
    if (media.title.isNotEmpty && media.posterPath != null) return media;
    final key = (kind, id, _locale);
    try {
      final metadata = _summaries[key] ?? await _detail(key);
      return SeerrMedia.fromJson(metadata, type: kind, library: row);
    } on SeerrPasswordRequired {
      rethrow;
    } on Exception {
      // A removed TMDB entry must not hide other titles or break approvals.
      return media;
    }
  }

  Future<List<SeerrMedia>> recentMedia() async {
    final data = await _get(
      '/media',
      query: {'filter': 'allavailable', 'sort': 'mediaAdded', 'take': 20},
    );
    final items = await Future.wait(_list(data['results']).map(_libraryMedia));
    return items.whereType<SeerrMedia>().toList();
  }

  Future<int> pendingCount() async {
    // /request/count always counts the whole server, even for ordinary users.
    final user = _user ?? await me();
    if (!user.permissions.viewRequests) {
      return (await _requestPage(1, 1, 'pending', null)).totalResults;
    }
    final counts = await _get('/request/count');
    return math.max(0, int.tryParse('${counts['pending']}') ?? 0);
  }

  int? get _requestedBy =>
      _user?.permissions.viewRequests == false ? _user?.id : null;

  Future<SeerrPageResult<_Json>> _requestPage(
    int page,
    int take,
    String filter,
    SeerrType? type,
  ) async {
    final owner = _requestedBy;
    final data = await _get(
      '/request',
      query: {
        'filter': filter,
        'sort': 'added',
        'mediaType': ?type?.name,
        'take': take,
        'skip': (page - 1) * take,
        'requestedBy': ?owner,
      },
    );
    final rows = <_Json>[];
    for (final row in _list(data['results'])) {
      final requester = row['requestedBy'];
      if (owner != null && (requester is! _Json || requester['id'] != owner)) {
        continue;
      }
      final media = row['media'];
      if (media is! _Json || (int.tryParse('${row['id']}') ?? 0) <= 0) {
        continue;
      }
      final kind = SeerrType.parse(row['type'] ?? media['mediaType']);
      if (kind == null || (type != null && type != kind)) continue;
      if (media['mediaType'] != null && media['mediaType'] != kind.name) {
        continue;
      }
      if ((int.tryParse('${media['tmdbId']}') ?? 0) <= 0) continue;
      rows.add(row);
    }
    return SeerrPageResult.fromJson(
      data,
      results: rows,
      page: page,
      take: take,
    );
  }

  // ponytail: exact scoped totals need one pass until Seerr supports
  // filter=declined. Reuse that snapshot for paging, reload on refresh.
  ({int? owner, SeerrType? type, int? page, Future<List<_Json>> rows})?
  _declined;

  Future<List<_Json>> _declinedRows(SeerrType? type) async {
    final rows = <_Json>[];
    var pages = 1;
    for (var batch = 1; batch <= pages; batch++) {
      final result = await _requestPage(batch, 100, 'all', type);
      if (batch == 1) pages = result.totalPages;
      rows.addAll(
        result.results.where(
          (row) => SeerrStatus.request(row['status']) == SeerrStatus.declined,
        ),
      );
    }
    return rows;
  }

  Future<SeerrPageResult<_Json>> _declinedPage(
    int page,
    int take,
    SeerrType? type,
  ) async {
    final owner = _requestedBy;
    final previous = _declined;
    if (previous == null ||
        previous.page == page ||
        previous.owner != owner ||
        previous.type != type) {
      _declined = (
        owner: owner,
        type: type,
        page: null,
        rows: _declinedRows(type),
      );
    }
    final rows = _declined!.rows;
    final List<_Json> matches;
    try {
      matches = await rows;
    } catch (_) {
      if (identical(_declined?.rows, rows)) _declined = null;
      rethrow;
    }
    if (identical(_declined?.rows, rows)) {
      _declined = (owner: owner, type: type, page: page, rows: rows);
    }
    return SeerrPageResult(
      results: matches.skip((page - 1) * take).take(take).toList(),
      page: page,
      totalPages: math.max(1, (matches.length / take).ceil()),
      totalResults: matches.length,
    );
  }

  Future<SeerrPageResult<SeerrRequest>> requests({
    int page = 1,
    int take = 10,
    String filter = 'all',
    SeerrType? type,
  }) async {
    page = math.max(1, page);
    take = math.max(1, take);
    if (filter != 'declined') _declined = null;
    final data = filter == 'declined'
        ? await _declinedPage(page, take, type)
        : await _requestPage(page, take, filter, type);
    final items = await Future.wait(
      data.results.map((row) async {
        final media = await _libraryMedia(
          _object(row['media']),
          type: SeerrType.parse(row['type']),
        );
        return media == null ? null : SeerrRequest.fromJson(row, media: media);
      }),
    );
    return SeerrPageResult(
      results: items.whereType<SeerrRequest>().toList(),
      page: data.page,
      totalPages: data.totalPages,
      totalResults: data.totalResults,
    );
  }

  String _service(SeerrType type) =>
      type == SeerrType.movie ? '/service/radarr' : '/service/sonarr';

  Future<List<SeerrService>> services(SeerrType type) async => _list(
    await _client.get(_service(type)),
  ).map(SeerrService.fromJson).toList();

  Future<SeerrServiceDetails> service(SeerrType type, int serverId) async =>
      SeerrServiceDetails.fromJson(await _get('${_service(type)}/$serverId'));

  _Json _requestData(
    SeerrType type,
    bool is4k,
    List<int> seasons,
    SeerrRequestOptions? options,
  ) {
    if (type == SeerrType.tv &&
        (seasons.isEmpty || seasons.any((n) => n < 0))) {
      throw ArgumentError.value(seasons);
    }
    return {
      'mediaType': type.name,
      'is4k': is4k,
      if (type == SeerrType.tv) 'seasons': seasons.toSet().toList()..sort(),
      ...?options?.toJson(),
    };
  }

  Future<void> _write(Future<Object?> operation) async {
    final result = await operation;
    // No eligible seasons returns 202 with a message, without saving. A caller
    // doing “save and approve” must stop before approving the old request.
    if (result is _Json && result['message'] != null && result['id'] == null) {
      throw const FormatException();
    }
    // A refresh after a write needs a new snapshot even while a list still
    // has a pre-write detail request in flight.
    _loading.clear();
    _declined = null;
  }

  Future<void> createRequest(
    SeerrMedia media, {
    bool is4k = false,
    List<int> seasons = const [],
    SeerrRequestOptions? options,
  }) async {
    await _write(
      _client.post(
        '/request',
        data: {
          'mediaId': media.tmdbId,
          ..._requestData(media.type, is4k, seasons, options),
        },
      ),
    );
  }

  Future<void> editRequest(
    SeerrRequest request, {
    List<int>? seasons,
    SeerrRequestOptions? options,
  }) async {
    if (request.status != SeerrStatus.pending) {
      throw ArgumentError.value(request.id);
    }
    await _write(
      _client.put(
        '/request/${request.id}',
        data: _requestData(
          request.media.type,
          request.is4k,
          seasons ?? request.seasons,
          options ?? request.options,
        ),
      ),
    );
  }

  Future<void> approve(int requestId) =>
      _write(_client.post('/request/$requestId/approve'));
  Future<void> decline(int requestId) =>
      _write(_client.post('/request/$requestId/decline'));
  Future<void> retry(int requestId) =>
      _write(_client.post('/request/$requestId/retry'));
  Future<void> deleteRequest(int requestId) =>
      _write(_client.delete('/request/$requestId'));
}
