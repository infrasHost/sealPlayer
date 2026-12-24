// Public desktop clients share PKCE, device authorization, storage and offline retry.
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
import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_localizations_en.dart';
import '../../core/net/oauth_callback.dart';
import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/secret.dart';
import '../../core/storage/pref.dart';

const traktClientId = String.fromEnvironment('TRAKT_CLIENT_ID');
const simklClientId = String.fromEnvironment(
  'SIMKL_CLIENT_ID',
  defaultValue: '3a90a3968469058bc2804256f66ed08e4cdbb961121e771540f9dc322d9afb19',
);
const weTrakrClientId = String.fromEnvironment('WETRAKR_CLIENT_ID');
const _scope = 'media:read media:write';

class HistoryService {
  HistoryService(this.name, this.port, this.api, String clientId, {String? auth})
    : buildId = Provider((_) => clientId),
      auth = auth ?? api;
  final String name, api, auth;
  final int port;
  final Provider<String> buildId;
  String get key => name.toLowerCase();
  String get oauth => '$auth/${this == simkl ? 'oauth2' : 'oauth'}';
  late final enabled = Pref('$key.enabled', true);
  late final client = Secret('$key.clientId');
  late final token = Secret('$key.token');
  late final provider = NotifierProvider<HistoryNotifier, TraktState>(() => HistoryNotifier(this));
  late final http = Provider((ref) {
    final dio = businessDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        contentType: Headers.jsonContentType,
        validateStatus: (_) => true,
        queryParameters: {
          if (this == simkl) ...{'app-name': 'sealplayer', 'app-version': appVersion},
        },
        headers: {
          'User-Agent': 'SealPlayer/$appVersion',
          if (this == trakt) 'trakt-api-version': '2',
          if (this == weTrakr) 'wetrakr-api-version': '1',
        },
      ),
    );
    ref.onDispose(() => dio.close(force: true));
    return dio;
  });
}

final trakt = HistoryService('Trakt', 45873, 'https://api.trakt.tv', traktClientId, auth: 'https://auth.trakt.tv');
final simkl = HistoryService('Simkl', 45874, 'https://api.simkl.com', simklClientId);
final weTrakr = HistoryService('WeTrakr', 45875, 'https://api.wetrakr.com', weTrakrClientId);
final historyServices = [trakt, simkl, weTrakr];

final prefTraktEnabled = trakt.enabled;
final secretTraktClientId = trakt.client;
final traktBuildClientIdProvider = trakt.buildId;
final secretTraktToken = trakt.token;
final traktProvider = trakt.provider;
final traktDioProvider = trakt.http;

void recordWatched(WidgetRef ref, BaseItem item, EmbyClient source) {
  for (final service in historyServices) {
    unawaited(ref.read(service.provider.notifier).watched(item, source: source));
  }
}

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
/// no id for [item] that the service knows.
///
/// An episode without ids of its own is found through its show: pass the [series] item.
({String kind, Map<String, Object?> entry})? traktEntry(
  BaseItem item,
  DateTime watchedAt, {
  BaseItem? series,
  bool useSeries = false,
}) {
  final ids = traktIds(item.providerIds);
  final at = _stamp(watchedAt);
  final kind = switch (item.type) {
    'Movie' => 'movies',
    'Series' => 'shows',
    'Episode' => 'episodes',
    _ => null,
  };
  if (kind == null) return null;
  if (!useSeries && ids.isNotEmpty) return (kind: kind, entry: {'ids': ids, 'watched_at': at});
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
  return String.fromCharCodes(Iterable.generate(64, (_) => alphabet.codeUnitAt(source.nextInt(alphabet.length))));
}

/// S256, the only method Trakt accepts.
String codeChallenge(String verifier) =>
    base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');

/// Must be registered exactly like this on the Trakt application.
String redirectUri(int port) => 'http://127.0.0.1:$port/callback';

Uri authorizeUrl({
  required String clientId,
  required String redirect,
  required String challenge,
  required String state,
  HistoryService? service,
}) => Uri.parse(service == simkl ? 'https://simkl.com/oauth2/authorize' : '${(service ?? trakt).oauth}/authorize')
    .replace(
      queryParameters: {
        if (service == simkl) 'scope': _scope,
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirect,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
      },
    );

/// Simkl V2 also identifies the issuer on both success and cancellation.
TraktCallback parseCallback(Uri uri, String state, {HistoryService? service}) {
  final query = uri.queryParameters;
  if (uri.queryParametersAll.values.any((v) => v.length != 1)) return (code: null, error: 'invalid');
  if (query['state'] != state) return (code: null, error: 'state');
  if (service == simkl && query['iss'] != 'https://simkl.com') return (code: null, error: 'issuer');
  final code = query['code'];
  return (code: code == '' || query.containsKey('error') ? null : code, error: query['error']);
}

typedef TraktState = ({bool signedIn, String username, int pending});

class HistoryNotifier extends Notifier<TraktState> {
  HistoryNotifier(this.service);
  final HistoryService service;
  Future<void>? _flushing;
  Dio get _dio => ref.read(service.http);
  String get _queueKey => '${service.key}.queue';
  bool get _enabled => ref.read(service.enabled.provider) && _tokenClientId.isNotEmpty;

  @override
  TraktState build() {
    // Read, not watched: this notifier is the only writer of the token and keeps [state] in
    // step itself, so it is never rebuilt in the middle of one of its own requests.
    final token = _token(ref.read(service.token.provider));
    final pending = _queue().length;
    ref.onDispose(cancelBrowserSignIn);
    ref.listen(service.enabled.provider, (_, on) {
      if (on && state.signedIn) unawaited(flush());
    });
    // What could not be sent last time goes out at startup.
    if (token != null && pending > 0) {
      Future.microtask(() {
        if (ref.mounted) unawaited(flush());
      });
    }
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
    final build = ref.read(service.buildId);
    return build.isNotEmpty ? build : ref.read(service.client.provider);
  }

  /// The ID the stored token was issued to. A build carrying another ID must not end an
  /// existing sign-in, so refresh and revoke keep using it; the next sign-in replaces it.
  String get _tokenClientId {
    final stored = ref.read(service.client.provider);
    return stored.isNotEmpty ? stored : ref.read(service.buildId);
  }

  /// The loopback listener of the running browser sign-in, so cancelling can end its wait.
  HttpServer? _pending;

  /// Completes when the user closes the dialog, also while the listener is still binding.
  Completer<void>? _cancelWait;

  Options _options([String? accessToken, String? clientId]) => Options(
    headers: {
      '${service.key}-api-key': clientId ?? _tokenClientId,
      if (accessToken != null) 'Authorization': 'Bearer $accessToken',
    },
  );

  Future<Response<dynamic>> _authPost(String path, Map<String, String> data, {String? access}) {
    final options = _options(access, data['client_id']);
    if (service == simkl) options.contentType = Headers.formUrlEncodedContentType;
    return _dio.post<dynamic>('${service.oauth}/$path', data: data, options: options);
  }

  /// Keeps the tokens of a token response, or forgets them when [response] is null.
  Future<Map<String, dynamic>?> _storeToken(Object? response, {String? username, String? previousRefresh}) async {
    Map<String, dynamic>? token;
    if (response != null) {
      if (response is! Map<String, dynamic>) return null;
      final access = response['access_token'];
      final refresh = response['new_refresh_token'] ?? response['refresh_token'] ?? previousRefresh ?? '';
      if (access is! String || access.isEmpty || refresh is! String) return null;
      final created = int.tryParse('${response['created_at']}') ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
      token = {
        'access': access,
        'refresh': refresh,
        'expires': (created + (int.tryParse('${response['expires_in']}') ?? 604800)) * 1000,
        'username': username ?? state.username,
      };
    }
    state = (signedIn: token != null, username: token?['username'] as String? ?? '', pending: state.pending);
    await ref.read(service.token.provider.notifier).set(token == null ? '' : jsonEncode(token));
    return token;
  }

  // --- Sign-in ------------------------------------------------------------------

  /// Signs in on the service page in the browser. The answer comes back to a loopback
  /// listener that exists only for this attempt, and the exchange proves it with PKCE.
  Future<TraktSignIn> signInWithBrowser({
    Future<void> Function(Uri)? open,
    int? port,
    AppLocalizations? labels,
  }) async {
    final clientId = _signInClientId;
    if (clientId.isEmpty) return TraktSignIn.unavailable;
    // Before the bind: the dialog can already close while the listener is still coming up.
    final cancelled = Completer<void>();
    _cancelWait = cancelled;
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, port ?? service.port);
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
        authorizeUrl(
          service: service,
          clientId: clientId,
          redirect: redirect,
          challenge: codeChallenge(verifier),
          state: state,
        ),
      );
      final callback = await _awaitCallback(server, state, labels ?? AppLocalizationsEn());
      if (callback == null) return TraktSignIn.cancelled;
      if (callback.code == null) {
        return callback.error == 'access_denied' ? TraktSignIn.denied : TraktSignIn.expired;
      }
      final response = await _authPost('token', {
        if (service != weTrakr) 'grant_type': 'authorization_code',
        'code': callback.code!,
        'client_id': clientId,
        if (service != weTrakr) 'redirect_uri': redirect,
        'code_verifier': verifier,
      });
      return await _finishSignIn(response, clientId, () => cancelled.isCompleted);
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
  Future<TraktCallback?> _awaitCallback(HttpServer server, String state, AppLocalizations labels) async {
    await for (final request in server.timeout(const Duration(minutes: 5))) {
      if (request.uri.path != '/callback') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      if (request.method != 'GET' || request.headers.host != '127.0.0.1' || request.headers.port != server.port) {
        request.response.statusCode = HttpStatus.badRequest;
        await respondToAuthorization(request.response, labels, service.name, AuthorizationResult.failed);
        continue;
      }
      final callback = parseCallback(request.uri, state, service: service);
      final result = callback.code != null ? AuthorizationResult.accepted
          : callback.error == 'access_denied' ? AuthorizationResult.denied : AuthorizationResult.failed;
      await respondToAuthorization(request.response, labels, service.name, result);
      return callback;
    }
    return null;
  }

  Future<TraktSignIn> _finishSignIn(Response<dynamic> response, String clientId, bool Function() cancelled) async {
    if (response.statusCode != 200) return TraktSignIn.expired;
    final data = response.data;
    if (data is! Map<String, dynamic>) throw TraktException(response.statusCode);
    final access = data['access_token'];
    if (access is! String || access.isEmpty) throw TraktException(response.statusCode);
    final scope = data['scope'];
    if (service == simkl && scope is String && !scope.split(' ').contains('media:write')) {
      return TraktSignIn.denied;
    }
    if (cancelled()) return TraktSignIn.cancelled;
    final username = await _username(access, clientId);
    if (cancelled() || !ref.mounted) return TraktSignIn.cancelled;
    await ref.read(service.client.provider.notifier).set(clientId);
    if (await _storeToken(data, username: username) == null) throw TraktException(response.statusCode);
    unawaited(flush());
    return TraktSignIn.done;
  }

  Future<void> _openBrowser(Uri url) async {
    final result = await Process.run('rundll32', ['url.dll,FileProtocolHandler', url.toString()]);
    if (result.exitCode != 0) throw TraktException(result.exitCode);
  }

  Future<TraktDeviceCode> requestCode() async {
    if (_signInClientId.isEmpty) throw TraktException(null);
    final response = await _authPost(service == simkl ? 'device' : 'device/code', {
      'client_id': _signInClientId,
      if (service == simkl) 'scope': _scope,
    });
    final json = response.data;
    if (response.statusCode != 200 || json is! Map<String, dynamic>) {
      throw TraktException(response.statusCode);
    }
    return (
      deviceCode: json['device_code'] as String,
      userCode: json['user_code'] as String,
      url: service == simkl
          ? 'https://simkl.com/pin'
          : (json['verification_url'] ?? json['verification_uri']) as String,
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
      if (!DateTime.now().isBefore(deadline)) break;
      final response = await _authPost(service == simkl ? 'token' : 'device/token', {
        'client_id': clientId,
        if (service == simkl) ...{
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
          'device_code': code.deviceCode,
        } else
          'code': code.deviceCode,
      });
      if (cancelled()) return TraktSignIn.cancelled;
      if (response.statusCode == 200) return _finishSignIn(response, clientId, cancelled);
      final data = response.data;
      final error = data is Map ? data['error'] : null;
      if (error == 'authorization_pending' || service == trakt && response.statusCode == 400) continue;
      if (error == 'slow_down' || response.statusCode == 429) {
        interval += 5;
        continue;
      }
      if (error == 'access_denied' || response.statusCode == 403 || response.statusCode == 418) {
        return TraktSignIn.denied;
      }
      if (error == 'expired_token' || const [400, 404, 409, 410].contains(response.statusCode)) {
        return TraktSignIn.expired;
      }
      throw TraktException(response.statusCode);
    }
    return TraktSignIn.expired;
  }

  /// The account name, for the settings page only. Empty when it cannot be read.
  Future<String> _username(String accessToken, String clientId) async {
    try {
      final path = service == simkl
          ? '/users/settings'
          : service == weTrakr
          ? '/account/settings'
          : '/users/me';
      final response = await _dio.get<dynamic>('${service.api}$path', options: _options(accessToken, clientId));
      final data = response.data;
      if (data is! Map) return '';
      final account = data['user'] ?? data['info'] ?? data;
      return account is Map ? (account['username'] ?? account['name'] ?? '').toString() : '';
    } on DioException {
      return '';
    }
  }

  /// Forgets the tokens here, clears any pending queue so it cannot leak into another
  /// account on the next sign-in, and asks the service to revoke the token.
  Future<void> signOut() async {
    final token = _token(ref.read(service.token.provider));
    await _storeToken(null);
    await _saveQueue(const []);
    if (token == null) return;
    try {
      if (service == weTrakr) {
        await _authPost('logout', {
          'refresh_token': token['refresh'] as String,
        }, access: token['access'] as String);
      } else {
        await _authPost('revoke', {'token': token['access'] as String, 'client_id': _tokenClientId});
      }
    } on DioException catch (error) {
      AppLog.error('${service.key}: could not revoke the token', error);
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

  Future<void> _saveQueue(List<Map<String, Object?>> queue) async {
    final kept = queue.length > traktQueueLimit ? queue.sublist(queue.length - traktQueueLimit) : queue;
    final saved = ref.read(stateBoxProvider).put(_queueKey, jsonEncode(kept));
    state = (signedIn: state.signedIn, username: state.username, pending: kept.length);
    await saved;
  }

  /// Adds [item] to the history as watched at [watchedAt] (or now). Does nothing when signed
  /// out, and logs when Emby has no id for the item that the service knows.
  Future<void> watched(BaseItem item, {EmbyClient? source, DateTime? watchedAt}) async {
    if (!state.signedIn || !_enabled) return;
    try {
      final now = watchedAt ?? DateTime.now();
      // An episode ID must never be looked up as a series.
      final ids = traktIds(item.providerIds);
      final viaSeries =
          item.type == 'Episode' &&
          (service == simkl || service == weTrakr && !ids.containsKey('imdb')) &&
          !ids.containsKey('tmdb') &&
          !ids.containsKey('tvdb');
      var entry = viaSeries ? null : traktEntry(item, now);
      if (entry == null && item.type == 'Episode' && item.seriesId != null) {
        final series = await (source ?? ref.read(embyProvider))?.getItem(item.seriesId!);
        entry = traktEntry(item, now, series: series, useSeries: viaSeries);
      }
      if (entry == null) {
        AppLog.info('${service.key}: no usable id for ${item.type} ${item.id}, not synced');
        return;
      }
      if (!state.signedIn || !_enabled) return;
      if (service == simkl) {
        final ids = entry.entry['ids'] as Map;
        ids.remove('trakt');
        if (entry.kind == 'episodes') ids.remove('imdb');
        if (ids.isEmpty) return;
        if (item.type == 'Series') entry.entry['status'] = 'completed';
      }
      final saved = _saveQueue([
        ..._queue(),
        {'kind': entry.kind, 'entry': entry.entry},
      ]);
      await Future.wait([saved, flush()]);
    } on Object catch (error, stack) {
      AppLog.error('${service.key}: could not record a watched item', error, stack);
    }
  }

  /// Sends queued items in order. Transient failures stay queued.
  Future<void> flush() {
    // Sign-in flushes even an empty queue. Do not let that completed no-op
    // absorb the first watched item added before its completion callback runs.
    if (!_enabled || _queue().isEmpty) return Future<void>.value();
    return _flushing ??= _flush().whenComplete(() => _flushing = null);
  }

  Future<void> _flush() async {
    final queue = _queue();
    if (!_enabled || queue.isEmpty || !state.signedIn) return;
    // A scrobble represents one play. Commit each success before starting the next.
    if (service == weTrakr) queue.length = 1;
    try {
      final response = await _authorized(
        (access) => service == weTrakr
            ? _weTrakrWatched(queue.single, access)
            : _dio.post<dynamic>(
                '${service.api}/sync/history',
                data: traktHistoryBody(queue),
                options: _options(access),
              ),
      );
      final status = response?.statusCode;
      if (status == null || !ref.mounted) return;
      final data = response!.data;
      if (status >= 200 && status < 300) {
        final missing = data is Map ? data['not_found'] : null;
        final missed = missing is Map && missing.values.any((list) => list is List && list.isNotEmpty);
        if (missed) AppLog.info('${service.key}: some items were not found: ${jsonEncode(missing)}');
      } else if (status == 400 ||
          status == 422 ||
          (service == weTrakr && status == 404 && data is Map && data['error'] == 'NOT_FOUND')) {
        // The service refuses this body and always will; keeping it would block everything after it.
        AppLog.error('${service.key}: sync refused with $status, ${queue.length} dropped');
      } else {
        // Sign-in, client id, rate limit or a server fault: all can be put right later.
        AppLog.info('${service.key}: sync answered $status, ${queue.length} kept for later');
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
      await _saveQueue(rest);
      if (ref.mounted && _queue().isNotEmpty) await _flush();
    } on DioException catch (error) {
      AppLog.info('${service.key}: unreachable (${error.type.name}), ${queue.length} kept for later');
    }
  }

  Future<Response<dynamic>?> _weTrakrWatched(Map<String, Object?> queued, String access) async {
    final kind = queued['kind'] as String;
    final entry = queued['entry'] as Map;
    final ids = entry['ids'] as Map;
    final seasons = entry['seasons'] as List?;
    final movie = kind == 'movies';
    final type = movie ? 'movie' : 'show';
    if (movie || seasons != null) {
      for (final key in ['imdb', 'tmdb', 'tvdb']) {
        if (ids[key] == null) continue;
        final result = await _dio.get<dynamic>(
          '${service.api}/media/external/$key/${Uri.encodeComponent(ids[key].toString())}',
          queryParameters: {'type': type},
          options: _options(),
        );
        if (!ref.mounted || !state.signedIn || !_enabled) return null;
        if (const [400, 404, 409].contains(result.statusCode)) continue;
        if (result.statusCode != 200) return result;
        final data = result.data;
        if (data is! Map || data['type'] != type || data['id'] is! int) continue;
        final season = seasons?.first as Map?;
        return _dio.post<dynamic>(
          '${service.api}/scrobble/stop',
          data: {
            type: {'id': data['id']},
            if (season != null)
              'episode': {'season': season['number'], 'number': (season['episodes'] as List).first['number']},
            'progress': 100,
            'app_version': appVersion,
          },
          options: _options(access),
        );
      }
    }
    // Tracking also accepts episode IDs, entire shows and additional catalogs.
    return _dio.post<dynamic>(
      '${service.api}/sync/tracking',
      data: {
        kind: [
          {'ids': ids, 'status': 'watched', 'tracked_at': ?entry['watched_at'], 'seasons': ?seasons},
        ],
      },
      options: _options(access),
    );
  }

  /// Runs [send] with a valid access token, refreshing it first when it is about to run out
  /// and once more on 401. Null when signed out.
  Future<Response<dynamic>?> _authorized(Future<Response<dynamic>?> Function(String access) send) async {
    var token = _token(ref.read(service.token.provider));
    if (token == null) return null;
    final expires = DateTime.fromMillisecondsSinceEpoch((token['expires'] as num?)?.toInt() ?? 0);
    if (expires.difference(DateTime.now()) < const Duration(hours: 1)) token = await _refresh(token);
    if (token == null || !_enabled) return null;
    final response = await send(token['access'] as String);
    if (response?.statusCode != 401) return response;
    token = await _refresh(token);
    return token == null || !_enabled ? response : send(token['access'] as String);
  }

  /// Persist both tokens together so a rotated refresh token is never reused. If refused, the
  /// user has to sign in again, so the tokens are dropped and the settings page shows that.
  Future<Map<String, dynamic>?> _refresh(Map<String, dynamic> token) async {
    final response = await _authPost(service == weTrakr ? 'token/refresh' : 'token', {
      if (service != weTrakr) 'grant_type': 'refresh_token',
      'refresh_token': token['refresh'] as String,
      if (service != weTrakr) 'client_id': _tokenClientId,
    });
    // A simultaneous sign-out must win over a late rotation.
    if (!ref.mounted || _token(ref.read(service.token.provider))?['access'] != token['access']) return null;
    final status = response.statusCode ?? 0;
    if (status == 200 && response.data != null) {
      return _storeToken(response.data, previousRefresh: token['refresh'] as String?);
    }
    if (status == 400 || status == 401) {
      AppLog.error('${service.key}: the sign-in is no longer valid ($status), sign in again');
      await _storeToken(null);
    }
    return null;
  }
}

class TraktException implements Exception {
  TraktException(this.statusCode);
  final int? statusCode;

  @override
  String toString() => 'Authorization service answered $statusCode';
}
