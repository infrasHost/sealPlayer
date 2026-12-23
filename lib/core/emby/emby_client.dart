/// Thin, hand-written Emby REST client for the endpoints Seal Player needs.
///
/// We deliberately avoid full OpenAPI codegen: the spec has 400+ operations and
/// its `embyauth` security scheme cannot be generated into the structured
/// `X-Emby-Authorization` header correctly. We hand-write the 6 endpoints plus
/// the stream / subtitle URL builders.
///
/// Emby uses PascalCase in every JSON body and response, and time values are in
/// ticks (1s = 10,000,000). See [ticks.dart].
library;

import 'dart:io' show HandshakeException;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../net/business_http.dart';
import '../net/network_profile.dart';
import '../net/proxy.dart';
import 'emby_auth.dart';
import 'models/authentication_result.dart';
import 'models/base_item.dart';
import 'models/device_profile.dart';
import 'models/enums.dart';
import 'models/media_source_info.dart';
import 'models/media_stream.dart';
import 'models/playback_info.dart';
import 'models/playback_report.dart';

/// Raised when the server returns a non-2xx or an unexpected shape.
class EmbyApiException implements Exception {
  EmbyApiException(this.message, {this.statusCode, this.badCertificate = false});
  final String message;
  final int? statusCode;

  /// The server's HTTPS certificate was refused. The user can choose to accept it.
  final bool badCertificate;
  @override
  String toString() => 'EmbyApiException($statusCode): $message';
}

/// Client for a single Emby server.
///
/// Construct with the server base URL (e.g. `http://host:8096`) and the device
/// credentials. After [authenticateByName] succeeds, [credentials] carries the
/// access token and user id and is injected into every subsequent request.
class EmbyClient {
  EmbyClient({
    required String serverUrl,
    required this._credentials,
    this.ignoreCertificateErrors = false,
    this.proxyPrivate = false,
    this.routeOverride = NetworkRoute.inherit,
    bool followRedirects = true,
    Dio? dio,
  })  : _serverUrl = _normalizeBase(serverUrl) {
    _dio = dio ??
        businessDio(
          BaseOptions(
            baseUrl: _serverUrl,
            followRedirects: followRedirects,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
            contentType: 'application/json',
            responseType: ResponseType.json,
          ),
          server: Uri.parse(_serverUrl),
          proxyPrivate: proxyPrivate,
          routeOverride: routeOverride,
          allowBadCert: ignoreCertificateErrors,
        );
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        if (dio == null && !sameHttpOrigin(Uri.parse(_serverUrl), options.uri)) {
          return handler.reject(DioException(requestOptions: options, message: 'invalid server origin'));
        }
        if (options.path == '/System/Info/Public' && !_credentials.isAuthenticated) {
          return handler.next(options);
        }
        options.headers['X-Emby-Authorization'] =
            _credentials.authorizationHeader;
        if (_credentials.isAuthenticated) {
          options.headers['X-Emby-Token'] = _credentials.token;
        }
        handler.next(options);
      },
    ));
  }

  late final Dio _dio;
  final String _serverUrl;
  final bool ignoreCertificateErrors;
  final bool proxyPrivate;
  final NetworkRoute routeOverride;
  bool allowsUntrustedCertificate(String url) => ignoreCertificateErrors &&
      matchesTlsEndpoint(Uri.parse(serverUrl), Uri.parse(url));
  void close() => _dio.close(force: true);
  EmbyCredentials _credentials;

  EmbyCredentials get credentials => _credentials;
  String get serverUrl => _serverUrl;
  Map<String, String> get imageHeaders => {
        'X-Emby-Authorization': _credentials.authorizationHeader,
        if (_credentials.isAuthenticated) 'X-Emby-Token': _credentials.token,
      };

  static String _normalizeBase(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  // --- 1. Authentication -----------------------------------------------------

  /// POST /Users/AuthenticateByName. Body is `{Username, Pw}` (note `Pw`).
  ///
  /// On success, [credentials] is updated in place with the access token and
  /// user id so later calls authenticate correctly.
  Future<AuthenticationResult> authenticateByName(
    String username,
    String password,
  ) async {
    final resp = await _post(
      '/Users/AuthenticateByName',
      data: {'Username': username, 'Pw': password},
    );
    final result = AuthenticationResult.fromJson(_asMap(resp.data));
    _credentials = _credentials.copyWith(
      userId: result.user.id,
      token: result.accessToken,
    );
    return result;
  }

  /// Verifies a restored token and returns the current user.
  Future<UserDto> validateCredentials() async {
    if (!_credentials.isAuthenticated || _credentials.userId.isEmpty) {
      throw EmbyApiException('Missing stored credentials');
    }
    final resp = await _get('/Users/${_credentials.userId}');
    return UserDto.fromJson(_asMap(resp.data));
  }

  /// Public server information used to auto-fill a profile display name.
  Future<Map<String, dynamic>> getPublicSystemInfo() async {
    final resp = await _get('/System/Info/Public');
    return _asMap(resp.data);
  }

  // --- 2. Playback info ------------------------------------------------------

  Future<List<MediaSourceInfo>> previewSources(String itemId) async {
    final response = await getPlaybackInfo(
      itemId,
      PlaybackInfoRequest(
        userId: credentials.userId,
        deviceProfile: DeviceProfile.libmpvDefault(),
        isPlayback: false,
        autoOpenLiveStream: false,
      ),
    );
    return response.mediaSources;
  }

  /// POST /Items/{Id}/PlaybackInfo. Returns the chosen [MediaSourceInfo]s and
  /// the [PlaybackInfoResponse.playSessionId] to thread into reporting.
  Future<PlaybackInfoResponse> getPlaybackInfo(
    String itemId,
    PlaybackInfoRequest request, {
    CancelToken? cancelToken,
  }) async {
    final resp = await _request(
      'POST',
      '/Items/$itemId/PlaybackInfo',
      data: request.toJson(),
      cancelToken: cancelToken,
    );
    final result = PlaybackInfoResponse.fromJson(_asMap(resp.data));
    if (result.hasError) {
      throw EmbyApiException('PlaybackInfo error: ${result.errorCode}');
    }
    return result;
  }

  // --- Browsing --------------------------------------------------------------

  /// GET /Users/{UserId}/Views — the user's top-level libraries (Movies, TV…).
  Future<List<BaseItem>> getUserViews() async {
    final resp = await _get('/Users/${_credentials.userId}/Views');
    return ItemsResult.fromJson(_asMap(resp.data)).items;
  }

  Future<Map<String, int>> getItemCounts() async {
    final response = await _get('/Items/Counts', queryParameters: {
      'UserId': _credentials.userId,
    });
    final data = _asMap(response.data);
    return {
      for (final type in ['Movie', 'Series', 'Episode'])
        if (data['${type}Count'] case final int count when count >= 0) type: count,
    };
  }

  /// GET /Users/{UserId}/Items — list items, optionally within [parentId].
  ///
  /// [includeItemTypes] filters by type (e.g. `Movie`, `Series`, `Episode`);
  /// [recursive] descends the whole subtree (needed to list a library's movies).
  Future<ItemsResult> getItems({
    String? parentId,
    List<String>? includeItemTypes,
    bool recursive = false,
    int? startIndex,
    int? limit,
    String sortBy = 'SortName',
    int? randomSeed,
    String sortOrder = 'Ascending',
    String? searchTerm,
    List<String>? fields,
    List<String>? filters,
    List<String>? genres,
    List<String>? tags,
    List<int>? years,
    List<String>? officialRatings,
    List<String>? studioIds,
    String? personIds,
    bool? isFavorite,
    bool resume = false,
    bool? isPlayed,
  }) async {
    final query = <String, dynamic>{
      'SortBy': sortBy,
      if (randomSeed != null && sortBy == 'Random') 'RandomSeed': randomSeed,
      'SortOrder': sortOrder,
      'Fields': (fields ??
              const [
                'Overview',
                'PrimaryImageAspectRatio',
                'ProductionYear',
                'CommunityRating',
                'CriticRating',
                'OfficialRating',
                'Genres',
                'Studios',
                'DateCreated',
                'PremiereDate',
                'RunTimeTicks',
                'Size',
                'MediaStreams',
                'ParentLogoItemId',
                'ParentLogoImageTag',
              ])
          .join(','),
      'Recursive': recursive.toString(),
      'EnableImageTypes': 'Primary,Logo,Backdrop',
    };
    if (parentId != null) query['ParentId'] = parentId;
    if (includeItemTypes != null && includeItemTypes.isNotEmpty) {
      query['IncludeItemTypes'] = includeItemTypes.join(',');
    }
    if (startIndex != null) query['StartIndex'] = startIndex;
    if (limit != null) query['Limit'] = limit;
    if (searchTerm != null && searchTerm.isNotEmpty) {
      query['SearchTerm'] = searchTerm;
    }
    if (filters != null && filters.isNotEmpty) {
      query['Filters'] = filters.join(',');
    }
    if (genres != null && genres.isNotEmpty) query['Genres'] = genres.join('|');
    if (tags != null && tags.isNotEmpty) query['Tags'] = tags.join('|');
    if (years != null && years.isNotEmpty) query['Years'] = years.join(',');
    if (officialRatings != null && officialRatings.isNotEmpty) {
      query['OfficialRatings'] = officialRatings.join('|');
    }
    if (studioIds != null && studioIds.isNotEmpty) {
      query['StudioIds'] = studioIds.join('|');
    }
    if (personIds != null && personIds.isNotEmpty) {
      query['PersonIds'] = personIds;
    }
    if (isFavorite != null) query['IsFavorite'] = isFavorite.toString();
    if (isPlayed != null) query['IsPlayed'] = isPlayed.toString();
    final resp = await _get(
      '/Users/${_credentials.userId}/Items${resume ? '/Resume' : ''}',
      queryParameters: query,
    );
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /Users/{UserId}/Items/{Id} — full detail for one item, including cast,
  /// genres, studios and ratings for the detail screen.
  Future<BaseItem> getItem(String itemId) async {
    final resp = await _get(
      '/Users/${_credentials.userId}/Items/$itemId',
      queryParameters: {
        'Fields': 'Overview,Genres,Studios,People,CommunityRating,'
            'OfficialRating,CriticRating,PremiereDate,PrimaryImageAspectRatio,'
            'Chapters,MediaSources,MediaStreams,ProviderIds,Path,DateCreated,'
            'Taglines,ExternalUrls,ParentLogoItemId,ParentLogoImageTag',
        'EnableImageTypes': 'Primary,Logo,Backdrop',
      },
    );
    return BaseItem.fromJson(_asMap(resp.data));
  }

  /// GET /Users/{UserId}/Items/Resume — the "Continue Watching" row: items with
  /// a saved resume position, most-recent first.
  Future<ItemsResult> getResumeItems({
    String? parentId,
    List<String>? includeItemTypes,
    int limit = 20,
  }) async {
    final query = <String, dynamic>{
      'Limit': limit,
      'Recursive': 'true',
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,SeriesId,'
          'SeriesPrimaryImageTag,CommunityRating,ParentLogoItemId,'
          'ParentLogoImageTag',
      'EnableImageTypes': 'Primary,Thumb,Backdrop,Logo',
      'MediaTypes': 'Video',
    };
    if (parentId != null) query['ParentId'] = parentId;
    if (includeItemTypes != null && includeItemTypes.isNotEmpty) {
      query['IncludeItemTypes'] = includeItemTypes.join(',');
    }
    final resp = await _get(
      '/Users/${_credentials.userId}/Items/Resume',
      queryParameters: query,
    );
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /Users/{UserId}/Items/Latest — recently added items. Unlike the other
  /// browsing endpoints this returns a bare JSON array, not an ItemsResult.
  Future<List<BaseItem>> getLatestItems({
    String? parentId,
    List<String>? includeItemTypes,
    int limit = 20,
  }) async {
    final query = <String, dynamic>{
      'Limit': limit,
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,SeriesId,'
          'SeriesPrimaryImageTag,CommunityRating,ParentLogoItemId,'
          'ParentLogoImageTag',
      'EnableImageTypes': 'Primary,Thumb,Backdrop,Logo',
    };
    if (parentId != null) query['ParentId'] = parentId;
    if (includeItemTypes != null && includeItemTypes.isNotEmpty) {
      query['IncludeItemTypes'] = includeItemTypes.join(',');
    }
    final resp = await _get(
      '/Users/${_credentials.userId}/Items/Latest',
      queryParameters: query,
    );
    final data = resp.data;
    if (data is List) {
      return data
          .whereType<Map<String, dynamic>>()
          .map((e) => BaseItem.fromJson(e))
          .toList();
    }
    return const [];
  }

  /// GET /Shows/NextUp — the next unwatched episode for shows in progress.
  Future<ItemsResult> getNextUp({int limit = 20, String? seriesId}) async {
    final resp = await _get('/Shows/NextUp', queryParameters: {
      'UserId': _credentials.userId,
      'Limit': limit,
      'SeriesId': ?seriesId,
      'Fields': 'Overview,PrimaryImageAspectRatio,SeriesId,'
          'SeriesPrimaryImageTag,CommunityRating,ParentLogoItemId,ParentLogoImageTag',
      'EnableImageTypes': 'Primary,Logo,Backdrop',
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /Shows/{SeriesId}/Seasons — the seasons of a series.
  Future<ItemsResult> getSeasons(String seriesId) async {
    final resp = await _get('/Shows/$seriesId/Seasons', queryParameters: {
      'UserId': _credentials.userId,
      'Fields': 'Overview,PrimaryImageAspectRatio,CommunityRating',
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /Shows/{SeriesId}/Episodes — episodes of a series (optionally a season).
  Future<ItemsResult> getEpisodes(String seriesId, {String? seasonId}) async {
    final query = <String, dynamic>{
      'UserId': _credentials.userId,
      'Fields':
          'Overview,PrimaryImageAspectRatio,RunTimeTicks,IndexNumber,CommunityRating,'
          'ParentLogoItemId,ParentLogoImageTag',
      'EnableImageTypes': 'Primary,Logo,Backdrop',
    };
    if (seasonId != null) query['SeasonId'] = seasonId;
    final resp =
        await _get('/Shows/$seriesId/Episodes', queryParameters: query);
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// Search across the library. Returns items whose name matches [term],
  /// restricted to the playable/browsable types.
  Future<ItemsResult> search(
    String term, {
    int limit = 40,
    List<String> includeItemTypes = const ['Movie', 'Series', 'Episode'],
  }) async {
    return getItems(
      searchTerm: term,
      recursive: true,
      includeItemTypes: includeItemTypes,
      limit: limit,
    );
  }

  Future<ItemsResult> getFavorites({
    int limit = 100,
    int startIndex = 0,
    List<String> includeItemTypes = const [
      'Movie',
      'Series',
      'Episode',
      'Video',
      'BoxSet',
    ],
  }) =>
      getItems(
        recursive: true,
        includeItemTypes: includeItemTypes,
        isFavorite: true,
        startIndex: startIndex,
        limit: limit,
        sortBy: 'DatePlayed,SortName',
        sortOrder: 'Descending',
      );

  /// POST /Users/{Id}/Items/{ItemId}/HideFromResume?Hide=true — drop an item
  /// from "Continue Watching" without touching its progress.
  Future<void> hideFromResume(String itemId, {bool hide = true}) async {
    await _post(
      '/Users/${_credentials.userId}/Items/$itemId/HideFromResume',
      queryParameters: {'Hide': hide.toString()},
    );
  }

  /// Set the resume position by reporting a stop at [positionTicks] — the
  /// same call the player uses, so Emby applies its played-threshold rules.
  Future<void> setPlaybackPosition(
    String itemId, {
    required int positionTicks,
    String? mediaSourceId,
  }) =>
      reportPlaybackStopped(PlaybackStopInfo(
        itemId: itemId,
        mediaSourceId: mediaSourceId ?? itemId,
        playSessionId: '',
        positionTicks: positionTicks,
      ));

  /// GET /Persons?IsFavorite=true — favourite cast/crew (Type "Person").
  Future<ItemsResult> getFavoritePersons({int limit = 100}) async {
    final resp = await _get('/Persons', queryParameters: {
      'UserId': _credentials.userId,
      'IsFavorite': 'true',
      'Recursive': 'true',
      'Limit': limit,
      'Fields': 'PrimaryImageAspectRatio',
      'EnableImageTypes': 'Primary',
      'ImageTypeLimit': 1,
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /LiveTv/Channels?IsFavorite=true — favourite live-TV channels
  /// (Type "TvChannel").
  Future<ItemsResult> getFavoriteChannels({int limit = 100}) async {
    final resp = await _get('/LiveTv/Channels', queryParameters: {
      'UserId': _credentials.userId,
      'IsFavorite': 'true',
      'Limit': limit,
      'EnableImageTypes': 'Primary',
      'ImageTypeLimit': 1,
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// POST /Users/{Id}/Password — change the signed-in user's password. Emby
  /// answers 204; a wrong current password comes back as 401/403.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _post(
      '/Users/${_credentials.userId}/Password',
      data: {'CurrentPw': currentPassword, 'NewPw': newPassword},
    );
  }

  Future<void> setFavorite(String itemId, bool favorite) async {
    final path = '/Users/${_credentials.userId}/FavoriteItems/$itemId';
    if (favorite) {
      await _post(path);
    } else {
      await _delete(path);
    }
  }

  Future<void> setPlayed(String itemId, bool played) async {
    final path = '/Users/${_credentials.userId}/PlayedItems/$itemId';
    if (played) {
      await _post(path);
    } else {
      await _delete(path);
    }
  }

  Future<ItemsResult> getSimilar(String itemId, {int limit = 20}) async {
    final resp = await _get('/Items/$itemId/Similar', queryParameters: {
      'UserId': _credentials.userId,
      'Limit': limit,
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,'
          'CommunityRating,OfficialRating,Genres,DateCreated,MediaStreams',
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  Future<List<BaseItem>> getTags({
    String? parentId,
    List<String>? includeItemTypes,
  }) =>
      _getNamedItems(
        '/Tags',
        parentId: parentId,
        includeItemTypes: includeItemTypes,
      );

  Future<List<BaseItem>> getGenres({
    String? parentId,
    List<String>? includeItemTypes,
  }) =>
      _getNamedItems(
        '/Genres',
        parentId: parentId,
        includeItemTypes: includeItemTypes,
      );

  Future<List<BaseItem>> getYears({
    String? parentId,
    List<String>? includeItemTypes,
  }) =>
      _getNamedItems(
        '/Years',
        parentId: parentId,
        includeItemTypes: includeItemTypes,
        descending: true,
      );

  Future<List<BaseItem>> getStudios({
    String? parentId,
    List<String>? includeItemTypes,
  }) =>
      _getNamedItems(
        '/Studios',
        parentId: parentId,
        includeItemTypes: includeItemTypes,
      );

  Future<List<BaseItem>> getOfficialRatings({
    String? parentId,
    List<String>? includeItemTypes,
  }) =>
      _getNamedItems(
        '/OfficialRatings',
        parentId: parentId,
        includeItemTypes: includeItemTypes,
      );

  Future<List<BaseItem>> _getNamedItems(
    String path, {
    String? parentId,
    List<String>? includeItemTypes,
    bool descending = false,
  }) async {
    final resp = await _get(path, queryParameters: {
      'UserId': _credentials.userId,
      'ParentId': ?parentId,
      if (includeItemTypes != null && includeItemTypes.isNotEmpty)
        'IncludeItemTypes': includeItemTypes.join(','),
      'Recursive': 'true',
      'StartIndex': 0,
      'Limit': 500,
      'EnableImages': 'true',
      'EnableImageTypes': 'Primary',
      'ImageTypeLimit': 1,
      'SortBy': 'SortName',
      'SortOrder': descending ? 'Descending' : 'Ascending',
    });
    final rawItems = _asMap(resp.data)['Items'];
    if (rawItems is! List) return const [];
    return rawItems
        .whereType<Map<String, dynamic>>()
        .map((raw) {
          final name = raw['Name']?.toString() ?? '';
          if (name.isEmpty) return null;
          return BaseItem.fromJson({
            ...raw,
            'Id': raw['Id']?.toString() ?? name,
            'Name': name,
          });
        })
        .whereType<BaseItem>()
        .toList();
  }

  /// Primary image URL for an item.
  ///
  /// Falls back to the parent series' poster for Episodes (which usually only
  /// carry a thumbnail of their own), so a "Continue Watching" / "Next Up" row
  /// can still show a proper poster. Returns null when nothing is available.
  String? primaryImageUrl(BaseItem item, {int? maxHeight, int? maxWidth}) {
    if (item.hasPrimaryImage) {
      return imageUrl(
        item.id,
        'Primary',
        tag: item.primaryImageTag,
        maxHeight: maxHeight,
        maxWidth: maxWidth,
      );
    }
    // Episode without its own primary image: use the series poster.
    if (item.seriesId != null && item.seriesPrimaryImageTag != null) {
      return imageUrl(
        item.seriesId!,
        'Primary',
        tag: item.seriesPrimaryImageTag,
        maxHeight: maxHeight,
        maxWidth: maxWidth,
      );
    }
    return null;
  }

  /// Backdrop (fanart) URL for an item, or null when it has none.
  String? backdropUrl(BaseItem item, {int? maxWidth}) {
    if (!item.hasBackdrop) return null;
    return imageUrl(
      item.id,
      'Backdrop',
      tag: item.backdropImageTag,
      maxWidth: maxWidth,
    );
  }

  /// Generic image URL builder: `/Items/{id}/Images/{type}` with the access
  /// token and optional cache-busting [tag] and size constraints.
  String imageUrl(
    String itemId,
    String type, {
    String? tag,
    int? maxHeight,
    int? maxWidth,
    int? quality,
  }) {
    final query = <String, String>{
      'tag': ?tag,
      if (maxHeight != null) 'maxHeight': maxHeight.toString(),
      if (maxWidth != null) 'maxWidth': maxWidth.toString(),
      if (quality != null) 'quality': quality.toString(),
    };
    return _appendQuery('$_serverUrl/Items/$itemId/Images/$type', query);
  }

  String userImageUrl({String? tag, int maxWidth = 96}) => _appendQuery(
    '$_serverUrl/Users/${Uri.encodeComponent(_credentials.userId)}/Images/Primary',
    {'tag': ?tag, 'maxWidth': maxWidth.toString()},
  );

  String chapterImageUrl(
    String itemId,
    int chapterIndex, {
    String? tag,
    int? maxWidth,
  }) =>
      imageUrl(
        itemId,
        'Chapter/$chapterIndex',
        tag: tag,
        maxWidth: maxWidth,
      );

  // --- 3-6. Playback reporting ----------------------------------------------

  /// POST /Sessions/Playing (Start report).
  Future<void> reportPlaybackStart(PlaybackProgressInfo info) async {
    await _post('/Sessions/Playing', data: info.toJson());
  }

  /// POST /Sessions/Playing/Progress. [PlaybackProgressInfo.eventName] should
  /// be set (`TimeUpdate` for periodic ticks, `Pause`/`Unpause`/... on change).
  Future<void> reportPlaybackProgress(PlaybackProgressInfo info) async {
    await _post('/Sessions/Playing/Progress', data: info.toJson());
  }

  /// POST /Sessions/Playing/Ping. No body — only the `PlaySessionId` query.
  /// Keeps a transcode session alive.
  Future<void> reportPlaybackPing(String playSessionId) async {
    await _post(
      '/Sessions/Playing/Ping',
      queryParameters: {'PlaySessionId': playSessionId},
    );
  }

  /// POST /Sessions/Playing/Stopped. [PlaybackStopInfo.positionTicks] drives
  /// the resume point.
  Future<void> reportPlaybackStopped(PlaybackStopInfo info) async {
    await _post('/Sessions/Playing/Stopped', data: info.toJson());
  }

  // --- URL builders ----------------------------------------------------------

  /// Absolute direct-play/stream URL for a video source.
  ///
  /// Prefers the server-provided [MediaSourceInfo.directStreamUrl] when present
  /// (making it absolute and appending the token if requested). Otherwise
  /// builds `/Videos/{ItemId}/stream.{Container}` with [staticStream] toggling
  /// `Static` (true = DirectPlay original bytes, false = DirectStream remux).
  ///
  /// [forceStatic] is the "never transcode" fallback: it skips the direct-link
  /// branch entirely and always builds a self-proxied URL with `Static=true`,
  /// i.e. the original file bytes handed straight to mpv.
  String buildStreamUrl(
    String itemId,
    MediaSourceInfo source, {
    bool staticStream = true,
    String? playSessionId,
    int? startTimeTicks,
    bool preferDirectLink = true,
    bool forceStatic = false,
  }) {
    final direct = source.directStreamUrl;
    // A `.strm` item only plays through its direct URL when the user asked
    // for it (reference: strm直链播放); otherwise the server proxies the
    // file, which is what every server understands. forceStatic bypasses this
    // branch so a server-supplied direct/transcode URL is never used.
    if (!forceStatic &&
        direct != null &&
        direct.isNotEmpty &&
        (preferDirectLink || !source.isStrm)) {
      final base = _absolute(direct);
      final query = <String, String>{};
      // Only our own Emby server may receive the access token. A third-party
      // direct link (CDN / tuner) must not get it; an api_key already present
      // in that URL is left untouched (protocol §2.3).
      if (source.addApiKeyToDirectStreamUrl && _isSameServerHost(base)) {
        query['api_key'] = _credentials.token;
      }
      // Keep the direct branch in step with the proxied one where applicable.
      if (playSessionId != null) query['PlaySessionId'] = playSessionId;
      if (startTimeTicks != null) {
        query['StartTimeTicks'] = startTimeTicks.toString();
      }
      return _appendQuery(base, query);
    }
    final container = source.container ?? 'mp4';
    final query = <String, String>{
      'Static': forceStatic ? 'true' : staticStream.toString(),
      'MediaSourceId': source.id,
      'api_key': _credentials.token,
      'DeviceId': _credentials.deviceId,
    };
    if (playSessionId != null) query['PlaySessionId'] = playSessionId;
    if (startTimeTicks != null) {
      query['StartTimeTicks'] = startTimeTicks.toString();
    }
    // The container of a `.strm` source is not a real container; the server
    // route without an extension is the one that works for it.
    final path = container.toLowerCase() == 'strm'
        ? '$_serverUrl/Videos/$itemId/stream'
        : '$_serverUrl/Videos/$itemId/stream.$container';
    return _appendQuery(path, query);
  }

  /// GET /LiveTv/Channels: every channel (Type "TvChannel") with the programme on air now.
  Future<List<BaseItem>> getLiveChannels() async {
    final resp = await _get('/LiveTv/Channels', queryParameters: {
      'UserId': _credentials.userId,
      'AddCurrentProgram': 'true',
      'EnableImageTypes': 'Primary',
      'ImageTypeLimit': 1,
      'Fields': 'PrimaryImageAspectRatio',
    });
    return ItemsResult.fromJson(_asMap(resp.data)).items;
  }

  /// Where a live channel plays from, and how that is reported.
  ///
  /// [source] is what the server opened for the channel. With [direct], the channel's own
  /// address (an IPTV source) is used when it has one, so the player connects to the source
  /// itself. Otherwise the stream comes through the server: its direct stream, else its
  /// transcode, else the plain channel route.
  ({String url, PlayMethod method}) liveStream(
    String itemId,
    MediaSourceInfo source, {
    required bool direct,
    String? playSessionId,
  }) {
    final path = source.path ?? '';
    if (direct && source.protocol == MediaProtocol.http && path.startsWith('http')) {
      return (url: path, method: PlayMethod.directPlay);
    }
    for (final (address, method) in [
      (source.directStreamUrl, PlayMethod.directStream),
      (source.transcodingUrl, PlayMethod.transcode),
    ]) {
      if (address == null || address.isEmpty) continue;
      final url = _absolute(address);
      // The token goes to this server only, and only when the address lacks one.
      final needsKey = _isSameServerHost(url) && !url.toLowerCase().contains('api_key=');
      return (url: needsKey ? _appendQuery(url, {'api_key': _credentials.token}) : url, method: method);
    }
    final liveStreamId = source.liveStreamId;
    final container = (source.container ?? 'ts').toLowerCase();
    final base = liveStreamId != null && liveStreamId.isNotEmpty
        ? '$_serverUrl/LiveTv/LiveStreamFiles/$liveStreamId/stream.$container'
        : '$_serverUrl/LiveTv/Channels/$itemId/stream';
    return (
      url: _appendQuery(base, {
        'api_key': _credentials.token,
        'DeviceId': _credentials.deviceId,
        if (source.id.isNotEmpty) 'MediaSourceId': source.id,
        'PlaySessionId': ?playSessionId,
      }),
      method: PlayMethod.directStream,
    );
  }

  /// Absolute external-subtitle URL for a subtitle [MediaStream].
  ///
  /// Prefers the stream's own [MediaStream.deliveryUrl] when the server set it;
  /// otherwise builds
  /// `/Videos/{Id}/{MediaSourceId}/Subtitles/{Index}/Stream.{Format}`.
  String buildSubtitleUrl(
    String itemId,
    String mediaSourceId,
    MediaStream subtitle, {
    String? format,
  }) {
    if (subtitle.deliveryUrl != null && subtitle.deliveryUrl!.isNotEmpty) {
      return _absolute(subtitle.deliveryUrl!);
    }
    final fmt = format ?? subtitle.codec ?? 'srt';
    return _appendQuery(
      '$_serverUrl/Videos/$itemId/$mediaSourceId/Subtitles/'
      '${subtitle.index}/Stream.$fmt',
      {'api_key': _credentials.token},
    );
  }

  /// Keep thumbnail reads on the same authenticated route as other Emby requests.
  Future<({Uint8List bytes, bool partial})> previewBytes(
    String path,
    Map<String, Object> query,
    CancelToken cancel, {
    int? start,
    int? end,
    int maxBytes = 24 << 20,
  }) async {
    // Dio keeps reading a streamed body when only its listener stops. Abort
    // this request on overflow, leaving the frame's fallback requests usable.
    final read = CancelToken();
    cancel.whenCancel.then((_) => read.cancel());
    final response = await _dio.get<ResponseBody>(
      path,
      queryParameters: query,
      cancelToken: read,
      options: Options(
        responseType: ResponseType.stream,
        receiveDataWhenStatusError: false,
        receiveTimeout: const Duration(seconds: 5),
        headers: {if (start != null) 'Range': 'bytes=$start-$end'},
      ),
    );
    final partial = response.statusCode == 206;
    final bytes = BytesBuilder(copy: false);
    final limit = partial && start != null && end != null ? end - start + 1 : maxBytes;
    final body = response.data!;
    try {
      if (body.contentLength > limit) throw const FormatException();
      await for (final chunk in body.stream) {
        if (chunk.length > limit - bytes.length || cancel.isCancelled) {
          throw const FormatException();
        }
        bytes.add(chunk);
      }
    } on Object {
      read.cancel();
      rethrow;
    }
    return (bytes: bytes.takeBytes(), partial: partial);
  }

  // --- internals -------------------------------------------------------------

  Future<Response<dynamic>> _post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) =>
      _request('POST', path, data: data, queryParameters: queryParameters);

  Future<Response<dynamic>> _delete(String path) => _request('DELETE', path);

  Future<Response<dynamic>> _get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) =>
      _request('GET', path, queryParameters: queryParameters);

  Future<Response<dynamic>> _request(
    String method,
    String path, {
    CancelToken? cancelToken,
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      return await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method),
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      final cause = e.error;
      throw EmbyApiException(
        'request failed (${e.type.name})',
        statusCode: e.response?.statusCode,
        badCertificate: cause is HandshakeException && '$cause'.contains('CERTIFICATE_VERIFY_FAILED'),
      );
    }
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw EmbyApiException('unexpected response shape: ${data.runtimeType}');
  }

  bool _isSameServerHost(String url) {
    final target = Uri.tryParse(url);
    return target != null && sameHttpOrigin(Uri.parse(_serverUrl), target);
  }

  /// Make a possibly-relative server path absolute against the base URL.
  String _absolute(String urlOrPath) {
    final ref = Uri.tryParse(urlOrPath);
    if (ref == null) throw EmbyApiException('invalid media address');
    if (ref.hasScheme || ref.hasAuthority) {
      final url = Uri.parse(_serverUrl).resolveUri(ref);
      if (!{'http', 'https'}.contains(url.scheme) || url.host.isEmpty || url.userInfo.isNotEmpty || url.hasFragment) {
        throw EmbyApiException('unsupported media address');
      }
      return url.toString();
    }
    final path = urlOrPath.startsWith('/') ? urlOrPath : '/$urlOrPath';
    return '$_serverUrl$path';
  }

  String _appendQuery(String url, Map<String, String> params) {
    if (params.isEmpty) return url;
    final sep = url.contains('?') ? '&' : '?';
    final encoded = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    return '$url$sep$encoded';
  }
}
