import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/widgets/seal_slider.dart';
import 'package:sealplayer2/player/danmaku/dandanplay.dart';
import 'package:sealplayer2/player/danmaku/danmaku_stage.dart';
import 'package:sealplayer2/player/playback_logic.dart';
import 'package:sealplayer2/player/subtitles/online_subtitles.dart';

ChapterInfo _marker(String type, int seconds) =>
    ChapterInfo(startPositionTicks: seconds * 10000000, markerType: type);

void main() {
  sliderTests();
  test('skip segments come from chapter markers and are offered just before they start', () {
    final segments = skipSegments([
      _marker('Chapter', 0),
      _marker('IntroStart', 60),
      _marker('IntroEnd', 150),
      _marker('CreditsStart', 1300),
    ]);
    expect(segments, (introStart: 60.0, introEnd: 150.0, creditsStart: 1300.0));
    expect(skipAt(segments, 59.8, 1400), SkipKind.intro);
    expect(skipAt(segments, 150, 1400), isNull, reason: 'the end is outside the intro');
    expect(skipAt(segments, 1350, 1400), SkipKind.credits);
    expect(skipAt(segments, 30, 1400), isNull);
    // An intro start without an end cannot be skipped.
    expect(skipAt(skipSegments([_marker('IntroStart', 60)]), 70, 1400), isNull);
  });

  test('automatic intro and credits skips are independent and respect a deliberate rewind', () {
    final clips = skipSegments([_marker('IntroStart',10),_marker('IntroEnd',20),_marker('CreditsStart',90)]);
    final first = AutoSkip();
    expect(first.take(SkipKind.intro),true);
    expect(first.take(SkipKind.intro),false);
    expect(first.take(SkipKind.credits),true);
    final rewind = AutoSkip()..manualSeek(clips,50,5,100)..manualSeek(clips,20,92,100);
    expect(rewind.take(SkipKind.intro),false);
    expect(rewind.take(SkipKind.credits),false);
  });

  test('parseMpvConf reads mpv.conf syntax and drops options the app controls', () {
    final parsed = parseMpvConf('''
# comment
deband=yes
--scale = ewa_lanczossharp
no-border
fullscreen
sub-font="Noto Sans"
vo=gpu
wid=123
[profile]
''');
    expect(parsed.options, {
      'deband': 'yes',
      'scale': 'ewa_lanczossharp',
      'border': 'no',
      'fullscreen': 'yes',
      'sub-font': 'Noto Sans',
    });
    expect(parsed.ignored, ['vo', 'wid', '[profile]']);
  });

  group('danmaku', () {
    test('comments parse from the dandanplay format and bad rows are dropped', () {
      final comment = DanmakuComment.fromJson({'p': '12.5,5,16711680,abc', 'm': ' hello '})!;
      expect((comment.time, comment.mode, comment.color, comment.text), (12.5, DanmakuMode.top, 0xFF0000, 'hello'));
      expect(DanmakuComment.fromJson({'p': '1,1,16777215,u', 'm': 'x'})!.mode, DanmakuMode.scroll);
      expect(DanmakuComment.fromJson({'p': 'x,1,1,u', 'm': 'x'}), isNull);
      expect(DanmakuComment.fromJson({'p': '1,1,1,u', 'm': '  '}), isNull);
    });

    test('the signature matches the documented formula', () {
      // Base64(SHA-256("id" + "1700000000" + "/api/v2/comment/1" + "secret")), computed with Python's hashlib.
      const expected = 'KEH//nSULlg/PCca2m9dyr1pHYspMg/EkXRa9Vevdx0=';
      expect(dandanplaySignature('id', 1700000000, '/api/v2/comment/1', 'secret'), expected);
      expect(dandanplaySignature('id', 1700000001, '/api/v2/comment/1', 'secret'), isNot(expected));
    });

    test('filter blocks by keyword, mode and color, and sorts by time', () {
      const comments = [
        DanmakuComment(time: 3, text: 'Spoiler ahead'),
        DanmakuComment(time: 2, text: 'top', mode: DanmakuMode.top),
        DanmakuComment(time: 1, text: 'red', color: 0xFF0000),
        DanmakuComment(time: 0, text: 'plain'),
      ];
      const none = (keywords: <String>[], blockScroll: false, blockTop: false, blockBottom: false, blockColored: false);
      expect(filterDanmaku(comments, none).map((c) => c.text), ['plain', 'red', 'top', 'Spoiler ahead']);
      expect(
        filterDanmaku(comments, (keywords: [' spoiler ', ''], blockScroll: false, blockTop: true, blockBottom: false, blockColored: true))
            .map((c) => c.text),
        ['plain'],
      );
    });

    test('the stage gives each comment a free lane and drops what does not fit', () {
      final stage = DanmakuStage([
        for (var i = 0; i < 5; i++) DanmakuComment(time: 1, text: 'c$i'),
        const DanmakuComment(time: 10, text: 'later'),
      ]);
      void advance(double time, {int max = 100}) =>
          stage.advance(time, width: 1000, lanes: 3, speed: 125, maxOnScreen: max, measure: (_) => 100);

      advance(1);
      expect(stage.active.map((i) => i.lane), [0, 1, 2], reason: 'three lanes, the other two are dropped');
      // A lane frees once the comment has cleared the right edge: (100 + 48) / 125 s.
      advance(2.5);
      expect(stage.active.length, 3);
      // Gone after travelling the stage plus its own width: 1100 / 125 = 8.8 s.
      advance(4);
      advance(6);
      advance(8);
      advance(10);
      expect(stage.active.map((i) => i.comment.text), ['later']);

      // A seek back starts clean and replays from there.
      advance(1);
      expect(stage.active.length, 3);
    });

    test('maxOnScreen caps what is shown', () {
      final stage = DanmakuStage([for (var i = 0; i < 5; i++) DanmakuComment(time: 1, text: 'c$i')]);
      stage.advance(1, width: 1000, lanes: 10, speed: 125, maxOnScreen: 2, measure: (_) => 100);
      expect(stage.active.length, 2);
    });

    test('matchEpisodeId finds the numbered episode and ignores specials', () {
      const episodes = [(id: 11, number: '1'), (id: 12, number: '2'), (id: 99, number: 'S1')];
      expect(matchEpisodeId(episodes, 2), 12);
      expect(matchEpisodeId(episodes, 7), isNull);
      expect(matchEpisodeId(episodes, null), 11, reason: 'a movie takes the first entry');
      expect(matchEpisodeId(const [], 1), isNull);
    });
  });

  group('online subtitles', () {
    test('default keyword carries season and episode', () {
      expect(subtitleKeyword(BaseItem(id: '1', name: 'Heat', type: 'Movie')), 'Heat');
      expect(
        subtitleKeyword(BaseItem(
          id: '1',
          name: 'Pilot',
          type: 'Episode',
          seriesName: 'Lost',
          parentIndexNumber: 1,
          indexNumber: 3,
        )),
        'Lost S01E03',
      );
    });

    test('a zip yields its subtitle files; rar and 7z are refused', () {
      final zip = Archive()
        ..addFile(ArchiveFile.string('folder/a.srt', 'one'))
        ..addFile(ArchiveFile.string('readme.txt', 'no'))
        ..addFile(ArchiveFile.string('b.ass', 'two'));
      final found = subtitlesIn('pack.ZIP', Uint8List.fromList(ZipEncoder().encode(zip)));
      expect(found.map((f) => f.name), ['a.srt', 'b.ass']);
      expect(utf8.decode(found.first.bytes), 'one');

      expect(subtitlesIn('x.srt', Uint8List(3)).single.name, 'x.srt');
      expect(() => subtitlesIn('x.rar', Uint8List(3)), throwsA(isA<SubtitleException>()));
    });

    test('safeFileName removes characters Windows forbids', () {
      expect(safeFileName('a/b:c?.srt'), 'a_b_c_.srt');
      expect(safeFileName('  '), 'subtitle.srt');
    });
  });
}

// Appended: the app-drawn slider.
void sliderTests() {
  testWidgets('SealSlider sets the value under the pointer and snaps to divisions', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 214, // 200 of travel plus the thumb radius on each side
          child: SealSlider(semanticLabel: 'Volume', value: 0, divisions: 4, onChanged: values.add),
        ),
      ),
    ));
    final left = tester.getTopLeft(find.byType(SealSlider));
    await tester.tapAt(left + const Offset(7 + 100, 10));
    await tester.tapAt(left + const Offset(7 + 130, 10));
    await tester.tapAt(left + const Offset(7 + 204, 10));
    expect(values, [50, 75, 100], reason: '65% snaps to the nearest quarter, 75; the right edge is the maximum');
    expect(tester.getSemantics(find.byType(SealSlider)).label, 'Volume');
  });
}
