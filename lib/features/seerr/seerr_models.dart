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

String _year(Object? date) =>
    RegExp(r'^\d{4}').stringMatch(_text(date) ?? '') ?? '';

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
        if (_text(json['name']) case final String name)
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
  static SeerrStatus media(Object? value) => switch (_int(value)) {
    2 => pending,
    3 => processing,
    4 => partial,
    5 => available,
    _ => unknown,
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

class SeerrEpisode {
  const SeerrEpisode({
    required this.episodeNumber,
    this.name = '',
    this.overview = '',
    this.airDate = '',
    this.stillPath,
  });

  final int episodeNumber;
  final String name, overview, airDate;
  final String? stillPath;

  factory SeerrEpisode.fromJson(Map<String, dynamic> json) => SeerrEpisode(
    episodeNumber: _int(json['episodeNumber']) ?? 0,
    name: _text(json['name']) ?? '',
    overview: _text(json['overview']) ?? '',
    airDate: _text(json['airDate']) ?? '',
    stillPath: _text(json['stillPath']),
  );
}

class SeerrSeason {
  const SeerrSeason({
    required this.seasonNumber,
    this.episodeCount = 0,
    this.name = '',
    this.year = '',
    this.overview = '',
    this.posterPath,
    this.episodes = const [],
    this.status = SeerrStatus.unknown,
    this.status4k = SeerrStatus.unknown,
  });

  final int seasonNumber, episodeCount;
  final String name, year, overview;
  final String? posterPath;
  final List<SeerrEpisode> episodes;
  final SeerrStatus status, status4k;

  SeerrStatus statusFor(bool is4k) => is4k ? status4k : status;

  factory SeerrSeason.fromJson(
    Map<String, dynamic> json, {
    SeerrStatus? status,
    SeerrStatus? status4k,
  }) {
    final number = _int(json['seasonNumber']);
    if (number == null || number < 0) throw const FormatException();
    final episodes = _objects(
      json['episodes'],
    ).map(SeerrEpisode.fromJson).toList();
    return SeerrSeason(
      seasonNumber: number,
      name: _text(json['name']) ?? '',
      year: _year(json['airDate']),
      overview: _text(json['overview']) ?? '',
      episodeCount: _int(json['episodeCount']) ?? episodes.length,
      posterPath: _text(json['posterPath']),
      episodes: episodes,
      status: status ?? SeerrStatus.media(json['status']),
      status4k: status4k ?? SeerrStatus.media(json['status4k']),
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
      final status = SeerrStatus.media(season[is4k ? 'status4k' : 'status']);
      if (status != SeerrStatus.unknown) states[(number, is4k)] = status;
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

class SeerrMedia {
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
    this.status = SeerrStatus.unknown,
    this.status4k = SeerrStatus.unknown,
    this.jellyfinMediaId,
    this.jellyfinMediaId4k,
    this.isAnime = false,
    this.genres = const [],
    this.seasons = const [],
  });

  final SeerrType type;
  final int tmdbId;
  final String title, originalTitle, overview, year, endYear;
  final String? posterPath, backdropPath, jellyfinMediaId, jellyfinMediaId4k;
  final double? rating;
  final int? runtime;
  final SeerrStatus status, status4k;
  final bool isAnime;
  final List<SeerrGenre> genres;
  final List<SeerrSeason> seasons;

  bool get canWatch => status.canWatch || status4k.canWatch;
  SeerrStatus statusFor(bool is4k) => is4k ? status4k : status;

  /// [library] is the fresh /media or /request row. Its id is internal to
  /// Seerr, whereas the top-level id on search results and details is TMDB's.
  factory SeerrMedia.fromJson(
    Map<String, dynamic> json, {
    SeerrType? type,
    Map<String, dynamic>? library,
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
    final original = _text(json[tv ? 'originalName' : 'originalTitle']) ?? '';
    final title =
        _text(json[tv ? 'name' : 'title']) ??
        _text(row?[tv ? 'name' : 'title']) ??
        _text(row?['title']) ??
        original;
    final rating = json['voteAverage'];
    final runtime = tv
        ? _ids(json['episodeRunTime']).firstOrNull
        : _int(json['runtime']);
    return SeerrMedia(
      type: kind,
      tmdbId: id,
      title: title,
      originalTitle: original,
      overview: _text(json['overview']) ?? '',
      year: _year(json[tv ? 'firstAirDate' : 'releaseDate']),
      endYear: tv ? _year(json['lastAirDate']) : '',
      posterPath: _text(json['posterPath']) ?? _text(row?['posterPath']),
      backdropPath: _text(json['backdropPath']),
      rating: rating is num && rating > 0 && rating <= 10
          ? rating.toDouble()
          : null,
      runtime: runtime != null && runtime > 0 ? runtime : null,
      status: SeerrStatus.media(info['status']),
      status4k: SeerrStatus.media(info['status4k']),
      jellyfinMediaId: _text(info['jellyfinMediaId']?.toString()),
      jellyfinMediaId4k: _text(info['jellyfinMediaId4k']?.toString()),
      isAnime: _objects(json['keywords']).any((k) => k['id'] == 210024),
      genres: SeerrGenre.parseList(json['genres']),
      seasons: tv ? _seasons(json, info) : const [],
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
