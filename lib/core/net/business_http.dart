import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'core_process.dart';
import 'network_profile.dart';
import 'proxy.dart';
import 'tls_endpoint.dart' show tlsExceptionOrigin;

/// One transport for business clients, independent of ambient HttpOverrides.
/// Only GET/HEAD can follow a redirect. Bodies (including passwords, token
/// exchanges and streamed backup writes) are never replayed by the transport.
Dio businessDio(
  BaseOptions options, {
  Uri? server,
  bool proxyPrivate = false,
  NetworkRoute routeOverride = NetworkRoute.inherit,
  bool allowBadCert = false,
  bool Function(Uri)? allowRedirect,
}) => Dio(options)
  ..httpClientAdapter = _BusinessAdapter(
    server,
    proxyPrivate,
    routeOverride,
    allowBadCert,
    allowRedirect,
  );

class _BusinessAdapter implements HttpClientAdapter {
  _BusinessAdapter(
    this.server,
    this.proxyPrivate,
    this.routeOverride,
    this.allowBadCert,
    this.allowRedirect,
  );
  final Uri? server;
  final NetworkRoute routeOverride;
  final bool proxyPrivate, allowBadCert;
  final bool Function(Uri)? allowRedirect;
  bool _closed = false;
  final _active = <HttpClient>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    if (_closed) throw StateError('client closed');
    final authority = currentCoreAuthority;
    var uri = options.uri;
    var headers = Map.of(options.headers);
    final credentials = <String>{
      for (final e in headers.entries)
        if (const {
              'x-emby-token',
              'api-key',
              'trakt-api-key',
              'simkl-api-key',
              'wetrakr-api-key',
              'authorization',
              'x-signature',
              'x-appid',
            }.contains(e.key.toLowerCase()) &&
            e.value is String)
          (e.value as String).replaceFirst(
            RegExp(r'^(?:Bearer|Basic) ', caseSensitive: false),
            '',
          ),
    }..remove('');
    for (var hop = 0; ; hop++) {
      if (_closed || currentCoreAuthority != authority) {
        throw StateError('network changed');
      }
      if (hop > 5 ||
          !{'https', 'http'}.contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.authority.contains('@') ||
          uri.hasFragment ||
          uri.port == 0 ||
          uri.port > 65535) {
        throw const HttpException('invalid business destination');
      }
      final own = server != null && sameHttpOrigin(server!, uri);
      if (!sameHttpOrigin(options.uri, uri) &&
          (uri.queryParametersAll.values
                  .expand((v) => v)
                  .any(credentials.contains) ||
              uri.pathSegments.any(credentials.contains))) {
        throw const HttpException('credential in redirect');
      }
      final http = fixedProxyClient(
        scopedAuthority(
          authority,
          emby: server != null,
          proxyPrivate: own && proxyPrivate,
          routeOverride: routeOverride,
        ),
      );
      if (own && allowBadCert) tlsExceptionOrigin[http] = server;
      _active.add(http);
      final change = coreChanges.listen((_) => http.close(force: true));
      void release() {
        _active.remove(http);
        unawaited(change.cancel());
        http.close(force: true);
      }

      try {
        final adapter = IOHttpClientAdapter(createHttpClient: () => http);
        final response = await adapter.fetch(
          options.copyWith(
            path: uri.toString(),
            baseUrl: '',
            queryParameters: {},
            headers: headers,
            followRedirects: false,
          ),
          body,
          cancel,
        );
        if ({301, 302, 303, 307, 308}.contains(response.statusCode) &&
            options.followRedirects &&
            (options.method == 'GET' || options.method == 'HEAD') &&
            body == null) {
          final location = response.headers[HttpHeaders.locationHeader]?.single;
          if (location == null) throw const HttpException('missing redirect');
          final next = uri.resolve(location);
          if (allowRedirect?.call(next) == false) {
            throw const HttpException('unexpected redirect destination');
          }
          if (!sameHttpOrigin(uri, next)) {
            headers = {
              for (final e in headers.entries)
                if (const {
                  'accept',
                  'user-agent',
                  'range',
                  'if-range',
                  'accept-encoding',
                }.contains(e.key.toLowerCase()))
                  e.key: e.value,
            };
          }
          uri = next;
          release();
          continue;
        }
        Stream<Uint8List> stream() async* {
          try {
            yield* response.stream;
          } finally {
            release();
          }
        }

        return ResponseBody(
          stream(),
          response.statusCode,
          headers: response.headers,
          statusMessage: response.statusMessage,
          isRedirect: hop > 0 || response.isRedirect,
          onClose: release,
        );
      } catch (_) {
        release();
        rethrow;
      }
    }
  }

  @override
  void close({bool force = false}) {
    _closed = true;
    if (force) {
      for (final http in _active.toList()) {
        http.close(force: true);
      }
    }
  }
}
