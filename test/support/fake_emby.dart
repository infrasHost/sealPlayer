import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sealplayer2/core/emby/emby_auth.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';

typedef StubResponse = FutureOr<Object?> Function(RequestOptions request);

/// Answers every request with what [response] returns: a JSON body for status 200, or a
/// `(status, body)` record.
class StubHttpAdapter implements HttpClientAdapter {
  StubHttpAdapter(this.response);

  final StubResponse response;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final payload = await Future<Object?>.sync(() => response(options));
    final (status, body) = payload is (int, Object?) ? payload : (200, payload);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

EmbyClient stubClient(
  StubHttpAdapter adapter, {
  String server = 'http://example.test',
  String userId = 'user-1',
  String token = 'token-1',
}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return EmbyClient(
    serverUrl: server,
    credentials: EmbyCredentials(
      deviceId: 'test-device',
      version: '0.0.0',
      userId: userId,
      token: token,
    ),
    dio: dio,
  );
}

Map<String, Object?> emptyItems() => {
      'Items': <Object?>[],
      'TotalRecordCount': 0,
    };
