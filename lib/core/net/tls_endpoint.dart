import 'dart:io';

bool sameHttpOrigin(Uri server, Uri target) =>
    (server.scheme == 'http' || server.scheme == 'https') &&
    server.scheme == target.scheme &&
    server.host.isNotEmpty &&
    server.host == target.host &&
    server.port == target.port &&
    server.userInfo.isEmpty &&
    target.userInfo.isEmpty;

/// A certificate exception is valid only for this HTTPS scheme, host and effective port.
bool matchesTlsEndpoint(Uri server, Uri target) =>
    server.scheme == 'https' && sameHttpOrigin(server, target);

final tlsExceptionOrigin = Expando<Uri>();

HttpClient serverHttpClient(Uri endpoint, {SecurityContext? context}) {
  final client = HttpClient(context: context)
    ..badCertificateCallback = (_, host, port) =>
        endpoint.scheme == 'https' &&
        host.toLowerCase() == endpoint.host &&
        port == endpoint.port;
  tlsExceptionOrigin[client] = endpoint;
  return client;
}
