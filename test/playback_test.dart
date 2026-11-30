import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/player/playback_logic.dart';
import 'package:sealplayer2/player/playback_reporter.dart';

import 'support/fake_emby.dart';

MediaStream _stream(int index, MediaStreamType type, {bool external = false}) =>
    MediaStream(index: index, type: type, isExternal: external);

void main() {
  test('chooseSource prefers the remembered version and falls back to the first', () {
    final sources = [MediaSourceInfo(id: 'a'), MediaSourceInfo(id: 'b')];
    expect(chooseSource(sources, 'b').id, 'b');
    expect(chooseSource(sources, 'gone').id, 'a');
    expect(chooseSource(sources, null).id, 'a');
  });

  test('embeddedTrackId counts streams of one kind in file order and skips external ones', () {
    final source = MediaSourceInfo(id: 's', mediaStreams: [
      _stream(0, MediaStreamType.subtitle, external: true),
      _stream(1, MediaStreamType.video),
      _stream(2, MediaStreamType.audio),
      _stream(3, MediaStreamType.audio),
      _stream(4, MediaStreamType.subtitle),
      _stream(5, MediaStreamType.subtitle),
    ]);
    expect(embeddedTrackId(source, source.mediaStreams[3]), 2);
    expect(embeddedTrackId(source, source.mediaStreams[5]), 2);
    expect(embeddedTrackId(source, source.mediaStreams[0]), isNull);
  });

  test('an end before 90% of the duration is a failure, and retries back off', () {
    expect(endedEarly(position: 600, duration: 3600), isTrue);
    expect(endedEarly(position: 3590, duration: 3600), isFalse);
    expect(endedEarly(position: 10, duration: 0), isFalse, reason: 'unknown duration');
    expect([for (var i = 1; i <= maxRetries; i++) retryDelay(i).inSeconds], [1, 2, 4, 8, 8]);
  });

  test('episode and chapter navigation', () {
    final episodes = [for (final id in ['a', 'b', 'c']) BaseItem(id: id, name: id)];
    expect(nextEpisode(episodes, episodes[0])!.id, 'b');
    expect(nextEpisode(episodes, episodes[2]), isNull);
    expect(previousEpisode(episodes, episodes[0]), isNull);
    expect(nextEpisode(episodes, BaseItem(id: 'x', name: 'x')), isNull);

    const starts = [0.0, 100.0, 200.0];
    expect(nextChapterStart(starts, 150), 200);
    expect(nextChapterStart(starts, 250), isNull);
    expect(previousChapterStart(starts, 150), 100, reason: 'back to the start of this chapter');
    expect(previousChapterStart(starts, 101), 0, reason: 'within 3 s: the chapter before');
  });

  test('screenshot names are valid Windows file names; positions format compactly', () {
    expect(screenshotName('Movie: Part 1/2?', 3723.9, 'png'), 'Movie_ Part 1_2__01h02m03s.png');
    expect(screenshotName('', 5, 'jpg'), 'screenshot_00h00m05s.jpg');
    expect(formatPosition(3723), '1:02:03');
    expect(formatPosition(65), '1:05');
    expect(formatPosition(double.nan), '0:00');
  });

  group('PlaybackReporter', () {
    late List<String> calls;
    late DateTime clock;
    late bool serverDown;
    late PlaybackReporter reporter;

    setUp(() {
      calls = [];
      clock = DateTime(2026);
      serverDown = false;
      final adapter = StubHttpAdapter((request) {
        if (serverDown) throw StateError('down');
        final body = request.data as Map<String, dynamic>;
        calls.add('${request.path.split('/').last}:${body['EventName'] ?? ''}:${body['PositionTicks']}');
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

    test('starts once, then reports progress every 10 seconds and on events', () async {
      await reporter.tick();
      await reporter.tick();
      expect(calls, ['Playing::10000000']);

      clock = clock.add(const Duration(seconds: 10));
      await reporter.tick();
      await reporter.event(ProgressEvent.pause);
      await reporter.stopped();
      await reporter.stopped();
      await reporter.tick();
      expect(calls.skip(1), ['Progress:TimeUpdate:20000000', 'Progress:Pause:30000000', 'Stopped::40000000']);
    });

    test('retries the start report, and sends nothing else before it succeeds', () async {
      serverDown = true;
      await reporter.tick();
      await reporter.event(ProgressEvent.pause);
      await reporter.stopped();
      expect(calls, isEmpty);

      serverDown = false;
      clock = clock.add(const Duration(seconds: 10));
      await reporter.tick();
      expect(calls.single, startsWith('Playing:'));
    });
  });
}
