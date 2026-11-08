/// Thin, hand-written Emby REST client for the endpoints sealPlayer needs.
///
/// We deliberately avoid full OpenAPI codegen: the spec has 400+ operations and
/// its `embyauth` security scheme cannot be generated into the structured
/// `X-Emby-Authorization` header correctly. We hand-write the 6 endpoints plus
/// the stream / subtitle URL builders.
///
/// Emby uses PascalCase in every JSON body and response, and time values are in
/// ticks (1s = 10,000,000). See [ticks.dart].
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'emby_auth.dart';
import 'models/authentication_result.dart';
import 'models/base_item.dart';
import 'models/media_source_info.dart';
import 'models/media_stream.dart';
import 'models/playback_info.dart';
import 'models/playback_report.dart';

/// Raised when the server returns a non-2xx or an unexpected shape.
class EmbyApiException implements Exception {
  EmbyApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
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
    required EmbyCredentials credentials,
    Dio? dio,
    bool ignoreCertificateErrors = false,
    String httpProxy = '',
  })  : _credentials = credentials,
        _serverUrl = _normalizeBase(serverUrl) {
    _dio = dio ??
        Dio(BaseOptions(
          baseUrl: _serverUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          contentType: 'application/json',
          responseType: ResponseType.json,
        ));
    final adapter = _dio.httpClientAdapter;
    if (adapter is IOHttpClientAdapter &&
        (ignoreCertificateErrors || httpProxy.trim().isNotEmpty)) {
      adapter.createHttpClient = () {
        final client = HttpClient();
        if (ignoreCertificateErrors) {
          client.badCertificateCallback = (_, __, ___) => true;
        }
        final proxy = httpProxy.trim();
        if (proxy.isNotEmpty) {
          final uri = Uri.tryParse(proxy);
          if (uri != null && uri.host.isNotEmpty) {
            final port = uri.hasPort ? uri.port : 8080;
            client.findProxy = (_) => 'PROXY ${uri.host}:$port';
          }
        }
        return client;
      };
    }
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        // Structured auth header on every request; token empty pre-auth.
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

  /// POST /Items/{Id}/PlaybackInfo. Returns the chosen [MediaSourceInfo]s and
  /// the [PlaybackInfoResponse.playSessionId] to thread into reporting.
  Future<PlaybackInfoResponse> getPlaybackInfo(
    String itemId,
    PlaybackInfoRequest request,
  ) async {
    final resp = await _post(
      '/Items/$itemId/PlaybackInfo',
      data: request.toJson(),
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
    bool? isPlayed,
  }) async {
    final query = <String, dynamic>{
      'SortBy': sortBy,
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
              ])
          .join(','),
      'Recursive': recursive.toString(),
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
      '/Users/${_credentials.userId}/Items',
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
            'Taglines,ExternalUrls',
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
          'SeriesPrimaryImageTag,CommunityRating',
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
          'SeriesPrimaryImageTag,CommunityRating',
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
      if (seriesId != null) 'SeriesId': seriesId,
      'Fields': 'Overview,PrimaryImageAspectRatio,SeriesId,'
          'SeriesPrimaryImageTag',
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /Shows/{SeriesId}/Seasons — the seasons of a series.
  Future<ItemsResult> getSeasons(String seriesId) async {
    final resp = await _get('/Shows/$seriesId/Seasons', queryParameters: {
      'UserId': _credentials.userId,
      'Fields': 'Overview,PrimaryImageAspectRatio',
    });
    return ItemsResult.fromJson(_asMap(resp.data));
  }

  /// GET /Shows/{SeriesId}/Episodes — episodes of a series (optionally a season).
  Future<ItemsResult> getEpisodes(String seriesId, {String? seasonId}) async {
    final query = <String, dynamic>{
      'UserId': _credentials.userId,
      'Fields': 'Overview,PrimaryImageAspectRatio,Chapters',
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
      if (parentId != null) 'ParentId': parentId,
      if (includeItemTypes != null && includeItemTypes.isNotEmpty)
        'IncludeItemTypes': includeItemTypes.join(','),
      'Recursive': 'true',
      'StartIndex': 0,
      'Limit': 500,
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
      if (tag != null) 'tag': tag,
      if (maxHeight != null) 'maxHeight': maxHeight.toString(),
      if (maxWidth != null) 'maxWidth': maxWidth.toString(),
      if (quality != null) 'quality': quality.toString(),
    };
    return _appendQuery('$_serverUrl/Items/$itemId/Images/$type', query);
  }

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
  /// Mirrors the reference player's URL branches (docs/protocol.md §5.1):
  /// external http(s) Path / `.strm` direct link / ordinary item's
  /// DirectStreamUrl with the `/emby` reverse-proxy prefix / self-built
  /// `Static=true` original-file URL. A `TranscodingUrl` is never used.
  ///
  /// [forceStatic] skips every server-supplied URL branch.
  /// [staticStream] is kept for API compatibility; the self-built branch now
  /// always sets `Static=true` (never transcode).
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
    final sourcePath = source.path ?? '';
    final externalHttp =
        sourcePath.startsWith('http://') || sourcePath.startsWith('https://');

    // 1. External http(s) Path: the reference plays it verbatim when the
    //    direct-link switch is on.
    if (!forceStatic && externalHttp && preferDirectLink) {
      return sourcePath;
    }

    // 2. A `.strm` source follows its DirectStreamUrl only when the user
    //    asked for the direct link; otherwise the server proxies it.
    if (!forceStatic &&
        source.isStrm &&
        preferDirectLink &&
        direct != null &&
        direct.isNotEmpty) {
      final base = _absolute(direct);
      final query = <String, String>{};
      // Only our own Emby server may receive the access token (§2.3).
      if (source.addApiKeyToDirectStreamUrl && _isSameServerHost(base)) {
        query['api_key'] = _credentials.token;
      }
      if (playSessionId != null) query['PlaySessionId'] = playSessionId;
      if (startTimeTicks != null) {
        query['StartTimeTicks'] = startTimeTicks.toString();
      }
      return _appendQuery(base, query);
    }

    // 3. Ordinary library item with a DirectStreamUrl: prefix it with the
    //    reference's `/emby` reverse-proxy segment. Using it verbatim used to
    //    land on a non-official `/videos/{id}/original.*` endpoint.
    // An http(s) Path with the direct-link switch off still reaches this
    // branch: only the switch-on case above returns the Path verbatim.
    if (!forceStatic &&
        !source.isStrm &&
        direct != null &&
        direct.isNotEmpty) {
      final base = _embyPrefixed(direct);
      final query = <String, String>{};
      if (source.addApiKeyToDirectStreamUrl && _isSameServerHost(base)) {
        query['api_key'] = _credentials.token;
      }
      if (playSessionId != null) query['PlaySessionId'] = playSessionId;
      if (startTimeTicks != null) {
        query['StartTimeTicks'] = startTimeTicks.toString();
      }
      return _appendQuery(base, query);
    }

    // 4. Self-built official Static=true original-file URL. Never transcode.
    final container = source.container ?? 'mp4';
    final query = <String, String>{
      'Static': 'true',
      'MediaSourceId': source.id,
      'api_key': _credentials.token,
      'DeviceId': _credentials.deviceId,
      // ETag is part of the reference's Static URL template (Tag=%7).
      if (source.etag != null) 'Tag': source.etag!,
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

  /// Absolute URL of a live-TV channel served by the Emby server.
  ///
  /// [source] is the media source Emby opened for the channel: its
  /// `LiveStreamId` names the live stream file the server wrote. When the
  /// server did not open one we fall back to the channel stream route.
  /// The direct link of a channel (its `DirectStreamUrl`) is *not* used here —
  /// that is the "电视直播直链播放" mode.
  String buildLiveChannelStreamUrl(
    String itemId,
    MediaSourceInfo source, {
    String? playSessionId,
  }) {
    final liveStreamId = source.liveStreamId;
    final container = (source.container ?? 'ts').toLowerCase();
    final base = liveStreamId != null && liveStreamId.isNotEmpty
        ? '$_serverUrl/LiveTv/LiveStreamFiles/$liveStreamId/stream.$container'
        : '$_serverUrl/LiveTv/Channels/$itemId/stream';
    return _appendQuery(base, {
      'api_key': _credentials.token,
      'DeviceId': _credentials.deviceId,
      if (source.id.isNotEmpty) 'MediaSourceId': source.id,
      if (playSessionId != null) 'PlaySessionId': playSessionId,
    });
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

  // --- internals -------------------------------------------------------------

  Future<Response<dynamic>> _post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      return await _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
    } on DioException catch (e) {
      throw EmbyApiException(
        e.message ?? 'request failed',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<Response<dynamic>> _delete(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      return await _dio.delete(path, queryParameters: queryParameters);
    } on DioException catch (e) {
      throw EmbyApiException(
        e.message ?? 'request failed',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Future<Response<dynamic>> _get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      return await _dio.get<dynamic>(path, queryParameters: queryParameters);
    } on DioException catch (e) {
      throw EmbyApiException(
        e.message ?? 'request failed',
        statusCode: e.response?.statusCode,
      );
    }
  }

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw EmbyApiException('unexpected response shape: ${data.runtimeType}');
  }

  /// Whether [url] points at this client's Emby server: host plus normalized
  /// port (http=80, https=443 when omitted) must match.
  bool _isSameServerHost(String url) {
    final target = Uri.tryParse(url);
    final server = Uri.tryParse(_serverUrl);
    if (target == null || server == null || target.host.isEmpty) return false;
    return target.host.toLowerCase() == server.host.toLowerCase() &&
        _effectivePort(target) == _effectivePort(server);
  }

  static int _effectivePort(Uri uri) => uri.hasPort
      ? uri.port
      : (uri.scheme.toLowerCase() == 'https' ? 443 : 80);

  /// `serverUrl + "/emby" + DirectStreamUrl` — the reference player's
  /// `%1/emby%2` template (docs/protocol.md §5.1). Avoids duplicating `/emby`
  /// when the configured server URL already ends with it, and inserts the
  /// segment after the origin when the server returned an absolute URL.
  String _embyPrefixed(String urlOrPath) {
    final base = _serverUrl.replaceAll(RegExp(r'/+$'), '');
    final baseHasEmby = base.toLowerCase().endsWith('/emby');
    final isAbsolute = urlOrPath.startsWith('http://') ||
        urlOrPath.startsWith('https://');
    if (isAbsolute) {
      // Third-party absolute URLs (CDN / tuner) are not behind the Emby
      // reverse proxy; the reference only prefixes same-server paths.
      if (!_isSameServerHost(urlOrPath)) return urlOrPath;
      final parsed = Uri.tryParse(urlOrPath);
      if (parsed == null || parsed.host.isEmpty) return urlOrPath;
      final origin = parsed.origin;
      if (!urlOrPath.startsWith(origin)) return urlOrPath;
      var rest = urlOrPath.substring(origin.length);
      final lower = rest.toLowerCase();
      if (baseHasEmby ||
          lower.startsWith('/emby/') ||
          lower == '/emby' ||
          lower.startsWith('/emby?')) {
        return urlOrPath;
      }
      if (!rest.startsWith('/')) rest = '/$rest';
      return '$origin/emby$rest';
    }
    final path = urlOrPath.startsWith('/') ? urlOrPath : '/$urlOrPath';
    return '$base${baseHasEmby ? '' : '/emby'}$path';
  }

  /// Make a possibly-relative server path absolute against the base URL.
  String _absolute(String urlOrPath) {
    if (urlOrPath.startsWith('http://') || urlOrPath.startsWith('https://')) {
      return urlOrPath;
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
