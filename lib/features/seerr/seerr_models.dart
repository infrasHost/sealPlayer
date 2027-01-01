import 'dart:math' as math;

import 'seerr_permissions.dart';

export 'seerr_permissions.dart';

typedef _Json = Map<String, dynamic>;

_Json _object(Object? value) => value is _Json ? value : const {};

Iterable<_Json> _objects(Object? value) =>
    value is List ? value.whereType<_Json>() : const [];

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

int? _int(Object? value) => switch (value) {
  int n => n,
  num n when n.isFinite && n.truncate() == n => n.toInt(),
  String s => int.tryParse(s),
  _ => null,
};

List<int> _ids(Object? value) => value is List
    ? value.map(_int).whereType<int>().where((id) => id >= 0).toList()
    : const [];

String? _displayText(Object? value) {
  final text = _text(value);
  return text?.toLowerCase() == 'null' ? null : text;
}

int? _positive(Object? value) {
  final number = _int(value);
  return number != null && number > 0 ? number : null;
}

// Keep year-only catalogue entries. DateTime.tryParse normalizes invalid days
// into the next month, so require a round trip before displaying a date.
({String year, String date}) _date(Object? value) {
  final text = _displayText(value) ?? '';
  if (text.length == 4 && RegExp(r'^[1-9]\d{3}$').hasMatch(text)) {
    return (year: text, date: '');
  }
  if (text.length == 10) {
    final date = DateTime.tryParse('${text}T00:00:00Z');
    if (date != null &&
        date.year > 0 &&
        date.toIso8601String().startsWith(text)) {
      return (year: text.substring(0, 4), date: text);
    }
  }
  return (year: '', date: '');
}

List<String> _names(Object? list) => {
  for (final row in _objects(list))
    if (_displayText(row['name']) case final String name) name,
}.toList();

class SeerrSettings {
  const SeerrSettings({
    this.cacheImages = false,
    this.movie4kEnabled = false,
    this.series4kEnabled = false,
    this.enableSpecialEpisodes = false,
    this.partialRequestsEnabled = true,
    this.mediaServerType,
    this.discoverRegion,
    this.streamingRegion,
    this.originalLanguage,
  });

  final bool cacheImages, movie4kEnabled, series4kEnabled;
  final bool enableSpecialEpisodes, partialRequestsEnabled;
  final int? mediaServerType;
  final String? discoverRegion, streamingRegion, originalLanguage;

  bool supports4k(SeerrType type) =>
      type == SeerrType.movie ? movie4kEnabled : series4kEnabled;

  factory SeerrSettings.fromJson(Map<String, dynamic> json) => SeerrSettings(
    cacheImages: json['cacheImages'] == true,
    movie4kEnabled: json['movie4kEnabled'] == true,
    series4kEnabled: json['series4kEnabled'] == true,
    enableSpecialEpisodes: json['enableSpecialEpisodes'] == true,
    partialRequestsEnabled: json['partialRequestsEnabled'] != false,
    mediaServerType: _int(json['mediaServerType']),
    discoverRegion: _text(json['discoverRegion']),
    streamingRegion: _text(json['streamingRegion']),
    originalLanguage: _text(json['originalLanguage']),
  );
}

class SeerrUser {
  const SeerrUser({
    required this.id,
    this.displayName = '',
    this.avatar,
    this.permissions = const SeerrPermissions(0),
    this.locale,
    this.discoverRegion,
    this.streamingRegion,
    this.originalLanguage,
  });

  final int id;
  final String displayName;
  final String? avatar,
      locale,
      discoverRegion,
      streamingRegion,
      originalLanguage;
  final SeerrPermissions permissions;

  factory SeerrUser.fromJson(Map<String, dynamic> json) {
    final settings = _object(json['settings']);
    return SeerrUser(
      id: _int(json['id']) ?? 0,
      displayName:
          _text(json['displayName']) ??
          _text(json['username']) ??
          _text(json['jellyfinUsername']) ??
          '',
      avatar: _text(json['avatar']),
      permissions: SeerrPermissions(_int(json['permissions']) ?? 0),
      locale: _text(settings['locale']),
      discoverRegion: _text(settings['discoverRegion']),
      streamingRegion: _text(settings['streamingRegion']),
      originalLanguage: _text(settings['originalLanguage']),
    );
  }
}

class SeerrPageResult<T> {
  const SeerrPageResult({
    required this.results,
    this.page = 1,
    this.totalPages = 1,
    this.totalResults = 0,
  });

  final List<T> results;
  final int page, totalPages, totalResults;

  /// Discovery uses TMDB pagination. Seerr's own lists use pageInfo and offsets.
  factory SeerrPageResult.fromJson(
    Map<String, dynamic> json, {
    required List<T> results,
    int page = 1,
    int? take,
  }) {
    final info = _object(json['pageInfo']);
    final total =
        _int(info['results'] ?? json['totalResults']) ?? results.length;
    final size = _int(info['pageSize']) ?? take ?? 20;
    final pages =
        _int(info['pages'] ?? json['totalPages']) ??
        (size > 0 ? (total / size).ceil() : 1);
    return SeerrPageResult(
      results: results,
      page: math.max(1, _int(info['page'] ?? json['page']) ?? page),
      totalPages: math.max(
        1,
        info.isEmpty && take == null ? math.min(pages, 500) : pages,
      ),
      totalResults: math.max(0, total),
    );
  }
}

class SeerrGenre {
  const SeerrGenre({required this.id, required this.name});

  final int id;
  final String name;

  static List<SeerrGenre> parseList(Object? list) => [
    for (final json in _objects(list))
      if (_int(json['id']) case final int id when id > 0)
        if (_displayText(json['name']) case final String name)
          SeerrGenre(id: id, name: name),
  ];
}

enum SeerrStatus {
  unknown,
  pending,
  processing,
  partial,
  available,
  failed,
  declined;

  bool get canWatch => this == available || this == partial;
  bool get canRequest => this == unknown || this == declined;

  // The same numeric value has different meanings for Media and MediaRequest.
  static SeerrStatus media(Object? value) => _media(value) ?? unknown;

  static SeerrStatus? _media(Object? value) => switch (_int(value)) {
    1 => unknown,
    2 => pending,
    3 => processing,
    4 => partial,
    5 => available,
    _ => null,
  };

  static SeerrStatus request(Object? value) => switch (_int(value)) {
    1 => pending,
    2 => processing,
    3 => declined,
    4 => failed,
    5 => available,
    _ => unknown,
  };
}

/// A missing edition has no label. Request and playback rules still use
/// the original non-null status, including its unknown fallback.
abstract class SeerrAvailability {
  const SeerrAvailability({SeerrStatus? status, SeerrStatus? status4k})
    : standardStatus = status,
      _ultra = status4k;

  final SeerrStatus? standardStatus, _ultra;

  SeerrStatus get status => standardStatus ?? SeerrStatus.unknown;
  SeerrStatus get status4k => _ultra ?? SeerrStatus.unknown;
  SeerrStatus statusFor(bool is4k) => is4k ? status4k : status;

  SeerrStatus? ultraStatus({required bool enabled}) =>
      !enabled && _ultra == SeerrStatus.unknown ? null : _ultra;
}

class SeerrEpisode {
  const SeerrEpisode({
    required this.episodeNumber,
    this.seasonNumber,
    this.name = '',
    this.overview = '',
    this.airDate = '',
    this.stillPath,
  });

  final int episodeNumber;
  final int? seasonNumber;
  final String name, overview, airDate;
  final String? stillPath;

  factory SeerrEpisode.fromJson(Map<String, dynamic> json) => SeerrEpisode(
    episodeNumber: _positive(json['episodeNumber']) ?? 0,
    seasonNumber: switch (_int(json['seasonNumber'])) {
      final int n when n >= 0 => n,
      _ => null,
    },
    name: _displayText(json['name']) ?? '',
    overview: _displayText(json['overview']) ?? '',
    airDate: _date(json['airDate']).date,
    stillPath: _displayText(json['stillPath']),
  );

  static SeerrEpisode? _airing(Object? value) {
    if (value is! _Json) return null;
    final episode = SeerrEpisode.fromJson(value);
    return episode.name.isEmpty && episode.airDate.isEmpty ? null : episode;
  }
}

class SeerrSeason extends SeerrAvailability {
  const SeerrSeason({
    required this.seasonNumber,
    this.episodeCount = 0,
    this.name = '',
    this.year = '',
    this.overview = '',
    this.posterPath,
    this.episodes = const [],
    super.status,
    super.status4k,
  });

  final int seasonNumber, episodeCount;
  final String name, year, overview;
  final String? posterPath;
  final List<SeerrEpisode> episodes;

  factory SeerrSeason.fromJson(
    Map<String, dynamic> json, {
    SeerrStatus? status,
    SeerrStatus? status4k,
  }) {
    final number = _int(json['seasonNumber']);
    if (number == null || number < 0) throw const FormatException();
    final episodes = _objects(json['episodes'])
        .map(SeerrEpisode.fromJson)
        .toList();
    SeerrStatus? resolve(SeerrStatus? merged, String key) {
      if (merged != null && merged != SeerrStatus.unknown) return merged;
      return SeerrStatus._media(json[key]) ?? merged;
    }

    return SeerrSeason(
      seasonNumber: number,
      name: _displayText(json['name']) ?? '',
      year: _date(json['airDate']).year,
      overview: _displayText(json['overview']) ?? '',
      episodeCount: math.max(0, _int(json['episodeCount']) ?? episodes.length),
      posterPath: _displayText(json['posterPath']),
      episodes: episodes,
      status: resolve(status, 'status'),
      status4k: resolve(status4k, 'status4k'),
    );
  }
}

/// Join the catalogue, library and active requests by season number and edition.
/// Completed requests are history. The current library decides availability.
List<SeerrSeason> _seasons(_Json json, _Json info) {
  final states = <(int, bool), SeerrStatus>{};
  for (final request in _objects(info['requests'])) {
    final status = SeerrStatus.request(request['status']);
    if (status == SeerrStatus.available || status == SeerrStatus.unknown) {
      continue;
    }
    for (final season in _objects(request['seasons'])) {
      final number = _int(season['seasonNumber']);
      if (number == null) continue;
      final key = (number, request['is4k'] == true);
      final child = SeerrStatus.request(season['status']);
      if (child == SeerrStatus.available) continue;
      // Failed or declined requests can still have approved child rows.
      final effective = switch (status) {
        SeerrStatus.failed || SeerrStatus.declined => status,
        _ => child == SeerrStatus.unknown ? status : child,
      };
      if (effective == SeerrStatus.declined) {
        states.putIfAbsent(key, () => effective);
      } else {
        states[key] = effective;
      }
    }
  }
  for (final season in _objects(info['seasons'])) {
    final number = _int(season['seasonNumber']);
    if (number == null) continue;
    for (final is4k in [false, true]) {
      final status = SeerrStatus._media(season[is4k ? 'status4k' : 'status']);
      if (status == null) continue;
      final key = (number, is4k);
      if (status != SeerrStatus.unknown || !states.containsKey(key)) {
        states[key] = status;
      }
    }
  }
  return [
    for (final season in _objects(json['seasons'] ?? info['seasons']))
      if (_int(season['seasonNumber']) case final int number when number >= 0)
        SeerrSeason.fromJson(
          season,
          status: states[(number, false)],
          status4k: states[(number, true)],
        ),
  ];
}

typedef SeerrCastMember = ({
  String name,
  String? character,
  String? profilePath,
});
typedef SeerrCrewMember = ({String name, String job});
typedef SeerrCertification = ({String region, String rating});
typedef SeerrStreaming = ({String region, List<String> providers});

String? _countryCode(Object? value) {
  final code = _displayText(value)?.toUpperCase();
  return code != null && RegExp(r'^[A-Z]{2}$').hasMatch(code) ? code : null;
}

SeerrCertification? _certification(_Json json, bool tv, String? region) {
  final data = _object(json[tv ? 'contentRatings' : 'releases']);
  final target = region == null ? 'US' : _countryCode(region);
  SeerrCertification? fallback;
  for (final row in _objects(data['results'])) {
    final code = _countryCode(row['iso_3166_1']);
    if (code == null) continue;
    final rating = tv
        ? _displayText(row['rating'])
        : _objects(row['release_dates'])
              .map((r) => _displayText(r['certification']))
              .nonNulls
              .firstOrNull;
    if (rating == null) continue;
    final entry = (region: code, rating: rating);
    if (code == target) return entry;
    if (!tv && (fallback == null || code == 'US')) fallback = entry;
  }
  return fallback;
}

SeerrStreaming? _streaming(Object? providers, String? region) {
  final target = region == null ? 'US' : _countryCode(region);
  if (target == null) return null;
  for (final row in _objects(providers)) {
    if (_countryCode(row['iso_3166_1']) != target) continue;
    final names = _names(row['flatrate']);
    if (names.isNotEmpty) return (region: target, providers: names);
  }
  return null;
}

String? _language(_Json json) {
  final code = _displayText(json['originalLanguage']);
  if (code == null) return null;
  for (final language in _objects(json['spokenLanguages'])) {
    if (language['iso_639_1'] == code) {
      return _displayText(language['name']) ??
          _displayText(language['englishName']) ??
          code;
    }
  }
  return code;
}

String? _imdbId(Object? value) {
  final id = _displayText(value);
  return id != null && RegExp(r'^tt0*[1-9]\d*$').hasMatch(id) ? id : null;
}

num? _amount(Object? value) {
  final amount = value is String ? num.tryParse(value) : value;
  return amount is num && amount.isFinite && amount > 0 ? amount : null;
}

class SeerrMedia extends SeerrAvailability {
  const SeerrMedia({
    required this.type,
    required this.tmdbId,
    required this.title,
    this.originalTitle = '',
    this.overview = '',
    this.year = '',
    this.endYear = '',
    this.posterPath,
    this.backdropPath,
    this.rating,
    this.runtime,
    super.status,
    super.status4k,
    this.jellyfinMediaId,
    this.jellyfinMediaId4k,
    this.isAnime = false,
    this.genres = const [],
    this.seasons = const [],
    this.tagline,
    this.releaseDate = '',
    this.lastAirDate = '',
    this.releaseStatus,
    this.cast = const [],
    this.crew = const [],
    this.createdBy = const [],
    this.keywords = const [],
    this.productionCompanies = const [],
    this.productionCountries = const [],
    this.originalLanguage,
    this.collection,
    this.imdbId,
    this.certification,
    this.streaming,
    this.budget,
    this.revenue,
    this.networks = const [],
    this.numberOfSeasons,
    this.numberOfEpisodes,
    this.lastEpisodeToAir,
    this.nextEpisodeToAir,
  });

  final SeerrType type;
  final int tmdbId;
  final String title, originalTitle, overview, year, endYear;
  final String? posterPath, backdropPath, jellyfinMediaId, jellyfinMediaId4k;
  final double? rating;
  final int? runtime;
  final bool isAnime;
  final List<SeerrGenre> genres;
  final List<SeerrSeason> seasons;
  final String? tagline, releaseStatus, originalLanguage, collection, imdbId;

  /// First air date for series, release date for movies.
  final String releaseDate, lastAirDate;
  final List<SeerrCastMember> cast;
  final List<SeerrCrewMember> crew;
  final List<String> createdBy,
      keywords,
      productionCompanies,
      productionCountries,
      networks;
  final SeerrCertification? certification;
  final SeerrStreaming? streaming;
  final num? budget, revenue;
  final int? numberOfSeasons, numberOfEpisodes;
  final SeerrEpisode? lastEpisodeToAir, nextEpisodeToAir;

  bool get canWatch => status.canWatch || status4k.canWatch;
  String get tmdbUrl => 'https://www.themoviedb.org/${type.name}/$tmdbId';
  String? get imdbUrl =>
      imdbId == null ? null : 'https://www.imdb.com/title/$imdbId/';

  /// [library] is the fresh /media or /request row. Its id is internal to
  /// Seerr, whereas the top-level id on search results and details is TMDB's.
  factory SeerrMedia.fromJson(
    Map<String, dynamic> json, {
    SeerrType? type,
    Map<String, dynamic>? library,
    String? discoverRegion,
    String? streamingRegion,
  }) {
    final row = library ?? (json.containsKey('tmdbId') ? json : null);
    final info = {..._object(json['mediaInfo']), ...?row};
    final kind = SeerrType.parse(
      row?['mediaType'] ?? json['mediaType'] ?? type?.name,
    );
    final id = _int(row == null ? json['id'] : row['tmdbId']);
    if (kind == null ||
        id == null ||
        id <= 0 ||
        (type != null && kind != type)) {
      throw const FormatException();
    }
    final tv = kind == SeerrType.tv;
    final original =
        _displayText(json[tv ? 'originalName' : 'originalTitle']) ?? '';
    final title =
        _displayText(json[tv ? 'name' : 'title']) ??
        _displayText(row?[tv ? 'name' : 'title']) ??
        _displayText(row?['title']) ??
        original;
    final rating = json['voteAverage'];
    final runtime = tv
        ? _ids(json['episodeRunTime']).where((m) => m > 0).firstOrNull
        : _positive(json['runtime']);
    final start = _date(json[tv ? 'firstAirDate' : 'releaseDate']);
    final end = _date(tv ? json['lastAirDate'] : null);
    final credits = _object(json['credits']);
    return SeerrMedia(
      type: kind,
      tmdbId: id,
      title: title,
      originalTitle: original,
      overview: _displayText(json['overview']) ?? '',
      year: start.year,
      endYear: end.year,
      releaseDate: start.date,
      lastAirDate: end.date,
      releaseStatus: identical(json, row) ? null : _displayText(json['status']),
      tagline: _displayText(json['tagline']),
      posterPath:
          _displayText(json['posterPath']) ?? _displayText(row?['posterPath']),
      backdropPath: _displayText(json['backdropPath']),
      rating: rating is num && rating > 0 && rating <= 10
          ? rating.toDouble()
          : null,
      runtime: runtime,
      status: SeerrStatus._media(info['status']),
      status4k: SeerrStatus._media(info['status4k']),
      jellyfinMediaId: _text(info['jellyfinMediaId']?.toString()),
      jellyfinMediaId4k: _text(info['jellyfinMediaId4k']?.toString()),
      isAnime: _objects(json['keywords']).any((k) => k['id'] == 210024),
      genres: SeerrGenre.parseList(json['genres']),
      seasons: tv ? _seasons(json, info) : const [],
      cast: [
        for (final actor in _objects(credits['cast']))
          if (_displayText(actor['name']) case final String name)
            (
              name: name,
              character: _displayText(actor['character']),
              profilePath: _displayText(actor['profilePath']),
            ),
      ],
      crew: {
        for (final member in _objects(credits['crew']))
          if (_displayText(member['name']) case final String name)
            if (_displayText(member['job']) case final String job)
              (name: name, job: job),
      }.toList(),
      createdBy: tv ? _names(json['createdBy']) : const [],
      keywords: _names(json['keywords']),
      productionCompanies: _names(json['productionCompanies']),
      productionCountries: _names(json['productionCountries']),
      originalLanguage: _language(json),
      collection: _displayText(_object(json['collection'])['name']),
      imdbId:
          _imdbId(_object(json['externalIds'])['imdbId']) ??
          (tv ? null : _imdbId(json['imdbId'])),
      certification: _certification(json, tv, discoverRegion),
      streaming: _streaming(json['watchProviders'], streamingRegion),
      budget: tv ? null : _amount(json['budget']),
      revenue: tv ? null : _amount(json['revenue']),
      networks: tv ? _names(json['networks']) : const [],
      numberOfSeasons: tv ? _positive(json['numberOfSeasons']) : null,
      numberOfEpisodes: tv ? _positive(json['numberOfEpisodes']) : null,
      lastEpisodeToAir: tv
          ? SeerrEpisode._airing(json['lastEpisodeToAir'])
          : null,
      nextEpisodeToAir: tv
          ? SeerrEpisode._airing(json['nextEpisodeToAir'])
          : null,
    );
  }
}

class SeerrRequestOptions {
  const SeerrRequestOptions({
    this.serverId,
    this.profileId,
    this.rootFolder,
    this.languageProfileId,
    this.tags,
  });

  final int? serverId, profileId, languageProfileId;
  final String? rootFolder;
  final List<int>? tags;

  factory SeerrRequestOptions.fromJson(Map<String, dynamic> json) =>
      SeerrRequestOptions(
        serverId: _int(json['serverId']),
        profileId: _int(json['profileId']),
        rootFolder: _text(json['rootFolder']),
        languageProfileId: _int(json['languageProfileId']),
        tags: json['tags'] is List ? _ids(json['tags']) : null,
      );

  Map<String, dynamic> toJson() => {
    'serverId': ?serverId,
    'profileId': ?profileId,
    'rootFolder': ?rootFolder,
    'languageProfileId': ?languageProfileId,
    // [] explicitly removes tags. Omitting the field uses the service defaults.
    'tags': ?tags,
  };
}

class SeerrRequest {
  const SeerrRequest({
    required this.id,
    required this.media,
    required this.status,
    required this.requestedBy,
    this.is4k = false,
    this.seasons = const [],
    this.options = const SeerrRequestOptions(),
  });

  final int id;
  final SeerrMedia media;
  final SeerrStatus status;
  final bool is4k;
  final List<int> seasons;
  final SeerrUser requestedBy;
  final SeerrRequestOptions options;

  factory SeerrRequest.fromJson(
    Map<String, dynamic> json, {
    SeerrMedia? media,
  }) {
    final id = _int(json['id']);
    if (id == null || id <= 0) throw const FormatException();
    final library = _object(json['media']);
    final item =
        media ??
        SeerrMedia.fromJson(
          library,
          library: library,
          type: SeerrType.parse(json['type']),
        );
    final is4k = json['is4k'] == true;
    final status = SeerrStatus.request(json['status']);
    final seasons = <int>{
      for (final season in _objects(json['seasons']))
        if (_int(season['seasonNumber']) case final int number when number >= 0)
          number,
    }.toList()..sort();
    return SeerrRequest(
      id: id,
      media: item,
      is4k: is4k,
      status:
          status == SeerrStatus.processing &&
              item.statusFor(is4k) == SeerrStatus.available
          ? SeerrStatus.available
          : status,
      requestedBy: SeerrUser.fromJson(_object(json['requestedBy'])),
      seasons: seasons,
      options: SeerrRequestOptions.fromJson(json),
    );
  }
}

class SeerrService {
  const SeerrService({
    required this.id,
    required this.name,
    this.isDefault = false,
    this.is4k = false,
    this.activeProfileId,
    this.activeLanguageProfileId,
    this.activeAnimeProfileId,
    this.activeAnimeLanguageProfileId,
    this.activeDirectory,
    this.activeAnimeDirectory,
    this.activeTags = const [],
    this.activeAnimeTags = const [],
  });

  final int id;
  final String name;
  final bool isDefault, is4k;
  final int? activeProfileId, activeLanguageProfileId;
  final int? activeAnimeProfileId, activeAnimeLanguageProfileId;
  final String? activeDirectory, activeAnimeDirectory;
  final List<int> activeTags, activeAnimeTags;

  factory SeerrService.fromJson(Map<String, dynamic> json) {
    final id = _int(json['id']);
    if (id == null || id < 0) throw const FormatException();
    return SeerrService(
      id: id,
      name: _text(json['name']) ?? '',
      isDefault: json['isDefault'] == true,
      is4k: json['is4k'] == true,
      activeProfileId: _int(json['activeProfileId']),
      activeLanguageProfileId: _int(json['activeLanguageProfileId']),
      activeAnimeProfileId: _int(json['activeAnimeProfileId']),
      activeAnimeLanguageProfileId: _int(json['activeAnimeLanguageProfileId']),
      activeDirectory: _text(json['activeDirectory']),
      activeAnimeDirectory: _text(json['activeAnimeDirectory']),
      activeTags: _ids(json['activeTags']),
      activeAnimeTags: _ids(json['activeAnimeTags']),
    );
  }
}

class SeerrOption {
  const SeerrOption({required this.id, required this.name});
  final int id;
  final String name;

  static List<SeerrOption> _parseList(Object? list) => [
    for (final json in _objects(list))
      if (_int(json['id']) case final int id when id >= 0)
        if (_text(json['name'] ?? json['label']) case final String name)
          SeerrOption(id: id, name: name),
  ];
}

class SeerrRootFolder {
  const SeerrRootFolder({required this.path, this.freeSpace});
  final String path;
  final int? freeSpace;
}

class SeerrServiceDetails {
  const SeerrServiceDetails({
    required this.server,
    this.profiles = const [],
    this.languageProfiles = const [],
    this.tags = const [],
    this.rootFolders = const [],
  });

  final SeerrService server;
  final List<SeerrOption> profiles, languageProfiles, tags;
  final List<SeerrRootFolder> rootFolders;

  factory SeerrServiceDetails.fromJson(Map<String, dynamic> json) =>
      SeerrServiceDetails(
        server: SeerrService.fromJson(_object(json['server'])),
        profiles: SeerrOption._parseList(json['profiles']),
        languageProfiles: SeerrOption._parseList(json['languageProfiles']),
        tags: SeerrOption._parseList(json['tags']),
        rootFolders: [
          for (final folder in _objects(json['rootFolders']))
            if (_text(folder['path']) case final String path)
              SeerrRootFolder(path: path, freeSpace: _int(folder['freeSpace'])),
        ],
      );
}
