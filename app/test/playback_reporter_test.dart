/// Verifies the event -> Emby endpoint mapping and throttling in
/// [PlaybackReporter], driving a real [EmbyClient] whose Dio uses a recording
/// adapter (no network).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/emby/emby_auth.dart';
import 'package:sealplayer/emby/emby_client.dart';
import 'package:sealplayer/emby/models/enums.dart';
import 'package:sealplayer/player/playback_reporter.dart';
import 'package:sealplayer/player/player_events.dart';

/// Records every request path + body and returns an empty 200, so the real
/// EmbyClient code path (interceptors, serialization) runs without a server.
class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({this.failStarts = 0});

  final List<({String path, String? body})> calls = [];
  int failStarts;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // options.data is still the raw Map here (dio serializes downstream); encode
    // it ourselves so assertions can match the JSON the server would receive.
    final data = options.data;
    final body = data == null ? null : jsonEncode(data);
    calls.add((path: options.path, body: body));
    if (failStarts > 0 && options.path == '/Sessions/Playing') {
      failStarts--;
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

EmbyClient _client(_RecordingAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local'));
  dio.httpClientAdapter = adapter;
  return EmbyClient(
    serverUrl: 'http://test.local',
    credentials: const EmbyCredentials(deviceId: 'dev')
        .copyWith(userId: 'u', token: 't'),
    dio: dio,
  );
}

PlaybackReporter _reporter(EmbyClient client, {Duration? interval}) =>
    PlaybackReporter(
      client: client,
      itemId: 'item1',
      mediaSourceId: 'src1',
      playSessionId: 'sess1',
      playMethod: PlayMethod.directStream,
      runTimeTicks: 72000000000,
      progressInterval: interval ?? const Duration(seconds: 10),
      pingInterval: const Duration(hours: 1), // keep ping out of these tests
    );

void main() {
  group('PlaybackReporter mapping', () {
    test('file-loaded issues exactly one Start', () async {
      final adapter = _RecordingAdapter();
      final reporter = _reporter(_client(adapter));

      await reporter.handle(const PlayerEvent(
        kind: PlayerEventKind.fileLoaded,
        timePos: 0,
      ));
      // A second file-loaded must not start again.
      await reporter.handle(const PlayerEvent(
        kind: PlayerEventKind.fileLoaded,
        timePos: 0,
      ));

      final starts =
          adapter.calls.where((c) => c.path == '/Sessions/Playing').toList();
      expect(starts, hasLength(1));
      await reporter.dispose();
    });

    test('pause and seek report Progress immediately with correct EventName',
        () async {
      final adapter = _RecordingAdapter();
      final reporter = _reporter(_client(adapter));

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      await reporter
          .handle(const PlayerEvent(kind: PlayerEventKind.pause, paused: true));
      await reporter
          .handle(const PlayerEvent(kind: PlayerEventKind.seek, timePos: 42.0));

      final progress = adapter.calls
          .where((c) => c.path == '/Sessions/Playing/Progress')
          .toList();
      expect(progress, hasLength(2));
      expect(progress[0].body, contains('"EventName":"Pause"'));
      // Emby has no dedicated Seek event; a seek is an immediate TimeUpdate.
      expect(progress[1].body, contains('"EventName":"TimeUpdate"'));
      // The seek position was converted to ticks (42s * 1e7).
      expect(progress[1].body, contains('"PositionTicks":420000000'));
      await reporter.dispose();
    });

    test('time-pos Progress is throttled to progressInterval', () async {
      final adapter = _RecordingAdapter();
      // Zero interval so every time-pos passes the throttle gate.
      final reporter = _reporter(_client(adapter), interval: Duration.zero);

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      await reporter
          .handle(const PlayerEvent(kind: PlayerEventKind.timePos, timePos: 1));
      await reporter
          .handle(const PlayerEvent(kind: PlayerEventKind.timePos, timePos: 2));

      final progress = adapter.calls
          .where((c) => c.path == '/Sessions/Playing/Progress')
          .toList();
      expect(progress.length, greaterThanOrEqualTo(2));
      expect(progress.first.body, contains('"EventName":"TimeUpdate"'));
      await reporter.dispose();
    });

    test('a long interval suppresses time-pos Progress', () async {
      final adapter = _RecordingAdapter();
      final reporter =
          _reporter(_client(adapter), interval: const Duration(hours: 1));

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      await reporter
          .handle(const PlayerEvent(kind: PlayerEventKind.timePos, timePos: 5));

      final progress = adapter.calls
          .where((c) => c.path == '/Sessions/Playing/Progress')
          .toList();
      expect(progress, isEmpty);
      await reporter.dispose();
    });

    test('end-file issues Stopped once, error reason marks Failed', () async {
      final adapter = _RecordingAdapter();
      final reporter = _reporter(_client(adapter));

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      await reporter.handle(const PlayerEvent(
        kind: PlayerEventKind.endFile,
        timePos: 120.0,
        reason: 'error',
      ));
      // A second stop is a no-op.
      await reporter.stop(failed: false);

      final stops = adapter.calls
          .where((c) => c.path == '/Sessions/Playing/Stopped')
          .toList();
      expect(stops, hasLength(1));
      expect(stops.first.body, contains('"Failed":true'));
      expect(stops.first.body, contains('"PositionTicks":1200000000'));
      await reporter.dispose();
    });

    test(
        'end-file before file-loaded is ignored (stale event of a previous item)',
        () async {
      final adapter = _RecordingAdapter();
      final reporter = _reporter(_client(adapter));

      await reporter.handle(const PlayerEvent(
        kind: PlayerEventKind.endFile,
        timePos: 1400.0,
        reason: 'stop',
      ));
      expect(adapter.calls, isEmpty);
      expect(reporter.started, isFalse);

      // The reporter is still live: the new item's file-loaded starts it.
      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      expect(adapter.calls.map((c) => c.path), ['/Sessions/Playing']);
      await reporter.dispose();
    });

    test('stop before start never reports Stopped', () async {
      final adapter = _RecordingAdapter();
      final reporter = _reporter(_client(adapter));
      await reporter.stop(failed: false);
      expect(adapter.calls, isEmpty);
    });

    test('a failed Start stays unstarted and retries on the next time-pos',
        () async {
      final adapter = _RecordingAdapter(failStarts: 1);
      final reporter = _reporter(_client(adapter));

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      expect(reporter.started, isFalse);
      expect(adapter.calls, hasLength(1)); // only the failed Start

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.timePos, timePos: 12.0));
      expect(reporter.started, isTrue);
      final starts =
          adapter.calls.where((c) => c.path == '/Sessions/Playing').toList();
      expect(starts, hasLength(2));
      await reporter.dispose();
    });

    test('end-file with 0 time_pos keeps the last known position', () async {
      final adapter = _RecordingAdapter();
      final reporter = _reporter(_client(adapter));

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.timePos, timePos: 300.0));
      await reporter.handle(const PlayerEvent(
        kind: PlayerEventKind.endFile,
        timePos: 0,
        reason: 'eof',
      ));

      final stops = adapter.calls
          .where((c) => c.path == '/Sessions/Playing/Stopped')
          .toList();
      expect(stops, hasLength(1));
      expect(stops.single.body, contains('"PositionTicks":3000000000'));
      expect(reporter.positionSeconds, 300.0);
      await reporter.dispose();
    });

    test('updateClient sends later reports through the new client', () async {
      final oldAdapter = _RecordingAdapter();
      final newAdapter = _RecordingAdapter();
      final reporter = _reporter(_client(oldAdapter));

      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.fileLoaded, timePos: 0));
      expect(oldAdapter.calls.map((c) => c.path), ['/Sessions/Playing']);

      reporter.updateClient(_client(newAdapter));
      await reporter.handle(
          const PlayerEvent(kind: PlayerEventKind.seek, timePos: 30.0));
      await reporter.handle(const PlayerEvent(
        kind: PlayerEventKind.endFile,
        timePos: 30.0,
        reason: 'eof',
      ));

      expect(newAdapter.calls.map((c) => c.path), [
        '/Sessions/Playing/Progress',
        '/Sessions/Playing/Stopped',
      ]);
      expect(oldAdapter.calls.map((c) => c.path), ['/Sessions/Playing']);
      await reporter.dispose();
    });
  });
}
