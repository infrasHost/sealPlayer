// Trakt: sign in with a device code, and add what the user watched to their Trakt history.
// Signed in means on; there is no separate switch.
import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/log/app_log.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/secret.dart';

/// The user's own Trakt application (trakt.tv/oauth/applications).
final secretTraktClientId = Secret('trakt.clientId');

/// Only applications created before Trakt dropped the secret for the device flow need it.
final secretTraktClientSecret = Secret('trakt.clientSecret');

/// JSON: access, refresh, expires (milliseconds since the epoch), username.
final secretTraktToken = Secret('trakt.token');

const _api = 'https://api.trakt.tv';
const _auth = 'https://auth.trakt.tv';
const _queueKey = 'trakt.queue';

/// Entries kept while Trakt cannot be reached. The oldest go first when it is full.
const traktQueueLimit = 200;

/// Trakt's ids from Emby's provider ids, whose key spelling varies by metadata plugin.
Map<String, Object> traktIds(Map<String, String> providerIds) {
  const numeric = {'tmdb': 'tmdb', 'themoviedb': 'tmdb', 'tvdb': 'tvdb', 'trakt': 'trakt'};
  final ids = <String, Object>{};
  for (final MapEntry(:key, :value) in providerIds.entries) {
    final name = numeric[key.toLowerCase()], number = int.tryParse(value);
    if (key.toLowerCase() == 'imdb' && value.isNotEmpty) ids['imdb'] = value;
    if (name != null && number != null) ids[name] = number;
  }
  return ids;
}

/// Second precision in UTC, the form Trakt documents for `watched_at`.
String _stamp(DateTime time) => '${time.toUtc().toIso8601String().split('.').first}.000Z';

/// One entry of a `POST /sync/history` body and the list it belongs to. Null when Emby has
/// no id for [item] that Trakt knows.
///
/// An episode without ids of its own is found through its show: pass the [series] item.
({String kind, Map<String, Object?> entry})? traktEntry(BaseItem item, DateTime watchedAt, {BaseItem? series}) {
  final ids = traktIds(item.providerIds);
  final at = _stamp(watchedAt);
  final kind = switch (item.type) { 'Movie' => 'movies', 'Series' => 'shows', 'Episode' => 'episodes', _ => null };
  if (kind == null) return null;
  if (ids.isNotEmpty) return (kind: kind, entry: {'ids': ids, 'watched_at': at});
  final showIds = traktIds(series?.providerIds ?? const {});
  final season = item.parentIndexNumber, number = item.indexNumber;
  if (kind != 'episodes' || showIds.isEmpty || season == null || number == null) return null;
  return (
    kind: 'shows',
    entry: {
      'ids': showIds,
      'seasons': [
        {
          'number': season,
          'episodes': [
            {'number': number, 'watched_at': at},
          ],
        },
      ],
    },
  );
}

/// The `POST /sync/history` body for everything in [queue].
Map<String, List<Object?>> traktHistoryBody(List<Map<String, Object?>> queue) {
  final body = <String, List<Object?>>{};
  for (final queued in queue) {
    (body[queued['kind'] as String] ??= []).add(queued['entry']);
  }
  return body;
}

/// What the user types in the browser, and what the app polls with.
typedef TraktDeviceCode = ({String deviceCode, String userCode, String url, int interval, int expiresIn});

/// How a sign-in attempt ended.
enum TraktSignIn { done, denied, expired, cancelled }

typedef TraktState = ({bool signedIn, String username, int pending});

final traktProvider = NotifierProvider<TraktNotifier, TraktState>(TraktNotifier.new);

/// The HTTP client for Trakt. A provider so that tests can answer in Trakt's place.
final traktDioProvider = Provider(
  (ref) => Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    contentType: 'application/json',
    // Statuses carry the answer (pending, denied, expired...), so none of them throws.
    validateStatus: (status) => true,
    headers: {'User-Agent': 'SealPlayer/$appVersion', 'trakt-api-version': '2'},
  )),
);

class TraktNotifier extends Notifier<TraktState> {
  /// One flush at a time, whichever instance starts it.
  static Future<void>? _flushing;

  Dio get _dio => ref.read(traktDioProvider);

  @override
  TraktState build() {
    // Read, not watched: this notifier is the only writer of the token and keeps [state] in
    // step itself, so it is never rebuilt in the middle of one of its own requests.
    final token = _token(ref.read(secretTraktToken.provider));
    final pending = _queue().length;
    // What could not be sent last time goes out at startup.
    if (token != null && pending > 0) Future.microtask(flush);
    return (signedIn: token != null, username: token?['username'] as String? ?? '', pending: pending);
  }

  static Map<String, dynamic>? _token(String stored) {
    try {
      final token = jsonDecode(stored);
      return token is Map<String, dynamic> && token['access'] is String ? token : null;
    } on FormatException {
      return null;
    }
  }

  String get _clientId => ref.read(secretTraktClientId.provider);

  Map<String, String> get _secret {
    final secret = ref.read(secretTraktClientSecret.provider);
    return {if (secret.isNotEmpty) 'client_secret': secret};
  }

  Options _options([String? accessToken]) => Options(headers: {
        'trakt-api-key': _clientId,
        if (accessToken != null) 'Authorization': 'Bearer $accessToken',
      });

  /// Keeps the tokens of a token response, or forgets them when [response] is null.
  Future<Map<String, dynamic>?> _storeToken(Object? response, {String? username}) async {
    Map<String, dynamic>? token;
    if (response is Map<String, dynamic>) {
      final created = (response['created_at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
      token = {
        'access': response['access_token'] as String,
        'refresh': response['refresh_token'] as String? ?? '',
        'expires': (created + ((response['expires_in'] as num?)?.toInt() ?? 0)) * 1000,
        'username': username ?? state.username,
      };
    }
    state = (signedIn: token != null, username: token?['username'] as String? ?? '', pending: state.pending);
    await ref.read(secretTraktToken.provider.notifier).set(token == null ? '' : jsonEncode(token));
    return token;
  }

  // --- Sign-in ------------------------------------------------------------------

  /// Asks Trakt for a code the user confirms in a browser.
  Future<TraktDeviceCode> requestCode() async {
    final response = await _dio.post<dynamic>(
      '$_auth/oauth/device/code',
      data: {'client_id': _clientId},
      options: _options(),
    );
    final json = response.data;
    if (response.statusCode != 200 || json is! Map<String, dynamic>) {
      throw TraktException(response.statusCode);
    }
    return (
      deviceCode: json['device_code'] as String,
      userCode: json['user_code'] as String,
      url: json['verification_url'] as String,
      interval: (json['interval'] as num?)?.toInt() ?? 5,
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 600,
    );
  }

  /// Polls until the user confirmed [code] in the browser, refused, or the code ran out.
  /// Stops early once [cancelled] returns true.
  Future<TraktSignIn> waitForApproval(TraktDeviceCode code, {required bool Function() cancelled}) async {
    var interval = code.interval;
    final deadline = DateTime.now().add(Duration(seconds: code.expiresIn));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(Duration(seconds: interval));
      if (cancelled()) return TraktSignIn.cancelled;
      final response = await _dio.post<dynamic>(
        '$_auth/oauth/device/token',
        data: {'code': code.deviceCode, 'client_id': _clientId, ..._secret},
        options: _options(),
      );
      switch (response.statusCode) {
        case 200:
          final access = (response.data as Map<String, dynamic>)['access_token'] as String;
          await _storeToken(response.data, username: await _username(access));
          // What was watched while signed out of a lapsed session goes out now.
          unawaited(flush());
          return TraktSignIn.done;
        case 400:
          continue;
        case 429:
          interval++;
        case 410:
          return TraktSignIn.expired;
        case 404 || 409 || 418:
          return TraktSignIn.denied;
        default:
          throw TraktException(response.statusCode);
      }
    }
    return TraktSignIn.expired;
  }

  /// The account name, for the settings page only. Empty when it cannot be read.
  Future<String> _username(String accessToken) async {
    try {
      final response = await _dio.get<dynamic>('$_api/users/me', options: _options(accessToken));
      final data = response.data;
      return data is Map<String, dynamic> ? data['username'] as String? ?? '' : '';
    } on DioException {
      return '';
    }
  }

  /// Forgets the tokens here and asks Trakt to revoke them. The queue stays for the next
  /// sign-in.
  Future<void> signOut() async {
    final token = _token(ref.read(secretTraktToken.provider));
    await _storeToken(null);
    if (token == null) return;
    try {
      await _dio.post<dynamic>(
        '$_auth/oauth/revoke',
        data: {'token': token['access'], 'client_id': _clientId, ..._secret},
        options: _options(),
      );
    } on DioException catch (error) {
      AppLog.error('trakt: could not revoke the token', error);
    }
  }

  // --- History ------------------------------------------------------------------

  List<Map<String, Object?>> _queue() {
    final stored = ref.read(stateBoxProvider).get(_queueKey);
    if (stored is! String) return [];
    try {
      return [for (final entry in jsonDecode(stored) as List<dynamic>) (entry as Map).cast<String, Object?>()];
    } on Object {
      return [];
    }
  }

  void _saveQueue(List<Map<String, Object?>> queue) {
    final kept = queue.length > traktQueueLimit ? queue.sublist(queue.length - traktQueueLimit) : queue;
    ref.read(stateBoxProvider).put(_queueKey, jsonEncode(kept));
    state = (signedIn: state.signedIn, username: state.username, pending: kept.length);
  }

  /// Adds [item] to the Trakt history as watched now. Does nothing when signed out, and logs
  /// when Emby has no id for the item that Trakt knows.
  Future<void> watched(BaseItem item) async {
    if (!state.signedIn) return;
    try {
      final now = DateTime.now();
      var entry = traktEntry(item, now);
      if (entry == null && item.type == 'Episode' && item.seriesId != null) {
        final series = await ref.read(embyProvider)?.getItem(item.seriesId!);
        entry = traktEntry(item, now, series: series);
      }
      if (entry == null) {
        AppLog.info('trakt: no usable id for ${item.type} ${item.id}, not synced');
        return;
      }
      _saveQueue([..._queue(), {'kind': entry.kind, 'entry': entry.entry}]);
      await flush();
    } on Object catch (error, stack) {
      AppLog.error('trakt: could not record a watched item', error, stack);
    }
  }

  /// Sends everything in the queue in one request. What Trakt cannot reach stays queued.
  Future<void> flush() => _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    final queue = _queue();
    if (queue.isEmpty) return;
    try {
      final response = await _authorized(
        (access) => _dio.post<dynamic>('$_api/sync/history', data: traktHistoryBody(queue), options: _options(access)),
      );
      final status = response?.statusCode;
      if (status == null) return;
      if (status >= 200 && status < 300) {
        final data = response!.data;
        final missing = data is Map ? data['not_found'] : null;
        final missed = missing is Map && missing.values.any((list) => list is List && list.isNotEmpty);
        if (missed) AppLog.info('trakt: some items were not found: ${jsonEncode(missing)}');
      } else if (status == 400 || status == 422) {
        // Trakt refuses this body and always will; keeping it would block everything after it.
        AppLog.error('trakt: sync refused with $status, ${queue.length} dropped');
      } else {
        // Sign-in, client id, rate limit or a server fault: all can be put right later.
        AppLog.info('trakt: sync answered $status, ${queue.length} kept for later');
        return;
      }
      // Entries added while the request ran stay, and go out next: nothing else would send
      // them before the next watched item. Matched by content, since a full queue has dropped
      // its oldest entries in the meantime.
      final sent = {for (final entry in queue) jsonEncode(entry)};
      final rest = [
        for (final entry in _queue())
          if (!sent.contains(jsonEncode(entry))) entry,
      ];
      _saveQueue(rest);
      if (rest.isNotEmpty) await _flush();
    } on DioException catch (error) {
      AppLog.info('trakt: unreachable (${error.type.name}), ${queue.length} kept for later');
    }
  }

  /// Runs [send] with a valid access token, refreshing it first when it is about to run out
  /// and once more when Trakt answers 401. Null when signed out.
  Future<Response<dynamic>?> _authorized(Future<Response<dynamic>> Function(String access) send) async {
    var token = _token(ref.read(secretTraktToken.provider));
    if (token == null) return null;
    final expires = DateTime.fromMillisecondsSinceEpoch((token['expires'] as num?)?.toInt() ?? 0);
    if (expires.difference(DateTime.now()) < const Duration(hours: 1)) token = await _refresh(token);
    if (token == null) return null;
    final response = await send(token['access'] as String);
    if (response.statusCode != 401) return response;
    token = await _refresh(token);
    return token == null ? response : send(token['access'] as String);
  }

  /// A refresh token works once: the answer replaces both tokens. When Trakt refuses it, the
  /// user has to sign in again, so the tokens are dropped and the settings page shows that.
  Future<Map<String, dynamic>?> _refresh(Map<String, dynamic> token) async {
    final response = await _dio.post<dynamic>(
      '$_auth/oauth/token',
      data: {
        'grant_type': 'refresh_token',
        'refresh_token': token['refresh'],
        'client_id': _clientId,
        'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob',
        ..._secret,
      },
      options: _options(),
    );
    final status = response.statusCode ?? 0;
    if (status == 200) return _storeToken(response.data);
    if (status == 400 || status == 401) {
      AppLog.error('trakt: the sign-in is no longer valid ($status), sign in again');
      await _storeToken(null);
    }
    return null;
  }
}

class TraktException implements Exception {
  TraktException(this.statusCode);
  final int? statusCode;

  @override
  String toString() => 'Trakt answered $statusCode';
}
