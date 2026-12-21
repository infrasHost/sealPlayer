import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'tls_endpoint.dart';

/// dart:io's authenticated HTTP proxy URL attaches Proxy-Authorization to the
/// HTTPS request *inside* CONNECT too. Authenticate the outer CONNECT ourselves;
/// only the TLS socket, never the proxy credential, goes to the HTTPS client.
HttpClient routeCoreHttp(
  HttpClient client,
  String Function() authority,
  SecurityContext? context, {
  Uri? origin,
}) {
  client.findProxy = (uri) {
    if (origin != null && !sameHttpOrigin(origin, uri)) {
      throw const HttpException('cross-origin redirect');
    }
    final endpoint = authority(); // Reject even pooled requests while offline.
    // DIRECT here means the SDK uses the socket returned by our mandatory factory
    // as-is. The factory only dials loopback; it never dials the URI's host.
    return uri.scheme == 'https' ? 'DIRECT' : 'PROXY $endpoint';
  };
  client.connectionFactory = (uri, proxyHost, proxyPort) async {
    final proxy = Uri.parse('http://${authority()}');
    if (proxy.host != '127.0.0.1') throw StateError('invalid core listener');
    final task = await Socket.startConnect(
      InternetAddress.loopbackIPv4,
      proxy.port,
    );
    if (uri.scheme != 'https') return task;
    Socket? active;
    var cancelled = false;
    void cancel() {
      cancelled = true;
      active?.destroy();
      task.cancel();
    }

    Future<Socket> connect() async {
      final socket = active = await task.socket;
      try {
        if (cancelled) throw const SocketException('connection cancelled');
        final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
        final dest = '$host:${uri.port}';
        final auth = base64Encode(utf8.encode(proxy.userInfo));
        socket.write(
          'CONNECT $dest HTTP/1.1\r\nHost: $dest\r\nProxy-Authorization: Basic $auth\r\n\r\n',
        );
        final ready = Completer<void>();
        final header = <int>[];
        final subscription = socket.listen(
          (chunk) {
            if (ready.isCompleted) return;
            if (header.length + chunk.length > 8192) {
              ready.completeError(const HttpException('invalid core response'));
              return;
            }
            header.addAll(chunk);
            final text = latin1.decode(header);
            if (!text.contains('\r\n\r\n')) return;
            if (text.endsWith('\r\n\r\n') &&
                RegExp(r'^HTTP/1\.[01] 200(?: |\r)').hasMatch(text)) {
              ready.complete();
            } else {
              ready.completeError(const HttpException('core tunnel rejected'));
            }
          },
          onError: (Object e) {
            if (!ready.isCompleted) ready.completeError(e);
          },
          onDone: () {
            if (!ready.isCompleted) {
              ready.completeError(const HttpException('core disconnected'));
            }
          },
        );
        await ready.future;
        subscription.pause();
        final endpoint = tlsExceptionOrigin[client];
        final secure = active = await SecureSocket.secure(
          socket,
          host: uri.host,
          context: context,
          onBadCertificate: (_) =>
              endpoint != null && matchesTlsEndpoint(endpoint, uri),
        );
        if (cancelled) {
          secure.destroy();
          throw const SocketException('connection cancelled');
        }
        return secure;
      } catch (_) {
        socket.destroy();
        rethrow;
      }
    }

    final connected = connect().timeout(
      client.connectionTimeout ?? const Duration(seconds: 15),
      onTimeout: () {
        cancel();
        throw const SocketException('core connection timed out');
      },
    );
    return ConnectionTask.fromSocket(connected, cancel);
  };
  return client;
}
