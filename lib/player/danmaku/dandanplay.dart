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
import '../../core/storage/pref.dart';
import '../../features/servers/server_address.dart' show parseServerAddress;
import 'danmaku_stage.dart';

typedef DanmakuAnime = ({int id, String title, String type});

/// `X-Signature` of a dandanplay request: Base64(SHA-256(appId + timestamp + path + appSecret)).
String dandanplaySignature(
  String appId,
  int timestamp,
  String path,
  String appSecret,
) => base64.encode(
  sha256.convert(utf8.encode('$appId$timestamp$path$appSecret')).bytes,
);

const defaultDanmakuUrl = 'https://api.dandanplay.net';
final prefDanmakuSources = Pref<List<dynamic>>('danmaku.sources', const [
  {'url': defaultDanmakuUrl, 'enabled': true},
]);
final prefDanmakuConvert = Pref('danmaku.chConvert', 0);
final prefDanmakuExact = Pref('danmaku.exact', false);
final prefDanmakuHeat = Pref('danmaku.heat', true);
final prefDanmakuRemember = Pref('danmaku.remember', true);

typedef DanmakuSource = ({String url, bool enabled});

String? danmakuUrl(String text) {
  final trimmed = text.trim();
  if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(trimmed)) {
    return null;
  }
  final address = parseServerAddress(trimmed);
  if (address == null || address.host.contains('%')) return null;
  return address.toString().replaceFirst(RegExp(r'/api/v2$'), '');
}

List<DanmakuSource> danmakuSources(List<dynamic> stored) {
  final seen = <String>{};
  final sources = <DanmakuSource>[];
  for (final entry in stored) {
    if (entry case {'url': final String raw, 'enabled': final bool enabled}) {
      final url = danmakuUrl(raw);
      if (url != null && seen.add(url)) {
        sources.add((url: url, enabled: enabled));
      }
    }
  }
  return sources;
}

Future<void> clearDanmakuMatches(Box<Object?> state) => state.deleteAll(
  state.keys
      .whereType<String>()
      .where((key) => key.startsWith('danmaku.match.'))
      .toList(),
);

class DandanplayClient {
  DandanplayClient({
    required this.appId,
    required this.appSecret,
    String baseUrl = defaultDanmakuUrl,
    List<String>? sources,
    this.chConvert = 0,
    Dio? dio,
  }) : _signedBase = baseUrl,
       _sources = sources ?? [baseUrl],
       _ownsDio = dio == null,
       _dio =
           dio ??
           businessDio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 30),
             ),
           );

  final String appId;
  final String appSecret;
  final Dio _dio;
  final bool _ownsDio;

  void close() {
    if (_ownsDio) _dio.close(force: true);
  }

  final List<String> _sources;
  final String _signedBase;
  final int chConvert;

  bool get hasSources => _sources.isNotEmpty;
  bool get needsCredentials =>
      _sources.every((url) => url == _signedBase) && !_hasKeys;
  bool get _hasKeys => appId.isNotEmpty && appSecret.isNotEmpty;

  /// Only the original service receives signed headers. Compatible servers can
  /// also work without an account. A malformed or empty reply tries the next URL.
  Future<List<T>> _request<T>(
    String path,
    Map<String, Object>? query,
    List<T> Function(Map<String, dynamic>) parse, {
    Map<String, Object>? data,
  }) async {
    var empty = false;
    for (final url in _sources) {
      final signed = url == _signedBase;
      if (signed && !_hasKeys) continue;
      final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      try {
        final response = await _dio.request<Map<String, dynamic>>(
          '$url$path',
          queryParameters: query,
          data: data,
          options: Options(
            method: data == null ? 'GET' : 'POST',
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'Seal Player v$appVersion',
              if (signed) ...{
                'X-AppId': appId,
                'X-Timestamp': '$timestamp',
                'X-Signature': dandanplaySignature(
                  appId,
                  timestamp,
                  path,
                  appSecret,
                ),
              },
            },
          ),
        );
        final body = response.data;
        if (body == null || body['success'] == false) continue;
        final entries = parse(body);
        if (entries.isNotEmpty) return entries;
        empty = true;
      } on Object catch (error) {
        if (!empty && url == _sources.last) rethrow;
        AppLog.error('Danmaku source failed', error);
      }
    }
    if (empty) return [];
    throw StateError('No danmaku source responded');
  }

  Future<({int episodeId, String title})?> match(
    String name,
    String hash,
    int size,
    int seconds,
  ) async {
    final matches = await _request(
      '/api/v2/match',
      null,
      (body) => [
        if (body case {
          'isMatched': true,
          'matches': [
            {'episodeId': final int id, 'animeTitle': final String title},
          ],
        })
          (episodeId: id, title: title),
      ],
      data: {
        'fileName': name,
        'fileHash': hash,
        'fileSize': size,
        'videoDuration': seconds,
        'matchMode': 'hashOnly',
      },
    );
    return matches.firstOrNull;
  }

  Future<List<DanmakuAnime>> searchAnime(String keyword) => _request(
    '/api/v2/search/anime',
    {'keyword': keyword},
    (body) => [
      for (final anime in body['animes'] as List)
        (
          id: (anime['animeId'] as num).toInt(),
          title: '${anime['animeTitle'] ?? ''}',
          type: '${anime['typeDescription'] ?? ''}',
        ),
    ],
  );

  Future<List<({int id, String number})>> episodes(int animeId) => _request(
    '/api/v2/bangumi/$animeId',
    null,
    (body) => [
      for (final episode in body['bangumi']['episodes'] as List)
        (
          id: (episode['episodeId'] as num).toInt(),
          number: '${episode['episodeNumber'] ?? ''}',
        ),
    ],
  );

  Future<List<DanmakuComment>> comments(int episodeId) => _request(
    '/api/v2/comment/$episodeId',
    {'withRelated': 'true', 'chConvert': chConvert.clamp(0, 2)},
    (body) => [
      for (final comment in body['comments'] as List)
        ?DanmakuComment.fromJson(comment as Map<String, dynamic>),
    ],
  );
}

enum DanmakuStatus {
  off,
  noSources,
  needsCredentials,
  loading,
  loaded,
  notFound,
  failed,
}

/// Finds and holds the comments for the item being played.
class DanmakuLoader extends ChangeNotifier {
  DanmakuLoader(this._state, [this.account]);
  final String? account;

  /// Remembers which anime the user matched to a series.
  final Box<Object?> _state;

  DandanplayClient? _client;
  DandanplayClient? get client => _client;
  set client(DandanplayClient? value) {
    if (identical(_client, value)) return;
    _client?.close();
    _client = value;
  }

  DanmakuStatus status = DanmakuStatus.off;
  List<DanmakuComment> comments = const [];

  /// Title of the matched anime, for display.
  String? matched;
  BaseItem? _item;
  int _generation = 0;
  CancelToken? _fingerprint;

  // One anime on dandanplay is one season of a series on Emby.
  String _key(BaseItem item) =>
      'danmaku.match.${account == null ? '' : '${Uri.encodeComponent(account!)}|'}${item.seriesId ?? item.id}.${item.seasonId ?? ''}';

  @override
  void dispose() {
    _fingerprint?.cancel();
    _generation++;
    client = null;
    super.dispose();
  }

  void clear() {
    _fingerprint?.cancel();
    _generation++;
    _item = null;
    comments = const [];
    matched = null;
    status = DanmakuStatus.off;
    notifyListeners();
  }

  /// Loads the comments for [item]: from the anime remembered for its series, else from the
  /// first search result for its title.
  Future<void> load(
    BaseItem item, {
    Future<({String hash, int size})?> Function(CancelToken)? fingerprint,
    int seconds = 0,
  }) => _run(item, (client) async {
    final saved = prefDanmakuRemember.read(_state)
        ? _state.get(_key(item))
        : null;
    if (saved is String) {
      final separator = saved.indexOf('|');
      final id = separator > 0
          ? int.tryParse(saved.substring(0, separator))
          : null;
      if (id != null) {
        return (id: id, episodeId: null, title: saved.substring(separator + 1));
      }
    }
    if (fingerprint != null && prefDanmakuExact.read(_state)) {
      final generation = _generation;
      try {
        final file = await fingerprint(_fingerprint = CancelToken());
        if (generation != _generation) return null;
        if (file != null) {
          final result = await client.match(
            item.name,
            file.hash,
            file.size,
            seconds,
          );
          if (result != null) {
            return (id: null, episodeId: result.episodeId, title: result.title);
          }
        }
      } on Object {
        // Range support and a hash database are optional. Title lookup works without either.
      }
      if (generation != _generation) return null;
    }
    final anime = (await client.searchAnime(
      item.seriesName ?? item.name,
    )).firstOrNull;
    return anime == null
        ? null
        : (id: anime.id, episodeId: null, title: anime.title);
  });

  /// Uses [anime] for this item, optionally saving it for the season.
  Future<void> choose(DanmakuAnime anime) async {
    final item = _item;
    if (item == null) return;
    if (prefDanmakuRemember.read(_state)) {
      final generation = _generation;
      await _state.put(_key(item), '${anime.id}|${anime.title}');
      if (generation != _generation) return;
    }
    await _run(
      item,
      (_) async => (id: anime.id, episodeId: null, title: anime.title),
    );
  }

  Future<void> _run(
    BaseItem item,
    Future<({int? id, int? episodeId, String title})?> Function(
      DandanplayClient client,
    )
    find,
  ) async {
    _fingerprint?.cancel();
    final generation = ++_generation;
    final client = this.client;
    _item = item;
    comments = const [];
    matched = null;
    status = client == null
        ? DanmakuStatus.needsCredentials
        : !client.hasSources
        ? DanmakuStatus.noSources
        : client.needsCredentials
        ? DanmakuStatus.needsCredentials
        : DanmakuStatus.loading;
    notifyListeners();
    if (client == null || status != DanmakuStatus.loading) return;
    try {
      final anime = await find(client);
      if (generation != _generation) return;
      final episodeId = anime == null
          ? null
          : anime.episodeId ??
                matchEpisodeId(
                  await client.episodes(anime.id!),
                  item.type == 'Episode' ? item.indexNumber : null,
                );
      if (generation != _generation) return;
      final loaded = episodeId == null
          ? const <DanmakuComment>[]
          : await client.comments(episodeId);
      if (generation != _generation) return;
      matched = anime?.title;
      comments = loaded;
      status = episodeId == null
          ? DanmakuStatus.notFound
          : DanmakuStatus.loaded;
    } on Object catch (error) {
      if (generation != _generation) return;
      AppLog.error('could not load danmaku', error);
      status = DanmakuStatus.failed;
    }
    notifyListeners();
  }
}
