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
import '../../core/net/proxy.dart';
import '../../core/servers/servers.dart' show randomDeviceId;
import '../../core/storage/app_storage.dart';
import '../../core/storage/secret.dart';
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
  const BeaconError(this.code, {this.registrationUrl});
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
    request.response
      ..statusCode = valid ? 200 : 400
      ..headers.set('Cache-Control', 'no-store')
      ..headers.contentType = ContentType.text
      ..write(valid ? labels.roomLoginComplete : labels.roomLoginInvalid);
    await request.response.close();
    if (!valid) continue;
    final code = params['code']?.singleOrNull;
    if (params.containsKey('error') || code == null || code.isEmpty) {
      throw const BeaconError('denied');
    }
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
    final stored = settings?.get(_serviceKey);
    if (stored case {'origin': final String site, 'appId': final String id}) {
      try {
        service = beaconService(site, id);
      } on BeaconError {
        service = defaultBeaconService;
      }
    }
    if (saved == null) return;
    try {
      final data = jsonDecode(saved) as Json;
      origin = beaconOrigin(data['origin']);
      clientId = data['clientId'] as String;
      _discovered = data['discovered'] == true;
      _access = data['access'] as String;
      _expires = data['expires'] as int;
      _caps = data['caps'] as Json;
      _checkCapabilities(_caps, origin);
      accountName = data['accountName'] as String?;
      if (stored == null) service = beaconService(origin, clientId);
      if (data['room'] case final Json savedRoom) _attach(savedRoom);
    } on Object {
      _access = '';
    }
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
  Json _caps = {};
  BeaconRoom? room;
  bool get signedIn =>
      _access.isNotEmpty && _expires > DateTime.now().millisecondsSinceEpoch;
  bool get configured => _access.isNotEmpty;
  bool get supportsEmby => (_caps['mediaModes'] as List).contains('emby');
  String? notice;
  CancelToken? _pending;
  bool get busy => _pending != null;
  bool signingIn = false;
  String? approvalNumber;
  bool get waiting => approvalNumber != null;
  bool _disposed = false;

  // Room expiry can race a sign-in, join or sign-out already writing this key.
  Future<void> _stored = Future.value();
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
            'expires': _expires,
            'caps': _caps,
            'room': ?room?.credentials,
          }),
        );
      }
    } on Object {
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
    } on BeaconError catch (e) {
      if (e.code == 'invalid_access' && room == null) _expires = 0;
      rethrow;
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
    final audience = oidc['audience'] as String,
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
        audience == _caps['oidc']?['audience'] &&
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
          'scope': 'openid profile $scope',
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
    final access = tokens['access_token'] as String;
    final expires = tokens['expires_in'] as int;
    if (access.isEmpty ||
        expires <= 0 ||
        tokens['token_type']?.toString().toLowerCase() != 'bearer') {
      throw const BeaconError('invalid_access');
    }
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
    _access = access;
    accountName = _accountName(tokens['id_token']);
    _expires = DateTime.now().millisecondsSinceEpoch + expires * 1000;
    _caps = caps;
    await _save();
  }, login: true);

  Future<void> logout() => _run((_) async {
    if (room != null) throw const BeaconError('leave_first');
    await _save(erase: true);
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
    var result = await _api(
      _http,
      origin,
      invitation == null ? '/rooms' : '/join',
      _access,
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
          result = await _api(
            _http,
            origin,
            '/join-requests/${Uri.encodeComponent(requestId)}',
            _access,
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
    await _save();
  });

  void _attach(Json data) {
    final active = BeaconRoom(_http, origin, _caps, data);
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
    if (!_disposed) notifyListeners();
    await _save();
  }

  @override
  void dispose() {
    _disposed = true;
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
        throw BeaconError(_failure(e));
      }
      onRetry?.call();
    }
  }
}
