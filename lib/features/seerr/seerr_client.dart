import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/net/business_http.dart';
import '../../core/net/network_profile.dart';

class SeerrPasswordRequired implements Exception {
  const SeerrPasswordRequired({this.rejected = false});
  final bool rejected;
}

/// Keep HTTP bodies, addresses and request options out of UI errors and logs.
class SeerrException implements Exception {
  const SeerrException({this.badCertificate = false});
  final bool badCertificate;
}

typedef SeerrTarget = ({
  String id,
  String username,
  String userId,
  Uri base,
  bool trust,
  bool proxyPrivate,
  NetworkRoute route,
});

const _passwordPrefix = 'password.';
const seerrStoragePrefixes = [_passwordPrefix, 'seerr.session.', 'seerr.bound.'];
const _public = '/settings/public';
const _me = '/auth/me';
const _sid = 'connect.sid';

extension on SeerrTarget {
  String get binding =>
      jsonEncode([id, userId, username, base.toString(), trust]);
  String get passwordKey => '$_passwordPrefix$id';
  String get sessionKey => 'seerr.session.$id';
  String get bindingKey => 'seerr.bound.$id';
}

/// One owner per root provider container, shared by its account routes. Only
/// the secure file is serialized. Requests to different servers run in parallel.
class SeerrSessions {
  SeerrSessions(this._storage);

  final FlutterSecureStorage _storage;
  final _clients = <String, SeerrClient>{};
  final _generation = _current;
  static Object _current = Object();
  static Future<void>? _pending;
  bool _closed = false;

  static Future<T> _serial<T>(Future<T> Function() operation) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      if (previous != null) await previous;
      return await operation();
    } finally {
      if (_pending == done.future) _pending = null;
      done.complete();
    }
  }

  /// Restoring replaces the account list and restarts the app. Fence late
  /// replies *before* reading the rollback snapshot, even for a reused ID.
  static Future<void> restoring(Future<void> Function() restore) => _serial(
    () async {
      final previous = _current;
      _current = Object();
      try {
        await restore();
        // A provider first read during the restore still saw the old profiles.
        _current = Object();
      } on Object {
        _current = previous;
        rethrow;
      }
    },
  );

  void _check() {
    if (_closed || _generation != _current) throw const SeerrException();
  }

  void close() {
    _closed = true;
    for (final client in _clients.values) {
      client._close();
    }
    _clients.clear();
  }

  SeerrClient client(SeerrTarget target) {
    _check();
    final existing = _clients[target.id];
    if (existing != null) {
      if (existing._target != target) throw const SeerrException();
      return existing;
    }
    return _clients[target.id] = SeerrClient._(this, target);
  }

  ValueListenable<bool> needsPassword(SeerrTarget target) =>
      client(target)._needsPassword;

  Future<bool> _approved(SeerrTarget target) async =>
      await _storage.read(key: target.bindingKey) == target.binding;

  Future<bool> isApproved(SeerrTarget target) => _serial(() {
    _check();
    return _approved(target);
  });

  // Emby credentials belong to the account. Serialize them with session
  // updates and restores, even for accounts without a companion service.
  Future<String?> embyPassword(String id) => _serial(() {
    _check();
    return _storage.read(key: '$_passwordPrefix$id');
  });

  Future<void> saveEmbyPassword(String id, String password) => _serial(() {
    _check();
    return _storage.write(key: '$_passwordPrefix$id', value: password);
  });

  /// Revoke the old client synchronously. Cleanup is queued ahead of any
  /// request for the replacement. Logout uses only the previous destination.
  Future<void> change(
    String id,
    SeerrTarget? before,
    SeerrTarget? after, {
    bool forgetAccount = false,
  }) async {
    _check();
    _clients.remove(id)?._close();
    if (before != null && before.binding == after?.binding) return;
    final sid = await _serial(() async {
      _check();
      final approved = before != null && await _approved(before);
      final previous = approved
          ? await _storage.read(key: before.sessionKey)
          : null;
      await _storage.delete(key: 'seerr.bound.$id');
      if (forgetAccount) await _storage.delete(key: '$_passwordPrefix$id');
      await _storage.delete(key: 'seerr.session.$id');
      // A new destination needs its own approval before using the password.
      return previous;
    });
    if (before != null && sid != null) await _logout(before, sid);
  }

  static Future<void> logoutPrevious(
    SeerrTarget target,
    Map<String, String> entries,
  ) async {
    final sid = entries[target.sessionKey];
    if (sid != null && entries[target.bindingKey] == target.binding) {
      await _logout(target, sid);
    }
  }

  static Future<void> _logout(SeerrTarget target, String sid) async {
    final http = _Http(target, () {});
    http.cookies[_sid] = sid;
    await http.logout();
  }

  /// An Emby sign-in has already succeeded. A restored address needs a fresh
  /// local sign-in from Discover before it can receive any Emby passwords.
  Future<void> signedIn(
    SeerrTarget target,
    String password, {
    bool confirmed = false,
  }) async {
    try {
      await client(
        target,
      )._authenticate(password: password, fromEmby: !confirmed);
    } on SeerrException {
      // Seerr can be offline. Discover will retry on the next visit.
    } on SeerrPasswordRequired {
      // Discover asks for the password once the user opens it.
    }
  }

  /// A test has a separate cookie jar and never changes saved sign-ins.
  Future<void> test(
    SeerrTarget target,
    String? password, {
    required bool Function() current,
    bool confirmed = false,
  }) async {
    void check() {
      _check();
      if (!current()) throw const SeerrException();
    }

    final http = _Http(target, check);
    try {
      if (password == null || !confirmed) {
        password = await _serial(() async {
          check();
          if (!await _approved(target)) return null;
          return password ?? await _storage.read(key: target.passwordKey);
        });
      }
      if (password == null) {
        await http.settings();
        throw const SeerrPasswordRequired();
      }
      await http.login(password);
      final user = await http.send('GET', _me);
      if (user.statusCode == 401 || user.statusCode == 403) {
        throw const SeerrPasswordRequired(rejected: true);
      }
      if (_result(user) case {'id': int id} when id > 0) return;
      throw const SeerrException();
    } finally {
      await http.logout();
    }
  }
}

class SeerrClient {
  SeerrClient._(this._owner, this._target);

  final SeerrSessions _owner;
  final SeerrTarget _target;
  final _needsPassword = ValueNotifier(false);
  final _retired = <_Http>{};
  late _Http _http = _Http(_target, _check);
  late final Future<void> _ready = _load();
  Future<void>? _login;
  bool _closed = false;
  bool _verified = false;

  void _check() {
    _owner._check();
    if (_closed) throw const SeerrException();
  }

  void _close() {
    _closed = true;
    _http.close();
    for (final http in _retired) {
      http.close();
    }
    _needsPassword.dispose();
  }

  Future<T> _secure<T>(Future<T> Function(FlutterSecureStorage) operation) =>
      SeerrSessions._serial(() async {
        _check();
        try {
          return await operation(_owner._storage);
        } on Object {
          throw const SeerrException();
        }
      });

  Future<void> _load() => _secure((storage) async {
    if (!await _owner._approved(_target)) return;
    final sid = await storage.read(key: _target.sessionKey);
    if (sid != null && sid.isNotEmpty) _http.cookies[_sid] = sid;
  });

  Future<void> login(String password) => _authenticate(password: password);

  Future<void> _authenticate({String? password, bool fromEmby = false}) async {
    await _ready;
    while (_login != null) {
      if (password == null) return _login;
      try {
        await _login;
      } on Exception {
        // A freshly entered password may supersede a failed silent refresh.
      }
    }
    _check();
    try {
      await (_login = _signIn(password, fromEmby: fromEmby));
    } finally {
      _login = null;
    }
  }

  Future<void> _signIn(String? password, {required bool fromEmby}) async {
    final supplied = password != null;
    if (!supplied || fromEmby) {
      password = await _secure((storage) async {
        if (!await _owner._approved(_target)) return null;
        if (fromEmby) return password;
        return storage.read(key: _target.passwordKey);
      });
    }
    _check();
    if (password == null) throw const SeerrPasswordRequired();
    // A late response to an old request can only update its own cookie jar.
    final previous = _http;
    final next = _http = _Http(_target, _check);
    if (previous.inFlight > 0) {
      _retired.add(previous);
    } else {
      previous.close(force: false);
    }
    try {
      await next.login(password);
      await _secure((storage) async {
        if (supplied && !fromEmby) {
          await storage.write(key: _target.passwordKey, value: password);
        }
        await storage.write(key: _target.sessionKey, value: next.cookies[_sid]);
        await storage.write(key: _target.bindingKey, value: _target.binding);
      });
      _check();
      _needsPassword.value = false;
    } on SeerrPasswordRequired {
      next.cookies.clear();
      await _secure((storage) async {
        await storage.delete(key: _target.bindingKey);
        await storage.delete(key: _target.sessionKey);
      });
      rethrow;
    }
  }

  Future<Object?> get(String path, {Map<String, dynamic>? query}) =>
      _request('GET', path, query: query);
  Future<Object?> post(String path, {Map<String, dynamic>? data}) =>
      _request('POST', path, data: data);
  Future<Object?> put(String path, {Map<String, dynamic>? data}) =>
      _request('PUT', path, data: data);
  Future<Object?> delete(String path) => _request('DELETE', path);

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? data,
  }) async {
    if (!RegExp(r'^/[a-zA-Z0-9_-]+(?:/[a-zA-Z0-9_-]+)*$').hasMatch(path)) {
      throw const SeerrException();
    }
    await _ready;
    _check();
    if (method == 'GET' && path == _public) return _http.settings();
    try {
      await _login;
      if (!_http.cookies.containsKey(_sid)) await _authenticate();
      for (var attempt = 0; ; attempt++) {
        final http = _http;
        final sid = http.cookies[_sid];
        if (sid == null) throw const SeerrPasswordRequired();
        // A concurrent refresh may finish before this request's 403 arrives.
        // Keep its original session available for the permission check.
        http.inFlight++;
        final Response<String> response;
        final bool expired;
        try {
          response = await http.send(method, path, query: query, data: data);
          expired = await http.unauthenticated(path, response);
        } finally {
          if (--http.inFlight == 0 && _retired.remove(http)) {
            http.close(force: false);
          }
        }
        if (expired) {
          if (attempt > 0) throw const SeerrPasswordRequired(rejected: true);
          if (http == _http) {
            await _authenticate();
          } else {
            await _login;
          }
          continue;
        }
        final result = _result(response);
        if (http == _http && sid != http.cookies[_sid]) {
          await _secure((storage) async {
            if (http != _http || !await _owner._approved(_target)) return;
            await storage.write(
              key: _target.sessionKey,
              value: http.cookies[_sid],
            );
          });
        }
        _check();
        _verified = true;
        return result;
      }
    } on SeerrPasswordRequired {
      if (_verified && !_closed) _needsPassword.value = true;
      rethrow;
    }
  }
}

Object? _result(Response<String> response) {
  final status = response.statusCode ?? 0;
  if (status < 200 || status >= 300) throw const SeerrException();
  final data = response.data;
  if (data == null || data.isEmpty) return null;
  try {
    return jsonDecode(data);
  } on FormatException {
    throw const SeerrException();
  }
}

bool _csrfRejected(Response<String> response) =>
    response.statusCode == 403 &&
    RegExp('csrf|xsrf', caseSensitive: false).hasMatch(response.data ?? '');

class _Http {
  _Http(this.target, this.check)
    : dio = businessDio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          sendTimeout: const Duration(seconds: 10),
          contentType: Headers.jsonContentType,
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (_) => true,
        ),
        server: target.base,
        proxyPrivate: target.proxyPrivate,
        routeOverride: target.route,
        allowBadCert: target.trust && target.base.scheme == 'https',
      );

  final SeerrTarget target;
  final void Function() check;
  final Dio dio;
  final cookies = <String, String>{};
  int inFlight = 0;
  Future<Object?>? _settings;

  void close({bool force = true}) => dio.close(force: force);

  Future<void> login(String password) async {
    final response = await send(
      'POST',
      '/auth/jellyfin',
      data: {
        'username': target.username,
        'password': password,
        // Match Seerr's web login when it creates a new Emby user.
        'email': target.username,
      },
    );
    if ({400, 401, 403}.contains(response.statusCode) &&
        !_csrfRejected(response)) {
      throw const SeerrPasswordRequired(rejected: true);
    }
    _result(response);
    if (!cookies.containsKey(_sid)) throw const SeerrException();
  }

  Future<void> logout() async {
    try {
      if (cookies.containsKey(_sid)) {
        await send('POST', '/auth/logout').timeout(const Duration(seconds: 2));
      }
    } on Object {
      // Local removal must also work when the service is unreachable.
    } finally {
      close();
    }
  }

  Future<Object?> settings() => _settings ??= _fetch(
    'GET',
    _public,
  ).then(_result).whenComplete(() => _settings = null);

  Future<bool> unauthenticated(String path, Response<String> response) async {
    if (response.statusCode == 401) return true;
    if (response.statusCode != 403 || _csrfRejected(response)) return false;
    if (path == _me) return true;
    // Seerr also answers 403 for ordinary permission failures. Verify the
    // session before repeating any write or attempting a new sign-in.
    final me = await _fetch('GET', _me);
    return me.statusCode == 401 || me.statusCode == 403;
  }

  Future<Response<String>> send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? data,
  }) async {
    if (method == 'GET') return _fetch(method, path, query: query);
    if (!cookies.containsKey('_csrf') || !cookies.containsKey('XSRF-TOKEN')) {
      await settings();
    }
    final first = await _fetch(method, path, data: data);
    if (!_csrfRejected(first)) return first;
    cookies.remove('_csrf');
    cookies.remove('XSRF-TOKEN');
    await settings();
    return _fetch(method, path, data: data);
  }

  Future<Response<String>> _fetch(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? data,
  }) async {
    check();
    final token = cookies['XSRF-TOKEN'];
    try {
      final response = await dio.request<String>(
        '${target.base}/api/v1$path',
        data: data,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {
            if (cookies.isNotEmpty)
              HttpHeaders.cookieHeader: cookies.entries
                  .map((e) => '${e.key}=${e.value}')
                  .join('; '),
            if (method != 'GET' && token != null)
              'X-XSRF-TOKEN': Uri.decodeComponent(token),
          },
        ),
      );
      check();
      for (final raw
          in response.headers[HttpHeaders.setCookieHeader] ??
              const <String>[]) {
        _accept(raw);
      }
      return response;
    } on DioException catch (error) {
      throw SeerrException(
        badCertificate:
            error.type == DioExceptionType.badCertificate ||
            error.error is HandshakeException,
      );
    } on Object {
      throw const SeerrException();
    }
  }

  void _accept(String raw) {
    final Cookie cookie;
    try {
      cookie = Cookie.fromSetCookieValue(raw);
    } on FormatException {
      return;
    }
    if (!const {_sid, '_csrf', 'XSRF-TOKEN'}.contains(cookie.name) ||
        cookie.secure && target.base.scheme != 'https') {
      return;
    }
    final domain = cookie.domain?.toLowerCase().replaceFirst(
      RegExp(r'^\.'),
      '',
    );
    if (domain != null &&
        target.base.host != domain &&
        !target.base.host.endsWith('.$domain')) {
      return;
    }
    if (cookie.value.isEmpty ||
        (cookie.maxAge != null
            ? cookie.maxAge! <= 0
            : cookie.expires?.isBefore(DateTime.now()) == true)) {
      cookies.remove(cookie.name);
    } else {
      cookies[cookie.name] = cookie.value;
    }
  }
}
