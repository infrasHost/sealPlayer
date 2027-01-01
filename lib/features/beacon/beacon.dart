import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';

import '../../core/emby/emby_client.dart';
import '../../core/emby/models/media_source_info.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_localizations_zh.dart';
import '../../core/net/business_http.dart';
import '../../core/net/core_process.dart';
import '../../core/net/network_profile.dart';
import '../../core/net/proxy.dart';
import '../../core/net/oauth_callback.dart';
import '../../core/servers/servers.dart' show randomDeviceId;
import '../../core/storage/app_storage.dart';
import '../../core/storage/secret.dart';
import '../offline/offline_record.dart';
import '../trakt/trakt.dart' show codeChallenge, codeVerifier, redirectUri;

part 'room.dart';
part 'media.dart';

// Device sessions must stay out of both account exports and settings backups.
const beaconKey = 'sealbeacon.v1';
const beaconPort = 18122;
typedef Json = Map<String, dynamic>;

typedef BeaconService = ({String origin, String appId});
const defaultBeaconService = (
  origin: 'https://beacon.cat.us.com',
  appId: 'pkgbui7voox3r2acgeoy3',
);
const _serviceKey = 'beacon.service';
final _invalidAppId = RegExp(r'[\s\x00-\x1f\x7f]');

BeaconService beaconService(String address, String appId) {
  final site = address.trim();
  final id = appId.trim();
  if (id.contains(_invalidAppId)) {
    throw const BeaconError('native_id');
  }
  return (
    origin: site.isEmpty ? defaultBeaconService.origin : beaconOrigin(site),
    appId: id.isEmpty ? defaultBeaconService.appId : id,
  );
}

final beaconProvider = Provider((ref) {
  final beacon = Beacon(
    ref.read(secureStorageProvider),
    ref.read(initialSecretsProvider)[beaconKey],
    settings: ref.read(stateBoxProvider),
  );
  ref.onDispose(beacon.dispose);
  return beacon;
});

class BeaconError implements Exception {
  const BeaconError(this.code, {this.registrationUrl, this.status});
  final int? status;
  final String code;
  final String? registrationUrl;
  @override
  String toString() => 'SealBeacon($code)';
}

String _nativeClient(Json oidc, String customId, int port) {
  final published = oidc['nativeClientId'];
  final callbacks = oidc['nativeRedirectUris'];
  final id = customId.isEmpty ? published : customId;
  if (id is! String ||
      id.isEmpty ||
      id.contains(_invalidAppId) ||
      id == oidc['webClientId'] ||
      id == oidc['audience'] ||
      (customId.isEmpty &&
          (callbacks is! List || !callbacks.contains(redirectUri(port))))) {
    final registration = oidc['registrationUrl'];
    throw BeaconError(
      'native_id',
      registrationUrl: registration is String
          ? _validUri(Uri.tryParse(registration))?.toString()
          : null,
    );
  }
  return id;
}

void _checkCapabilities(Json caps, String instance) {
  if (caps['version'] != 1 ||
      caps['publicUrl'] is! String ||
      beaconOrigin(caps['publicUrl']) != instance ||
      caps['oidc'] is! Json ||
      caps['oidc']['issuer'] is! String ||
      caps['oidc']['audience'] is! String ||
      caps['oidc']['scope'] is! String ||
      caps['oidc']['flow'] != 'authorization_code_pkce' ||
      caps['mediaModes'] is! List ||
      caps['transports'] is! List ||
      caps['heartbeatMs'] is! int ||
      caps['heartbeatMs'] <= 0 ||
      caps['maxWaitMs'] is! int ||
      caps['maxWaitMs'] < 0) {
    throw const BeaconError('unsupported');
  }
}

Uri? _validUri(Uri? uri, {bool loopback = false}) {
  if (uri == null ||
      uri.host.isEmpty ||
      uri.authority.contains('@') ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.scheme != 'https' &&
          !(loopback &&
              uri.scheme == 'http' &&
              const {'localhost', '127.0.0.1', '::1'}.contains(uri.host)))) {
    return null;
  }
  return uri;
}

Uri _validate(Uri? uri, {bool loopback = false}) =>
    _validUri(uri, loopback: loopback) ??
    (throw const BeaconError('invalid_address'));

String beaconOrigin(String address) {
  final uri = _validate(Uri.tryParse(address.trim()), loopback: true);
  if (uri.path.isNotEmpty && uri.path != '/') {
    throw const BeaconError('invalid_address');
  }
  return uri.origin;
}

void _checkPassword(String password) {
  if (utf8.encode(password).length > 72) {
    throw const BeaconError('password_too_long');
  }
}

String approvalNumberFor(String requestId) => requestId.length <= 6
    ? requestId
    : requestId.substring(requestId.length - 6);

typedef Invitation = ({String origin, String code, String? invite});
Invitation parseInvitation(String input, String instance) {
  final text = input.trim();
  final uri = Uri.tryParse(text);
  String? invite;
  var code = text;
  if (uri != null && uri.hasScheme) {
    final path = uri.pathSegments;
    if (uri.hasQuery || path.length != 2 || path.first != 'join') {
      throw const BeaconError('invalid_invite');
    }
    instance = _validate(uri.removeFragment(), loopback: true).origin;
    code = path.last;
    if (uri.hasFragment) {
      final match = RegExp(
        r'^invite=([a-zA-Z0-9_-]+)$',
      ).firstMatch(uri.fragment);
      if (match == null) throw const BeaconError('invalid_invite');
      invite = match[1];
    }
  }
  code = code.toUpperCase().replaceAll('-', '');
  if (!RegExp(r'^[A-HJ-NP-Z2-9]{8}$').hasMatch(code)) {
    throw const BeaconError('invalid_code');
  }
  return (
    origin: beaconOrigin(instance),
    code: '${code.substring(0, 4)}-${code.substring(4)}',
    invite: invite,
  );
}

Future<void> _openBrowser(Uri uri) async {
  final result = await Process.run('rundll32', [
    'url.dll,FileProtocolHandler',
    uri.toString(),
  ]);
  if (result.exitCode != 0) throw const BeaconError('browser');
}

Future<String> _callback(
  HttpServer server,
  String state,
  String issuer,
  AppLocalizations labels,
) async {
  await for (final request in server) {
    final params = request.uri.queryParametersAll;
    final valid =
        request.method == 'GET' &&
        request.uri.path == '/callback' &&
        request.headers.host == '127.0.0.1' &&
        request.headers.port == server.port &&
        params['state']?.singleOrNull == state &&
        (!params.containsKey('iss') || params['iss']?.singleOrNull == issuer);
    final code = params['code']?.singleOrNull;
    final accepted =
        valid &&
        !params.containsKey('error') &&
        code != null &&
        code.isNotEmpty;
    final denied = valid && params['error']?.singleOrNull == 'access_denied';
    request.response.statusCode = valid ? 200 : 400;
    await respondToAuthorization(
      request.response,
      labels,
      labels.watchTogether,
      accepted
          ? AuthorizationResult.accepted
          : denied
          ? AuthorizationResult.denied
          : AuthorizationResult.failed,
    );
    if (!valid) continue;
    if (!accepted) throw BeaconError(denied ? 'denied' : 'invalid_response');
    return code;
  }
  throw const BeaconError('cancelled');
}

// Optional label for display only. Authentication uses the API access token.
String? _accountName(Object? identity) {
  if (identity is! String) return null;
  final parts = identity.split('.');
  if (parts.length != 3) return null;
  try {
    final profile = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (profile is! Json) return null;
    for (final key in ['name', 'preferred_username', 'nickname']) {
      final name = profile[key];
      if (name is String && name.trim().isNotEmpty) return name.trim();
    }
  } on FormatException {
    return null;
  }
  return null;
}

enum BeaconLink { offline, idle, inRoom }

class Beacon extends ChangeNotifier {
  Beacon(this._storage, String? saved, {Dio? dio, Box<Object?>? settings})
    : _settings = settings,
      _http =
          dio ??
          businessDio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
              followRedirects: false,
              responseType: ResponseType.json,
            ),
          ) {
    // Account calls and the room's existing clock, heartbeat and poll requests
    // all share this client. Only the current Beacon origin informs its badge.
    _http.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          _recordReachability(response.requestOptions, true);
          handler.next(response);
        },
        onError: (error, handler) {
          if (error.type != DioExceptionType.cancel &&
              (error.response == null ||
                  (error.response?.statusCode ?? 0) >= 500)) {
            _recordReachability(error.requestOptions, false);
          }
          handler.next(error);
        },
      ),
    );
    _network = coreChanges.listen((_) {
      _cancelProbe();
      refreshReachability();
    });
    final stored = settings?.get(_serviceKey);
    if (stored case {'origin': final String site, 'appId': final String id}) {
      try {
        service = beaconService(site, id);
      } on BeaconError {
        service = defaultBeaconService;
      }
    }
    if (saved == null) return;
    final Json data;
    try {
      data = jsonDecode(saved) as Json;
      origin = beaconOrigin(data['origin']);
      clientId = data['clientId'] as String;
      _discovered = data['discovered'] == true;
      _access = data['access'] as String;
      _expires = data['expires'] as int;
      _caps = data['caps'] as Json;
      _checkCapabilities(_caps, origin);
      accountName = data['accountName'] as String?;
      if (stored == null) service = beaconService(origin, clientId);
      if (data['refresh'] case final String refresh when refresh.isNotEmpty) {
        _endpoint = _validate(Uri.tryParse(data['tokenEndpoint']));
        _refresh = refresh;
      }
    } on Object {
      _access = '';
      return;
    }
    try {
      if (data['room'] case final Json savedRoom) _attach(savedRoom);
    } on Object {
      notice = 'invalid_session';
    }
    _schedule();
    refreshReachability();
  }

  final FlutterSecureStorage _storage;
  final Dio _http;
  final Box<Object?>? _settings;
  BeaconService service = defaultBeaconService;
  String? accountName;

  Future<void> saveService(String address, String id) async {
    final next = beaconService(address, id);
    try {
      await _settings?.put(_serviceKey, {
        'origin': next.origin,
        'appId': next.appId,
      });
    } on Object {
      throw const BeaconError('storage');
    }
    service = next;
    if (!_disposed) notifyListeners();
  }

  String origin = '', clientId = '', _access = '';
  bool _discovered = false;
  String get customClientId => _discovered ? '' : clientId;
  int _expires = 0;
  String? _refresh;
  Uri? _endpoint;
  Future<void>? _refreshing;
  Timer? _renewal;
  late final StreamSubscription<void> _network;
  Timer? _probeTimer;
  CancelToken? _probeCancel;
  bool _serverReachable = false;
  bool get serverReachable => _serverReachable;
  int _identity = 0;
  int get _now => DateTime.now().millisecondsSinceEpoch;
  bool get canRefresh => _refresh != null;
  Json _caps = {};
  BeaconRoom? room;
  bool get signedIn => _access.isNotEmpty && (canRefresh || _expires > _now);
  BeaconLink get link {
    if (!signedIn || !serverReachable) return BeaconLink.offline;
    final current = room;
    if (current == null) return BeaconLink.idle;
    return current.ready && current.error == null
        ? BeaconLink.inRoom
        : BeaconLink.offline;
  }

  bool get configured => _access.isNotEmpty;
  bool get supportsEmby => (_caps['mediaModes'] as List).contains('emby');
  String? notice;
  CancelToken? _pending;
  bool get busy => _pending != null;
  bool signingIn = false;
  String? approvalNumber;
  bool get waiting => approvalNumber != null;
  bool _disposed = false;

  void _recordReachability(RequestOptions request, bool reachable) {
    if (_disposed ||
        !signedIn ||
        request.cancelToken?.isCancelled == true ||
        !request.path.startsWith('$origin/api/v1/')) {
      return;
    }
    // A real API result supersedes any idle check still in flight.
    if (room == null &&
        (_probeCancel == null || request.cancelToken != _probeCancel)) {
      _cancelProbe();
      _scheduleProbe();
    }
    if (_serverReachable == reachable) return;
    _serverReachable = reachable;
    notifyListeners();
  }

  void _cancelProbe() {
    _probeTimer?.cancel();
    _probeCancel?.cancel();
    _probeCancel = null;
  }

  void refreshReachability() {
    if (_probeCancel == null) _scheduleProbe(const Duration(milliseconds: 500));
  }

  void _scheduleProbe([Duration delay = const Duration(seconds: 75)]) {
    _probeTimer?.cancel();
    if (!_disposed && signedIn && room == null) {
      _probeTimer = Timer(delay, _probe);
    }
  }

  Future<void> _probe() async {
    if (_disposed || room != null) return;
    if (!signedIn) {
      // A cached access token with no refresh token may have expired while idle.
      _serverReachable = false;
      notifyListeners();
      return;
    }
    final cancel = _probeCancel = CancelToken();
    try {
      await _http.get<dynamic>(
        '$origin/api/v1/time',
        cancelToken: cancel,
        options: Options(
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
    } on DioException {
      // The interceptor already recorded transport failures. No panel notice.
    } finally {
      if (_probeCancel == cancel) {
        _probeCancel = null;
        _scheduleProbe();
      }
    }
  }

  // Room expiry can race a sign-in, join or sign-out already writing this key.
  Future<void> _stored = Future.value();
  bool _savePending = false;
  Future<void> _save({bool erase = false}) {
    final saving = _stored.then((_) => _persist(erase));
    _stored = saving.catchError((Object _) {});
    return saving;
  }

  Future<void> _persist(bool erase) async {
    try {
      // Migrate older sign-ins before replacing or deleting their credentials.
      // An invitation can temporarily sign in to a different site.
      if (_settings?.containsKey(_serviceKey) == false) {
        await saveService(service.origin, service.appId);
      }
      if (erase || _access.isEmpty) {
        await _storage.delete(key: beaconKey);
      } else {
        await _storage.write(
          key: beaconKey,
          value: jsonEncode({
            'origin': origin,
            'clientId': clientId,
            'accountName': ?accountName,
            if (_discovered) 'discovered': true,
            'access': _access,
            'refresh': ?_refresh,
            if (canRefresh) 'tokenEndpoint': _endpoint.toString(),
            'expires': _expires,
            'caps': _caps,
            'room': ?room?.credentials,
          }),
        );
      }
      _savePending = false;
      if (notice == 'storage') notice = null;
    } on Object {
      // The provider may already have invalidated the old refresh token. Retry
      // the local write with the new one before the next normal rotation.
      if (!erase && canRefresh) {
        _savePending = true;
        if (!_maintaining) _schedule(retry: true);
      }
      throw const BeaconError('storage');
    }
  }

  Future<void> _run(
    Future<void> Function(CancelToken) work, {
    bool login = false,
  }) async {
    if (busy) throw const BeaconError('busy');
    final cancel = _pending = CancelToken();
    signingIn = login;
    notice = null;
    notifyListeners();
    try {
      await work(cancel);
    } on DioException catch (e) {
      throw BeaconError(cancel.isCancelled ? 'cancelled' : _failure(e));
    } finally {
      _pending = null;
      signingIn = false;
      approvalNumber = null;
      if (notice == 'retry_approval') notice = null;
      if (!_disposed) notifyListeners();
    }
  }

  // The panel that initiated login or admission may have closed while awaiting it.
  void reportFailure(String code) {
    if (_disposed || busy || code == 'cancelled') return;
    notice = code;
    notifyListeners();
  }

  void cancel() => _pending?.cancel();

  Future<void> login(
    String address,
    String id, {
    Future<bool> Function(String instance, String issuer, String audience)?
    confirm,
    Future<void> Function(Uri) open = _openBrowser,
    int port = beaconPort,
    AppLocalizations? labels,
  }) => _run((cancel) async {
    final instance = beaconOrigin(address);
    final active = room;
    id = id.trim();
    if (active != null && instance != origin) {
      throw const BeaconError('different_instance');
    }
    final caps = (await _http.get<Json>(
      '$instance/api/v1/capabilities',
      cancelToken: cancel,
    )).data!;
    _checkCapabilities(caps, instance);
    final oidc = caps['oidc'] as Json;
    final audience = (oidc['resource'] ?? oidc['audience']) as String,
        scope = oidc['scope'] as String;
    if (audience.isEmpty || scope.isEmpty) throw const BeaconError('web_only');
    if (scope.contains(RegExp(r'\s')) || audience.trim() != audience) {
      throw const BeaconError('unsupported');
    }
    final discovered = id.isEmpty;
    try {
      id = _nativeClient(oidc, id, port);
    } on BeaconError {
      if (active != null) throw const BeaconError('login_changed');
      rethrow;
    }
    final issuer = oidc['issuer'] as String;
    _validate(Uri.tryParse(issuer));
    final sameTarget =
        instance == origin &&
        issuer == _caps['oidc']?['issuer'] &&
        audience ==
            (_caps['oidc']?['resource'] ?? _caps['oidc']?['audience']) &&
        oidc['audience'] == _caps['oidc']?['audience'] &&
        scope == _caps['oidc']?['scope'] &&
        id == clientId;
    if (active != null && !sameTarget) {
      throw const BeaconError('login_changed');
    }
    if (confirm != null &&
        !sameTarget &&
        !await confirm(instance, issuer, audience)) {
      throw const BeaconError('cancelled');
    }
    if (cancel.isCancelled) throw const BeaconError('cancelled');
    final discovery =
        '${issuer.replaceFirst(RegExp(r'/$'), '')}/.well-known/openid-configuration';
    final meta = (await _http.get<Json>(discovery, cancelToken: cancel)).data!;
    if (meta['issuer'] != issuer) throw const BeaconError('invalid_issuer');
    final authorize = _validate(Uri.tryParse(meta['authorization_endpoint']));
    final exchange = _validate(Uri.tryParse(meta['token_endpoint']));
    final scopes = meta['scopes_supported'],
        grants = meta['grant_types_supported'];
    final offline =
        (scopes == null ||
            scopes is List && scopes.contains('offline_access')) &&
        (grants == null || grants is List && grants.contains('refresh_token'));
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      throw const BeaconError('port_busy');
    }
    final verifier = codeVerifier(), state = codeVerifier();
    final common = {
      'client_id': id,
      'redirect_uri': redirectUri(server.port),
      'resource': audience,
    };
    final String code;
    try {
      if (cancel.isCancelled) throw const BeaconError('cancelled');
      final url = authorize.replace(
        queryParameters: {
          ...common,
          'response_type': 'code',
          'scope': [
            'openid',
            'profile',
            if (offline) 'offline_access',
            scope,
          ].join(' '),
          if (offline) 'prompt': 'consent',
          'code_challenge': codeChallenge(verifier),
          'code_challenge_method': 'S256',
          'state': state,
        },
      );
      // Start listening before the browser can deliver its redirect.
      code =
          await Future.any<String>([
            Future.wait<dynamic>([
              _callback(server, state, issuer, labels ?? AppLocalizationsZh()),
              open(url),
            ], eagerError: true).then((values) => values.first as String),
            cancel.whenCancel.then<String>(
              (_) => throw const BeaconError('cancelled'),
            ),
          ]).timeout(
            const Duration(minutes: 5),
            onTimeout: () => throw const BeaconError('timeout'),
          );
    } finally {
      await server.close(force: true);
    }
    final tokens = (await _http.post<Json>(
      exchange.toString(),
      data: {
        ...common,
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
      cancelToken: cancel,
    )).data!;
    final access = _validateTokens(tokens);
    // The API validates the access token. Never use an ID token as an API credential.
    try {
      if (active != null) {
        final renewed = await _api(
          _http,
          instance,
          '${active.path}/renew',
          access,
          method: 'POST',
          body: {'sessionToken': active.token},
          cancel: cancel,
        );
        if (room != active) throw const BeaconError('invalid_session');
        active.credentials['expiresAtMs'] = renewed['expiresAtMs'] as int;
      } else if (caps['roomPreferences'] == true) {
        await _api(_http, instance, '/me/preferences', access, cancel: cancel);
      }
    } on BeaconError catch (e) {
      if (e.code == 'forbidden') throw const BeaconError('api_scope');
      rethrow;
    }
    if (cancel.isCancelled) throw const BeaconError('cancelled');
    origin = instance;
    clientId = id;
    if (active == null) _discovered = discovered;
    _identity++;
    _endpoint = exchange;
    _refresh = null;
    accountName = _accountName(tokens['id_token']);
    _caps = caps;
    _cancelProbe();
    _serverReachable = true;
    await _acceptTokens(tokens, access);
  }, login: true);

  String _validateTokens(Json tokens) {
    if (tokens
        case {
          'access_token': final String access,
          'expires_in': final int seconds,
        }
        when access.isNotEmpty &&
            seconds > 0 &&
            tokens['token_type']?.toString().toLowerCase() == 'bearer') {
      return access;
    }
    throw const BeaconError('invalid_response');
  }

  Future<void> _acceptTokens(Json tokens, String access) async {
    _access = access;
    _expires = _now + (tokens['expires_in'] as int) * 1000;
    if (tokens['refresh_token'] case final String rotated
        when rotated.isNotEmpty) {
      _refresh = rotated;
    }
    if (signingIn) _scheduleProbe();
    // Persist the rotated credential before trying any room requests.
    await _save();
    if (!_maintaining) _schedule(retry: _expires - _now <= 60000);
  }

  Future<void> _expired() async {
    _cancelProbe();
    _serverReachable = false;
    _refresh = null;
    _expires = 0;
    _renewal?.cancel();
    if (room == null) _access = '';
    await _save();
    if (!_disposed) notifyListeners();
    throw const BeaconError('invalid_access');
  }

  // A caller cancelling a join must not interrupt a token rotation.
  Future<void> ensureAccess({bool force = false}) async {
    if (!canRefresh) {
      if (!signedIn) throw const BeaconError('invalid_access');
      return;
    }
    if (_refreshing case final pending?) return pending;
    if (!force && _expires - _now > 60000) {
      if (_savePending) await _save();
      return;
    }
    return _refreshing = _rotate(
      _identity,
    ).whenComplete(() => _refreshing = null);
  }

  Future<void> _rotate(int identity) async {
    final oidc = _caps['oidc'] as Json;
    try {
      final response = await _http.post<Json>(
        _endpoint.toString(),
        data: {
          'grant_type': 'refresh_token',
          'client_id': clientId,
          'refresh_token': _refresh,
          'resource': oidc['resource'] ?? oidc['audience'],
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          followRedirects: false,
        ),
      );
      if (_disposed || identity != _identity) {
        throw const BeaconError('cancelled');
      }
      final tokens = response.data ?? {};
      await _acceptTokens(tokens, _validateTokens(tokens));
    } on DioException catch (e) {
      if (_disposed || identity != _identity) {
        throw const BeaconError('cancelled');
      }
      if (e.response?.data case {
        'error': 'invalid_grant',
      } when {400, 401}.contains(e.response?.statusCode)) {
        return _expired();
      }
      throw BeaconError(e.response == null ? 'network' : 'unavailable');
    }
  }

  Future<Json> _authorized(
    String path, {
    String method = 'GET',
    Json? body,
    String? key,
    CancelToken? cancel,
  }) async {
    await ensureAccess();
    final used = _access;
    final identity = _identity;
    Future<Json> send() => _api(
      _http,
      origin,
      path,
      _access,
      method: method,
      body: body,
      key: key,
      cancel: cancel,
    );
    try {
      return await send();
    } on BeaconError catch (e) {
      if (identity != _identity ||
          e.status != 401 ||
          e.code == 'invalid_session') {
        rethrow;
      }
      if (!canRefresh) {
        if (e.code == 'invalid_access') await _expired();
        rethrow;
      }
      if (used == _access) await ensureAccess(force: true);
      try {
        return await send();
      } on BeaconError catch (retry) {
        if (retry.status == 401 &&
            retry.code == 'invalid_access' &&
            canRefresh) {
          // The issuer just accepted the refresh. A second API rejection
          // cannot establish that the user's login has expired.
          throw const BeaconError('invalid_response', status: 401);
        }
        rethrow;
      }
    }
  }

  void _schedule({bool retry = false}) {
    _renewal?.cancel();
    if (_disposed || !canRefresh) return;
    final active = room;
    var delay = _expires - _now - 60000;
    if (active != null) {
      final roomDelay = active.expires - active.now - 300000;
      if (roomDelay < delay) delay = roomDelay;
    }
    _renewal = Timer(Duration(milliseconds: retry ? 30000 : delay), _maintain);
  }

  bool _maintaining = false;
  Future<void> _maintain() async {
    if (_disposed || !canRefresh || _maintaining) return;
    _maintaining = true;
    final active = room;
    final renew = active != null && active.expires - active.now <= 300000;
    try {
      if (renew) {
        // A retry can use an already rotated token that outlives the room.
        if (_expires - _now <= active.expires - active.now + 5000) {
          await ensureAccess(force: true);
        }
        if (room != active || _disposed) return;
        final result = await _authorized(
          '${active.path}/renew',
          method: 'POST',
          body: {'sessionToken': active.token},
        );
        if (room != active || _disposed) return;
        if (result['expiresAtMs'] case final int expiry
            when expiry > active.expires) {
          active.credentials['expiresAtMs'] = expiry;
          await _save();
        }
      } else {
        await ensureAccess();
      }
      if (!_disposed) notifyListeners();
    } on BeaconError catch (e) {
      if (_disposed) return;
      if (e.code == 'invalid_session' && active != null && room == active) {
        active.onExpired?.call();
      } else if (e.code == 'invalid_access' || e.code == 'storage') {
        reportFailure(e.code);
      }
    } finally {
      _maintaining = false;
      _schedule(
        retry:
            _savePending ||
            _expires - _now <= 60000 ||
            (room != null && room!.expires - room!.now <= 300000),
      );
    }
  }

  Future<void> logout() => _run((_) async {
    if (room != null) throw const BeaconError('leave_first');
    _renewal?.cancel();
    _cancelProbe();
    await _refreshing?.catchError((Object _) {});
    try {
      await _save(erase: true);
    } on BeaconError {
      _schedule();
      _scheduleProbe();
      rethrow;
    }
    _identity++;
    _cancelProbe();
    _serverReachable = false;
    _renewal?.cancel();
    _refresh = null;
    _access = '';
    accountName = null;
  });

  Future<void> enter({
    Invitation? invitation,
    String password = '',
    String bufferPolicy = 'independent',
    String joinPolicy = 'code',
  }) => _run((cancel) async {
    if (!signedIn) throw const BeaconError('invalid_access');
    if (room != null) throw const BeaconError('leave_first');
    if (invitation != null && invitation.origin != origin) {
      throw const BeaconError('different_instance');
    }
    if (invitation == null && !supportsEmby) {
      throw const BeaconError('unsupported_room');
    }
    _checkPassword(password);
    final data = {
      'client': 'player',
      if (invitation == null) ...{
        'mode': 'emby',
        'bufferPolicy': bufferPolicy,
        if (password.isNotEmpty || joinPolicy != 'code')
          'joinPolicy': password.isNotEmpty ? 'password' : joinPolicy,
      } else ...{
        'code': invitation.code,
        'invite': ?invitation.invite,
      },
      if (password.isNotEmpty) 'password': password,
    };
    var result = await _authorized(
      invitation == null ? '/rooms' : '/join',
      method: 'POST',
      key: randomDeviceId(),
      body: data,
      cancel: cancel,
    );
    if (result['requestId'] case final String requestId) {
      approvalNumber = approvalNumberFor(requestId);
      notifyListeners();
      while (result['roomId'] == null) {
        await Future.any([
          Future<void>.delayed(const Duration(seconds: 2)),
          cancel.whenCancel,
        ]);
        if (cancel.isCancelled) throw const BeaconError('cancelled');
        try {
          result = await _authorized(
            '/join-requests/${Uri.encodeComponent(requestId)}',
            cancel: cancel,
          );
          if (_disposed || cancel.isCancelled) {
            throw const BeaconError('cancelled');
          }
          if (notice != null) {
            notice = null;
            notifyListeners();
          }
        } on BeaconError catch (e) {
          if (_disposed || cancel.isCancelled) {
            throw const BeaconError('cancelled');
          }
          if (e.code == 'forbidden') throw const BeaconError('denied_join');
          if (e.code != 'network' && e.code != 'unavailable') rethrow;
          notice = 'retry_approval';
          notifyListeners();
        }
      }
    }
    if (_disposed) return;
    _attach(result);
    _schedule();
    await _save();
  });

  void _attach(Json data) {
    final active = BeaconRoom(_http, origin, _caps, data);
    _cancelProbe();
    room = active;
    active.onExpired = () {
      if (room != active) return;
      notice = 'invalid_session';
      _clear().catchError((Object _) {
        notice = 'storage';
        if (!_disposed) notifyListeners();
      });
    };
    active.connect();
  }

  Future<void> leave({bool close = false}) => _run((cancel) async {
    final active = room;
    if (active == null) return;
    try {
      await active.call(
        close ? '' : '/sessions/current',
        method: 'DELETE',
        cancel: cancel,
      );
    } on BeaconError catch (e) {
      if (e.code != 'invalid_session') rethrow;
    }
    if (room == active) await _clear();
    notice = null;
  });

  Future<void> _clear() async {
    final previous = room;
    room = null;
    previous?.dispose();
    _scheduleProbe();
    _schedule();
    if (!_disposed) notifyListeners();
    await _save();
  }

  @override
  void dispose() {
    _disposed = true;
    _renewal?.cancel();
    _cancelProbe();
    unawaited(_network.cancel());
    cancel();
    room?.dispose();
    _http.close(force: true);
    super.dispose();
  }
}

String _failure(DioException error) {
  final data = error.response?.data;
  if (data is Json && data['code'] is String) return data['code'];
  return error.response == null ? 'network' : 'invalid_response';
}

Future<Json> _api(
  Dio http,
  String origin,
  String path,
  String token, {
  String method = 'GET',
  Json? body,
  String? key,
  CancelToken? cancel,
  VoidCallback? onRetry,
}) async {
  for (var attempt = 0; ; attempt++) {
    try {
      final response = await http.request<dynamic>(
        '$origin/api/v1$path',
        data: body,
        cancelToken: cancel,
        options: Options(
          method: method,
          headers: {
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            'Idempotency-Key': ?key,
          },
          receiveTimeout: path.contains('waitMs=')
              ? const Duration(seconds: 32)
              : null,
        ),
      );
      return response.statusCode == 204
          ? <String, dynamic>{}
          : response.data as Json;
    } on DioException catch (e) {
      if (cancel?.isCancelled == true) throw const BeaconError('cancelled');
      final retryable = key != null || body?['requestId'] != null;
      if (attempt != 0 || !retryable || e.response != null) {
        throw BeaconError(_failure(e), status: e.response?.statusCode);
      }
      onRetry?.call();
    }
  }
}
