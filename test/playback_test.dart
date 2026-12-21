import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/player/playback_logic.dart';
import 'package:sealplayer2/player/playback_reporter.dart';
import 'package:sealplayer2/player/playback_session.dart';
import 'package:sealplayer2/player/player_prefs.dart';

import 'support/fake_emby.dart';

MediaStream _stream(int index, MediaStreamType type, {bool external = false}) =>
    MediaStream(index: index, type: type, isExternal: external);

void main() {
  test('watched threshold and end/credits share one report per viewing', () {
    final progress = WatchedProgress();
    expect(progress.reached(84.99,100,85), isFalse);
    expect(progress.reached(85,100,85), isTrue);
    expect(progress.reached(95,100,85), isFalse);
    expect(progress.reached(100,100,85,ended:true), isFalse);
    progress.reset();
    expect(progress.reached(20,0,70),isFalse);
    expect(progress.reached(75,100,95,ended:true),isTrue);
  });
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlaybackSession retry', () {
    late PlaybackSession session;
    late Box<Object?> box;
    late StubHttpAdapter adapter;
    const host = MethodChannel('sealplayer/video_host');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final delayed = Completer<Object?>();
    var failDetails = false;
    var failInfo = false;

    setUp(() async {
      failDetails = false;
      failInfo = false;
      messenger.setMockMethodCallHandler(
        host,
        (call) async => throw PlatformException(code: 'no-window'),
      );
      box = await Hive.openBox<Object?>('playback', bytes: Uint8List(0));
      adapter = StubHttpAdapter((request) {
        if (request.path.endsWith('/slow')) return delayed.future;
        if (request.path.endsWith('/PlaybackInfo')) {
          if (failInfo) return (503, {});
          return {
            'MediaSources': [
              {
                'Id': 'default',
                'Container': 'mkv',
                'DefaultAudioStreamIndex': 1,
                'DefaultSubtitleStreamIndex': 3,
                'MediaStreams': [
                  {'Type': 'Audio', 'Index': 1},
                  {'Type': 'Audio', 'Index': 2},
                  {'Type': 'Subtitle', 'Index': 3},
                  {'Type': 'Subtitle', 'Index': 4},
                ],
              },
              {
                'Id': 'other',
                'Name': '2160p HDR',
                'Container': 'mkv',
                'DefaultSubtitleStreamIndex': 4,
                'MediaStreams': [
                  {'Type': 'Audio', 'Index': 2},
                  {'Type': 'Subtitle', 'Index': 4},
                ],
              },
            ],
          };
        }
        if (failDetails) return (503, {});
        return {'Id': request.path.split('/').last, 'Name': 'Test'};
      });
      session = PlaybackSession(stubClient(adapter), box, accountId: 'account');
    });

    tearDown(() async {
      await session.close();
      messenger.setMockMethodCallHandler(host, null);
      await Hive.close();
    });

    Iterable<String> targets() => adapter.requests
        .where((request) => request.path.startsWith('/Users/'))
        .map((request) => request.path.split('/').last);

    test('a failed first request can retry before any item exists', () async {
      failDetails = true;
      await session.open('e1');
      expect(session.error, isNotNull);
      session.retry();
      await pumpEventQueue();
      expect(targets(), ['e1', 'e1']);
    });

    test('a replay waits until the closing player releases the video host', () async {
      final hostCalls = <String>[];
      final creating = Completer<void>();
      final firstCreate = Completer<int>();
      messenger.setMockMethodCallHandler(host, (call) async {
        hostCalls.add(call.method);
        if (call.method == 'destroy') return null;
        if (!creating.isCompleted) {
          creating.complete();
          return firstCreate.future;
        }
        throw PlatformException(code: 'second-window-failed');
      });
      final firstOpening = session.open('first');
      await creating.future;
      final firstClosing = session.close();
      final second = PlaybackSession(stubClient(adapter), box);
      final secondOpening = second.open('second');
      await pumpEventQueue();
      expect(second.item?.id, 'second');
      expect(hostCalls, ['create']);
      firstCreate.complete(0);
      await Future.wait([firstOpening, firstClosing, secondOpening]);
      expect(hostCalls, ['create', 'destroy', 'create']);
      expect(second.error, isA<PlatformException>());
      await second.close();
    });

    test('closing a queued session releases its host lease', () async {
      final hostCalls = <String>[];
      final creating = Completer<void>();
      final firstCreate = Completer<int>();
      messenger.setMockMethodCallHandler(host, (call) async {
        hostCalls.add(call.method);
        if (call.method == 'destroy') return null;
        if (!creating.isCompleted) {
          creating.complete();
          return firstCreate.future;
        }
        throw PlatformException(code: 'next-window-failed');
      });
      final firstOpening = session.open('first');
      await creating.future;
      final firstClosing = session.close();
      final queued = PlaybackSession(stubClient(adapter), box);
      final queuedOpening = queued.open('queued');
      await pumpEventQueue();
      final queuedClosing = queued.close();
      firstCreate.complete(0);
      await Future.wait([firstOpening, firstClosing, queuedOpening, queuedClosing]);
      final next = PlaybackSession(stubClient(adapter), box);
      await next.open('next');
      expect(next.error, isA<PlatformException>());
      expect(hostCalls, ['create', 'destroy', 'create']);
      await next.close();
    });

    test(
      'failed playback info retries the new episode with its own start and tracks',
      () async {
        await session.open('e1');
        expect(session.item?.id, 'e1');
        failInfo = true;
        await session.open(
          'e2',
          startTicks: 123450000,
          selection: const PlaybackSelection(
            sourceId: 'other',
            audioIndex: 2,
            subtitleIndex: -1,
          ),
        );
        failInfo = false;
        session.retry();
        await pumpEventQueue();
        expect(targets(), ['e1', 'e2', 'e2']);
        expect(session.item?.id, 'e2');
        expect(session.position, 12.345);
        expect(session.source?.id, 'other');
        expect(session.audioIndex, 2);
        expect(session.subtitleIndex, isNull);
      },
    );

    test(
      'series links and picker use the same account and episode version, including subtitle off',
      () async {
        final key = versionKey('account', 'e1');
        await box.put(key, 'other');
        await box.put(versionKey('another', 'e1'), 'default');
        await session.open(
          'e1',
          selection: PlaybackSelection.fromQuery(
            Uri.parse(playPath('e1')).queryParameters,
          ),
        );
        expect((session.source?.id, session.subtitleIndex), ('other', 4));
        await session.open('e1');
        expect(session.source?.id, 'other');
        await session.open(
          'e1',
          selection: const PlaybackSelection(subtitleIndex: -1),
        );
        expect((session.source?.id, session.subtitleIndex), ('other', null));
        await session.open(
          'e1',
          selection: const PlaybackSelection(
            sourceId: 'removed',
            audioIndex: 2,
          ),
        );
        expect((session.source?.id, session.audioIndex), ('other', null));
        expect(box.get(key), 'other');
        await box.put(key, 'removed');
        await session.open('e1');
        expect(
          (session.source?.id, session.audioIndex, session.subtitleIndex),
          ('default', 1, 3),
        );
      },
    );

    test(
      'switching versions keeps position and uses the new defaults even for overlapping track IDs',
      () async {
        await session.open(
          'e1',
          startTicks: 123450000,
          selection: const PlaybackSelection(
            sourceId: 'other',
            audioIndex: 2,
            subtitleIndex: -1,
            secondaryIndex: 4,
          ),
        );
        session.setSource(session.sources.first);
        await pumpEventQueue();
        expect((session.source?.id, session.position), ('default', 12.345));
        expect(
          (session.audioIndex, session.subtitleIndex, session.secondaryIndex),
          (1, 3, null),
        );
        expect(box.get(versionKey('account', 'e1')), 'default');
      },
    );

    test('an automatically chosen version stays automatic when reopening the tracks', () async {
      await box.put(prefVersionRules.key, '2160p');
      await session.open('movie');
      expect(session.source?.id, 'other');
      await session.open('movie', selection: session.currentSelection);
      expect(box.get(versionKey('account', 'movie')), isNull);
      await box.put(prefVersionRules.key, '1080p');
      await session.open('movie');
      expect(session.source?.id, 'default');
    });

    test('a late response cannot replace the newer retry target', () async {
      final old = session.open('slow');
      await pumpEventQueue();
      failDetails = true;
      await session.open('e2');
      delayed.complete({'Id': 'slow', 'Name': 'Old'});
      await old;
      session.retry();
      await pumpEventQueue();
      expect(targets(), ['slow', 'e2', 'e2']);
      expect(adapter.requests, hasLength(3));
    });
  });

  test(
    'chooseSource prefers the remembered version and falls back to the first',
    () {
      final sources = [MediaSourceInfo(id: 'a'), MediaSourceInfo(id: 'b')];
      expect(chooseSource(sources, 'b').id, 'b');
      expect(chooseSource(sources, 'gone').id, 'a');
      expect(chooseSource(sources, null).id, 'a');
    },
  );

  test(
    'embeddedTrackId counts streams of one kind in file order and skips external ones',
    () {
      final source = MediaSourceInfo(
        id: 's',
        mediaStreams: [
          _stream(0, MediaStreamType.subtitle, external: true),
          _stream(1, MediaStreamType.video),
          _stream(2, MediaStreamType.audio),
          _stream(3, MediaStreamType.audio),
          _stream(4, MediaStreamType.subtitle),
          _stream(5, MediaStreamType.subtitle),
        ],
      );
      expect(embeddedTrackId(source, source.mediaStreams[3]), 2);
      expect(embeddedTrackId(source, source.mediaStreams[5]), 2);
      expect(embeddedTrackId(source, source.mediaStreams[0]), isNull);
    },
  );

  test(
    'an end before 90% of the duration is a failure, and retries back off',
    () {
      expect(endedEarly(position: 600, duration: 3600), isTrue);
      expect(endedEarly(position: 3590, duration: 3600), isFalse);
      expect(
        endedEarly(position: 10, duration: 0),
        isFalse,
        reason: 'unknown duration',
      );
      expect(
        [for (var i = 1; i <= maxRetries; i++) retryDelay(i).inSeconds],
        [1, 2, 4, 8, 8],
      );
    },
  );

  test('episode and chapter navigation', () {
    final episodes = [
      for (final id in ['a', 'b', 'c']) BaseItem(id: id, name: id),
    ];
    expect(nextEpisode(episodes, episodes[0])!.id, 'b');
    expect(nextEpisode(episodes, episodes[2]), isNull);
    expect(previousEpisode(episodes, episodes[0]), isNull);
    expect(nextEpisode(episodes, BaseItem(id: 'x', name: 'x')), isNull);

    const starts = [0.0, 100.0, 200.0];
    expect(nextChapterStart(starts, 150), 200);
    expect(nextChapterStart(starts, 250), isNull);
    expect(
      previousChapterStart(starts, 150),
      100,
      reason: 'back to the start of this chapter',
    );
    expect(
      previousChapterStart(starts, 101),
      0,
      reason: 'within 3 s: the chapter before',
    );
  });

  test(
    'screenshot names are valid Windows file names; positions format compactly',
    () {
      expect(
        screenshotName('Movie: Part 1/2?', 3723.9, 'png'),
        'Movie_ Part 1_2__01h02m03s.png',
      );
      expect(screenshotName('', 5, 'jpg'), 'screenshot_00h00m05s.jpg');
      expect(formatPosition(3723), '1:02:03');
      expect(formatPosition(65), '1:05');
      expect(formatPosition(double.nan), '0:00');
    },
  );

  group('PlaybackReporter', () {
    late List<String> calls;
    late DateTime clock;
    late bool serverDown;
    late PlaybackReporter reporter;
    Completer<void>? pendingStart;

    setUp(() {
      calls = [];
      clock = DateTime(2026);
      serverDown = false;
      pendingStart = null;
      final adapter = StubHttpAdapter((request) {
        if (serverDown) throw StateError('down');
        final body = request.data as Map<String, dynamic>;
        calls.add(
          '${request.path.split('/').last}:${body['EventName'] ?? ''}:${body['PositionTicks']}',
        );
        if (request.path.endsWith('/Playing') && pendingStart != null) {
          return pendingStart!.future.then((_) => <String, Object?>{});
        }
        return <String, Object?>{};
      });
      var position = 0.0;
      reporter = PlaybackReporter(
        stubClient(adapter),
        itemId: 'i',
        mediaSourceId: 's',
        playSessionId: 'p',
        playMethod: PlayMethod.directPlay,
        now: () => clock,
        read: () => (
          position: position += 1,
          paused: false,
          muted: false,
          volume: 100,
          speed: 1.0,
          audioIndex: 1,
          subtitleIndex: null,
        ),
      );
    });

    test(
      'an early exit freezes the old position and stops once after a delayed start',
      () async {
        pendingStart = Completer<void>();
        final starting = reporter.tick();
        await pumpEventQueue();
        final stopping = reporter.stopped();
        final closing = reporter.stopped();
        reporter.read();
        await pumpEventQueue();
        expect(calls, ['Playing::10000000']);
        pendingStart!.complete();
        await Future.wait([starting, stopping, closing]);
        expect(calls, ['Playing::10000000', 'Stopped::20000000']);
      },
    );

    test(
      'a slow start is shared across ticks and a rejected start sends no stop',
      () async {
        pendingStart = Completer<void>();
        final starting = reporter.tick();
        clock = clock.add(const Duration(seconds: 11));
        final later = reporter.tick();
        await pumpEventQueue();
        final stopping = reporter.stopped();
        pendingStart!.completeError(StateError('down'));
        await Future.wait([starting, later, stopping]);
        expect(calls, ['Playing::10000000']);
      },
    );

    test(
      'starts once, then reports progress every 10 seconds and on events',
      () async {
        await reporter.tick();
        await reporter.tick();
        expect(calls, ['Playing::10000000']);

        clock = clock.add(const Duration(seconds: 10));
        await reporter.tick();
        await reporter.event(ProgressEvent.pause);
        await reporter.stopped();
        await reporter.stopped();
        await reporter.tick();
        expect(calls.skip(1), [
          'Progress:TimeUpdate:20000000',
          'Progress:Pause:30000000',
          'Stopped::40000000',
        ]);
      },
    );

    test(
      'retries the start report, and sends nothing else before it succeeds',
      () async {
        serverDown = true;
        await reporter.tick();
        await reporter.event(ProgressEvent.pause);
        await reporter.stopped();
        expect(calls, isEmpty);

        serverDown = false;
        clock = clock.add(const Duration(seconds: 10));
        await reporter.tick();
        expect(calls.single, startsWith('Playing:'));
      },
    );
  });
}
