// Loads danmaku for what is playing from dandanplay (api.dandanplay.net).
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/log/app_log.dart';
import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart' show appVersion;
import 'danmaku_stage.dart';

typedef DanmakuAnime = ({int id, String title, String type});

/// `X-Signature` of a dandanplay request: Base64(SHA-256(appId + timestamp + path + appSecret)).
String dandanplaySignature(String appId, int timestamp, String path, String appSecret) =>
    base64.encode(sha256.convert(utf8.encode('$appId$timestamp$path$appSecret')).bytes);

class DandanplayClient {
  DandanplayClient({required this.appId, required this.appSecret, String baseUrl = 'https://api.dandanplay.net', Dio? dio})
      : _dio = dio ??
            businessDio(BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
            ));

  final String appId;
  final String appSecret;
  final Dio _dio;

  Future<Map<String, dynamic>> _get(String path, [Map<String, Object>? query]) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final response = await _dio.get<Map<String, dynamic>>(
      path,
      queryParameters: query,
      options: Options(headers: {
        'Accept': 'application/json',
        'User-Agent': 'Seal Player v$appVersion',
        'X-AppId': appId,
        'X-Timestamp': '$timestamp',
        'X-Signature': dandanplaySignature(appId, timestamp, path, appSecret),
      }),
    );
    final body = response.data ?? const {};
    if (body['success'] == false) throw StateError('${body['errorMessage'] ?? 'dandanplay error'}');
    return body;
  }

  Future<List<DanmakuAnime>> searchAnime(String keyword) async {
    final body = await _get('/api/v2/search/anime', {'keyword': keyword});
    return [
      for (final anime in body['animes'] as List<dynamic>? ?? const [])
        (
          id: (anime['animeId'] as num).toInt(),
          title: '${anime['animeTitle'] ?? ''}',
          type: '${anime['typeDescription'] ?? ''}',
        ),
    ];
  }

  Future<List<({int id, String number})>> episodes(int animeId) async {
    final body = await _get('/api/v2/bangumi/$animeId');
    final bangumi = body['bangumi'] as Map<String, dynamic>? ?? const {};
    return [
      for (final episode in bangumi['episodes'] as List<dynamic>? ?? const [])
        (id: (episode['episodeId'] as num).toInt(), number: '${episode['episodeNumber'] ?? ''}'),
    ];
  }

  /// Includes comments dandanplay collects from other sites for the same episode.
  Future<List<DanmakuComment>> comments(int episodeId) async {
    final body = await _get('/api/v2/comment/$episodeId', {'withRelated': 'true'});
    return [
      for (final comment in body['comments'] as List<dynamic>? ?? const [])
        ?DanmakuComment.fromJson(comment as Map<String, dynamic>),
    ];
  }
}

enum DanmakuStatus { off, needsCredentials, loading, loaded, notFound, failed }

/// Finds and holds the comments for the item being played.
class DanmakuLoader extends ChangeNotifier {
  DanmakuLoader(this._state, [this.account]);
  final String? account;

  /// Remembers which anime the user matched to a series.
  final Box<Object?> _state;

  DandanplayClient? client;
  DanmakuStatus status = DanmakuStatus.off;
  List<DanmakuComment> comments = const [];

  /// Title of the matched anime, for display.
  String? matched;
  BaseItem? _item;
  int _generation = 0;

  // One anime on dandanplay is one season of a series on Emby.
  String _key(BaseItem item) => 'danmaku.match.${account == null ? '' : '${Uri.encodeComponent(account!)}|'}${item.seriesId ?? item.id}.${item.seasonId ?? ''}';

  void clear() {
    _generation++;
    comments = const [];
    matched = null;
    status = DanmakuStatus.off;
    notifyListeners();
  }

  /// Loads the comments for [item]: from the anime remembered for its series, else from the
  /// first search result for its title.
  Future<void> load(BaseItem item) => _run(item, (client) async {
        final saved = _state.get(_key(item));
        if (saved is String) {
          final separator = saved.indexOf('|');
          return (id: int.parse(saved.substring(0, separator)), title: saved.substring(separator + 1), type: '');
        }
        return (await client.searchAnime(item.seriesName ?? item.name)).firstOrNull;
      });

  /// Uses [anime] for the current item and remembers it for the rest of the series.
  Future<void> choose(DanmakuAnime anime) async {
    final item = _item;
    if (item == null) return;
    await _state.put(_key(item), '${anime.id}|${anime.title}');
    await load(item);
  }

  Future<void> _run(BaseItem item, Future<DanmakuAnime?> Function(DandanplayClient client) find) async {
    final generation = ++_generation;
    final client = this.client;
    _item = item;
    comments = const [];
    matched = null;
    status = client == null ? DanmakuStatus.needsCredentials : DanmakuStatus.loading;
    notifyListeners();
    if (client == null) return;
    try {
      final anime = await find(client);
      final episodeId = anime == null
          ? null
          : matchEpisodeId(await client.episodes(anime.id), item.type == 'Episode' ? item.indexNumber : null);
      final loaded = episodeId == null ? const <DanmakuComment>[] : await client.comments(episodeId);
      if (generation != _generation) return;
      matched = anime?.title;
      comments = loaded;
      status = episodeId == null ? DanmakuStatus.notFound : DanmakuStatus.loaded;
    } on Object catch (error) {
      if (generation != _generation) return;
      AppLog.error('could not load danmaku', error);
      status = DanmakuStatus.failed;
    }
    notifyListeners();
  }
}
