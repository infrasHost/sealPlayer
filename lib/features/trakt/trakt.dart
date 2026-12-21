// Trakt: sign in through the browser (PKCE) or with a device code, and add what the user
// watched to their Trakt history.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/emby/models/base_item.dart';
import '../../core/emby/emby_client.dart';
import '../../core/log/app_log.dart';
import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/secret.dart';
import '../../core/storage/pref.dart';

final prefTraktEnabled = Pref('trakt.enabled', true);

/// Client ID baked in at build time with `--dart-define=TRAKT_CLIENT_ID=...`. Empty when the
/// build has none, and then sign-in stays disabled.
const traktClientId = String.fromEnvironment('TRAKT_CLIENT_ID');

/// Overrides [traktClientId]: the ID the stored token was issued to, and a stand-in for a
/// build without one (tests, local runs).
final secretTraktClientId = Secret('trakt.clientId');

/// The build ID behind a provider, so tests can stand in for another build.
final traktBuildClientIdProvider = Provider((ref) => traktClientId);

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
enum TraktSignIn { done, denied, expired, cancelled, unavailable }

/// What the loopback page carried back. [error] is Trakt's own code, or `state` when the
/// answer did not belong to this attempt.
typedef TraktCallback = ({String? code, String? error});

/// 64 characters from PKCE's unreserved set, so the exchange needs nothing else secret.
String codeVerifier([Random? random]) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
  final source = random ?? Random.secure();
  return String.fromCharCodes(
    Iterable.generate(64, (_) => alphabet.codeUnitAt(source.nextInt(alphabet.length))),
  );
}

/// S256, the only method Trakt accepts.
String codeChallenge(String verifier) =>
    base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');

const _redirectPort = 45873;

/// Must be registered exactly like this on the Trakt application.
String redirectUri(int port) => 'http://127.0.0.1:$port/callback';

Uri authorizeUrl({
  required String clientId,
  required String redirect,
  required String challenge,
  required String state,
}) =>
    Uri.parse('$_auth/oauth/authorize').replace(queryParameters: {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirect,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
    });

/// A code is only usable when it comes back with the state this attempt started with.
TraktCallback parseCallback(Uri uri, String state) {
  final query = uri.queryParameters;
  if (query['state'] != state) return (code: null, error: 'state');
  return (code: query['code'], error: query['error']);
}

/// The page the browser lands on. The exchange is still running when it is sent, so it must not claim success.
String callbackPage(bool success) => '''
<!doctype html>
<meta charset="utf-8">
<title>Seal Player</title>
<style>
  body { margin: 4rem; font: 16px/1.6 "Segoe UI", sans-serif; background: #1f1f1f; color: #e6e6e6; }
</style>
<p>${success ? 'Trakt answered Seal Player.' : 'Signing in to Trakt did not finish.'}</p>
<p>You can close this tab and return to Seal Player.</p>
''';

typedef TraktState = ({bool signedIn, String username, int pending});

final traktProvider = NotifierProvider<TraktNotifier, TraktState>(TraktNotifier.new);

/// The HTTP client for Trakt. A provider so that tests can answer in Trakt's place.
final traktDioProvider = Provider(
  (ref) => businessDio(BaseOptions(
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
    ref.listen(prefTraktEnabled.provider, (_, on) {
      if (on && state.signedIn) unawaited(flush());
    });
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

  /// The ID a new sign-in uses: the build value, or the stored one in builds and tests
  /// that have none.
  String get _signInClientId {
    final build = ref.read(traktBuildClientIdProvider);
    return build.isNotEmpty ? build : ref.read(secretTraktClientId.provider);
  }

  /// The ID the stored token was issued to. A build carrying another ID must not end an
  /// existing sign-in, so refresh and revoke keep using it; the next sign-in replaces it.
  String get _tokenClientId {
    final stored = ref.read(secretTraktClientId.provider);
    return stored.isNotEmpty ? stored : ref.read(traktBuildClientIdProvider);
  }

  /// The loopback listener of the running browser sign-in, so cancelling can end its wait.
  HttpServer? _pending;

  /// Completes when the user closes the dialog, also while the listener is still binding.
  Completer<void>? _cancelWait;

  Options _options([String? accessToken, String? clientId]) => Options(headers: {
        'trakt-api-key': clientId ?? _tokenClientId,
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

  /// Signs in on Trakt's own page in the browser. The answer comes back to a loopback
  /// listener that exists only for this attempt, and the exchange proves it with PKCE.
  Future<TraktSignIn> signInWithBrowser({Future<void> Function(Uri)? open, int port = _redirectPort}) async {
    final clientId = _signInClientId;
    if (clientId.isEmpty) return TraktSignIn.unavailable;
    // Before the bind: the dialog can already close while the listener is still coming up.
    final cancelled = Completer<void>();
    _cancelWait = cancelled;
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      if (_cancelWait == cancelled) _cancelWait = null;
      return TraktSignIn.unavailable;
    }
    if (cancelled.isCompleted) {
      await server.close(force: true);
      return TraktSignIn.cancelled;
    }
    final verifier = codeVerifier();
    final state = codeVerifier();
    final redirect = redirectUri(server.port);
    _pending = server;
    try {
      await (open ?? _openBrowser)(
        authorizeUrl(clientId: clientId, redirect: redirect, challenge: codeChallenge(verifier), state: state),
      );
      final callback = await _awaitCallback(server, state);
      if (callback == null) return TraktSignIn.cancelled;
      if (callback.code == null) {
        return callback.error == 'access_denied' ? TraktSignIn.denied : TraktSignIn.expired;
      }
      return _exchange(callback.code!, verifier, redirect, clientId);
    } on TimeoutException {
      return TraktSignIn.expired;
    } finally {
      _pending = null;
      if (_cancelWait == cancelled) _cancelWait = null;
      await server.close(force: true);
    }
  }

  /// Ends the wait of a browser sign-in; the flow then answers cancelled.
  void cancelBrowserSignIn() {
    final cancelled = _cancelWait;
    if (cancelled != null && !cancelled.isCompleted) cancelled.complete();
    _pending?.close(force: true);
  }

  /// The first answer on the callback path, or null when the wait ran out or was cancelled.
  Future<TraktCallback?> _awaitCallback(HttpServer server, String state) async {
    await for (final request in server.timeout(const Duration(minutes: 5))) {
      if (request.uri.path != '/callback') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      final callback = parseCallback(request.uri, state);
      request.response
        ..headers.contentType = ContentType.html
        ..write(callbackPage(callback.code != null));
      await request.response.close();
      return callback;
    }
    return null;
  }

  Future<TraktSignIn> _exchange(String code, String verifier, String redirect, String clientId) async {
    final response = await _dio.post<dynamic>(
      '$_auth/oauth/token',
      data: {
        'grant_type': 'authorization_code',
        'code': code,
        'client_id': clientId,
        'redirect_uri': redirect,
        'code_verifier': verifier,
      },
      options: _options(null, clientId),
    );
    if (response.statusCode != 200) return TraktSignIn.expired;
    final access = (response.data as Map<String, dynamic>)['access_token'] as String;
    // The token belongs to this ID now; refresh and revoke must keep using it.
    await ref.read(secretTraktClientId.provider.notifier).set(clientId);
    await _storeToken(response.data, username: await _username(access, clientId));
    // What was watched while signed out of a lapsed session goes out now.
    unawaited(flush());
    return TraktSignIn.done;
  }

  Future<void> _openBrowser(Uri url) async {
    final result = await Process.run('rundll32', ['url.dll,FileProtocolHandler', url.toString()]);
    if (result.exitCode != 0) throw TraktException(result.exitCode);
  }

  /// Asks Trakt for a code the user confirms in a browser.
  Future<TraktDeviceCode> requestCode() async {
    final response = await _dio.post<dynamic>(
      '$_auth/oauth/device/code',
      data: {'client_id': _signInClientId},
      options: _options(null, _signInClientId),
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
      final clientId = _signInClientId;
      final response = await _dio.post<dynamic>(
        '$_auth/oauth/device/token',
        data: {'code': code.deviceCode, 'client_id': clientId},
        options: _options(null, clientId),
      );
      switch (response.statusCode) {
        case 200:
          final access = (response.data as Map<String, dynamic>)['access_token'] as String;
          // The token belongs to this ID now; refresh and revoke must keep using it.
          await ref.read(secretTraktClientId.provider.notifier).set(clientId);
          await _storeToken(response.data, username: await _username(access, clientId));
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
  Future<String> _username(String accessToken, String clientId) async {
    try {
      final response = await _dio.get<dynamic>('$_api/users/me', options: _options(accessToken, clientId));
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
        data: {'token': token['access'], 'client_id': _tokenClientId},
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
  Future<void> watched(BaseItem item, {EmbyClient? source}) async {
    if (!state.signedIn || !ref.read(prefTraktEnabled.provider)) return;
    try {
      final now = DateTime.now();
      var entry = traktEntry(item, now);
      if (entry == null && item.type == 'Episode' && item.seriesId != null) {
        final series = await (source ?? ref.read(embyProvider))?.getItem(item.seriesId!);
        entry = traktEntry(item, now, series: series);
      }
      if (entry == null) {
        AppLog.info('trakt: no usable id for ${item.type} ${item.id}, not synced');
        return;
      }
      if (!state.signedIn || !ref.read(prefTraktEnabled.provider)) return;
      _saveQueue([..._queue(), {'kind': entry.kind, 'entry': entry.entry}]);
      await flush();
    } on Object catch (error, stack) {
      AppLog.error('trakt: could not record a watched item', error, stack);
    }
  }

  /// Sends everything in the queue in one request. What Trakt cannot reach stays queued.
  Future<void> flush() {
    // Sign-in flushes even an empty queue. Do not let that completed no-op
    // absorb the first watched item added before its completion callback runs.
    if (!ref.read(prefTraktEnabled.provider) || _queue().isEmpty) return Future<void>.value();
    return _flushing ??= _flush().whenComplete(() => _flushing = null);
  }

  Future<void> _flush() async {
    final queue = _queue();
    if (!ref.read(prefTraktEnabled.provider) || queue.isEmpty) return;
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
    if (token == null || !ref.read(prefTraktEnabled.provider)) return null;
    final response = await send(token['access'] as String);
    if (response.statusCode != 401) return response;
    token = await _refresh(token);
    return token == null || !ref.read(prefTraktEnabled.provider) ? response : send(token['access'] as String);
  }

  /// A refresh token works once: the answer replaces both tokens. When Trakt refuses it, the
  /// user has to sign in again, so the tokens are dropped and the settings page shows that.
  Future<Map<String, dynamic>?> _refresh(Map<String, dynamic> token) async {
    final response = await _dio.post<dynamic>(
      '$_auth/oauth/token',
      data: {
        'grant_type': 'refresh_token',
        'refresh_token': token['refresh'],
        'client_id': _tokenClientId,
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
