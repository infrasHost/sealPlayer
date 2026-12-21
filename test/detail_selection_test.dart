import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'package:sealplayer2/features/detail/detail_playback.dart';
import 'package:sealplayer2/player/playback_logic.dart';
import 'package:sealplayer2/player/player_prefs.dart';

MediaStream _stream(int index, MediaStreamType type, {String? codec, String? language}) =>
    MediaStream(index: index, type: type, codec: codec, language: language);

MediaSourceInfo _source(String id, {int defaultSubtitle = 2}) => MediaSourceInfo(
      id: id,
      name: id,
      container: 'mkv',
      defaultAudioStreamIndex: 1,
      defaultSubtitleStreamIndex: defaultSubtitle,
      mediaStreams: [
        _stream(0, MediaStreamType.video, codec: 'hevc'),
        _stream(1, MediaStreamType.audio, codec: 'aac', language: 'eng'),
        _stream(2, MediaStreamType.subtitle, codec: 'srt', language: 'chi'),
        _stream(3, MediaStreamType.subtitle, codec: 'srt', language: 'eng'),
      ],
    );

BaseItem _item() => BaseItem(id: 'i', name: 'Movie', type: 'Movie', mediaSources: [_source('A'), _source('B')]);

void main() {
  group('PlaybackSelection', () {
    test('manual versions, ordered keywords, regular expressions and invalid input', () {
      final sources = [_source('regular'),_source('2160p HDR'),_source('1080p SDR')];
      expect(chooseSource(sources,null,rules:'/[broken/\n1080P\n2160p').id,'1080p SDR');
      expect(chooseSource(sources,'removed',rules:r'/^21\d+p/').id,'2160p HDR');
      expect(chooseSource(sources,'regular',rules:'HDR').id,'regular');
      expect(chooseSource(sources,null,rules:'[\n8K').id,'regular');
    });

    test('second language skips the primary and prefers an exact Chinese script', () {
      final source = MediaSourceInfo(id:'a',defaultAudioStreamIndex:0,defaultSubtitleStreamIndex:1,mediaStreams:[
        _stream(0,MediaStreamType.audio,language:'eng'),
        _stream(1,MediaStreamType.subtitle,language:'eng'),
        _stream(2,MediaStreamType.subtitle,language:'chi'),
        _stream(3,MediaStreamType.subtitle,language:'zh-TW'),
        _stream(4,MediaStreamType.subtitle,language:'zh-Hans'),
        _stream(5,MediaStreamType.subtitle,language:'jpn'),
      ]);
      for (final (language,expected) in [('en',null),('ja',5),('zh-CN',4),('zh-TW',3),('',null)]) {
        expect(resolveSelection(source,PlaybackSelection.none,secondaryLanguage:language),(audio:0,subtitle:1,secondary:expected));
      }
      expect(resolveSelection(source,const PlaybackSelection(secondaryIndex:-1),secondaryLanguage:'ja').secondary,isNull);
    });

    test('technical track fields survive an item round trip, including fractional frame rates', () {
      final stream = MediaStream.fromJson({'Type':'Video', 'Index':0, 'DisplayLanguage':'French', 'BitRate':'12900000', 'AspectRatio':'224:135', 'RealFrameRate':'23.976025', 'AverageFrameRate':0});
      final restored = MediaStream.fromJson(stream.toJson());
      expect(restored.displayLanguage, 'French'); expect(restored.bitRate, 12900000);
      expect(restored.aspectRatio, '224:135'); expect(restored.averageFrameRate, isNull);
      expect(restored.realFrameRate, 23.976025);
    });
    test('travels through the play route without a URL or token', () {
      const selection = PlaybackSelection(sourceId: 'v2', audioIndex: 4, subtitleIndex: -1, secondaryIndex: 7);
      final query = Uri.parse(Uri(path: '/play/x', queryParameters: selection.toQuery()).toString()).queryParameters;
      final back = PlaybackSelection.fromQuery(query);
      expect(back.sourceId, 'v2');
      expect(back.audioIndex, 4);
      expect(back.subtitleIndex, -1);
      expect(back.secondaryIndex, 7);
      expect(PlaybackSelection.fromQuery(const {}).isEmpty, isTrue);
    });

    test('resolveSelection keeps valid choices, follows defaults, and honours off', () {
      final source = _source('A');
      final picked = resolveSelection(source, const PlaybackSelection(audioIndex: 1, subtitleIndex: 3, secondaryIndex: 2));
      expect(picked.audio, 1);
      expect(picked.subtitle, 3);
      expect(picked.secondary, 2);

      final defaults = resolveSelection(source, PlaybackSelection.none);
      expect(defaults.audio, 1);
      expect(defaults.subtitle, 2);
      expect(defaults.secondary, isNull);

      final off = resolveSelection(source, const PlaybackSelection(subtitleIndex: -1, secondaryIndex: -1));
      expect(off.subtitle, isNull);
      expect(off.secondary, isNull);

      // A version switch drops indexes the new source does not have.
      final stale = resolveSelection(source, const PlaybackSelection(audioIndex: 99, subtitleIndex: 99));
      expect(stale.audio, 1);
      expect(stale.subtitle, 2);
    });
  });

  group('detail selection', () {
    late Box<Object?> box;

    setUp(() async => box = await Hive.openBox<Object?>('state', bytes: Uint8List(0)));
    tearDown(Hive.close);

    ProviderContainer container() {
      final c = ProviderContainer(overrides: [stateBoxProvider.overrideWithValue(box)]);
      addTearDown(c.dispose);
      return c;
    }

    test('only the version is remembered; audio and subtitles travel with the play action', () {
      final c = container();
      final notifier = c.read(detailSelectionProvider('i').notifier);

      notifier.chooseSource('B');
      expect(c.read(detailSelectionProvider('i')).sourceId, 'B');
      expect(box.get('version.i'), 'B');
      expect(box.get('audio.i'), isNull);

      notifier.chooseAudio(1);
      notifier.chooseSubtitle(3);
      final state = c.read(detailSelectionProvider('i'));
      expect(state.audioIndex, 1);
      expect(state.subtitleIndex, 3);
      expect(state.secondaryIndex, isNull, reason: 'the second line is left to the player');
      expect(box.get('audio.i'), isNull);
      expect(box.get('subtitle.i'), isNull);
    });

    testWidgets('selected version, audio and subtitle cards carry the badge; off does not', (tester) async {
      final c = container();
      final notifier = c.read(detailSelectionProvider('i').notifier);
      notifier.chooseSource('B');
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: FluentApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ScaffoldPage(content: SingleChildScrollView(child: PlaybackTechCards(item: _item()))),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Current selection'), findsNWidgets(4), reason: 'only the active version and its video, audio and subtitle');
      Rect rect(String id) => tester.getRect(find.byKey(ValueKey(id)));
      final video = rect('track-B-Video-0'), audio = rect('track-B-Audio-1');
      final sub = rect('track-B-Subtitle-2'), other = rect('track-B-Subtitle-3');
      expect([audio.size, sub.size, other.size], everyElement(video.size));
      expect(video.height, lessThan(260));
      expect(audio.top, greaterThan(video.bottom)); expect(sub.top, greaterThan(audio.bottom));
      expect(other.top, sub.top); expect(other.left, greaterThan(sub.right));
      expect(find.textContaining('Codec: hevc'), findsNWidgets(2));
      expect(find.descendant(of:find.byKey(const ValueKey('track-A-Video-0')), matching:find.text('Current selection')), findsNothing);
      expect(find.textContaining('Second subtitle:'), findsNothing, reason: 'the detail page does not expose secondary subtitles');

      notifier.chooseSubtitle(-1);
      await tester.pumpAndSettle();
      expect(find.text('Current selection'), findsNWidgets(3), reason: 'subtitle off does not add a selection badge');
      expect(find.textContaining('Subtitles: Off'), findsNothing);
      expect(find.textContaining('Second subtitle'), findsNothing);
      for (final index in [2, 3]) {
        final track = find.byKey(ValueKey('track-B-Subtitle-$index'));
        expect(track, findsOneWidget);
        expect(find.descendant(of: track, matching: find.text('Current selection')), findsNothing);
      }
      notifier.chooseSubtitle(3);
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const ValueKey('track-B-Subtitle-3')), matching: find.text('Current selection')), findsOneWidget);
    });

    testWidgets('enabling secondary shows a separate picker with the automatic choice', (tester) async {
      final c=container();
      c.read(prefSecondary.provider.notifier).set(true);
      c.read(prefSecondaryLanguage.provider.notifier).set('en');
      c.read(prefVersionRules.provider.notifier).set('B');
      await tester.pumpWidget(UncontrolledProviderScope(container:c,child:FluentApp(
        locale:const Locale('en'),localizationsDelegates:AppLocalizations.localizationsDelegates,
        supportedLocales:AppLocalizations.supportedLocales,
        home:ScaffoldPage(content:PlaybackSelectors(item:_item())),
      )));
      await tester.pumpAndSettle();
      expect(find.text('B'),findsOneWidget);
      final button = find.ancestor(of:find.byIcon(FluentIcons.subscript),matching:find.byType(Button));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(GlassMenuRow),findsNWidgets(2));
      await tester.tap(find.byType(GlassMenuRow).first);
      await tester.pumpAndSettle();
      expect(c.read(detailSelectionProvider('i')).secondaryIndex,-1);
      expect(c.read(detailSelectionProvider('i')).subtitleIndex,isNull);
    });

    testWidgets('selectors offer the primary subtitle line but no second line', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(box)],
        child: FluentApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ScaffoldPage(content: PlaybackSelectors(item: _item())),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byIcon(FluentIcons.closed_caption), findsOneWidget);
      expect(find.byIcon(FluentIcons.subscript), findsNothing);
      final version = find.byIcon(FluentIcons.switch_widget), audio = find.byIcon(FluentIcons.music_note);
      for (final width in [1200.0, 550.0]) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 700); await tester.pumpAndSettle();
        final v = tester.getCenter(version), a = tester.getCenter(audio);
        if(width > 1000) {expect(a.dy, closeTo(v.dy, 1)); expect(a.dx, greaterThan(v.dx));}
        else {expect(a.dx, closeTo(v.dx, 1)); expect(a.dy, greaterThan(v.dy));}
        for (final icon in [version, find.byIcon(FluentIcons.closed_caption)]) {
          final button = find.ancestor(of: icon, matching: find.byType(Button));
          final trigger = tester.getRect(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
          final menu = tester.getRect(find.byType(GlassMenu));
          expect(menu.left, closeTo(trigger.left, .01));
          expect(menu.width, closeTo(trigger.width, .01));
          await tester.tap(find.byType(GlassMenuRow).first);
          await tester.pumpAndSettle();
        }
      }
      addTearDown(tester.view.reset);
    });

    testWidgets('version and audio remain visible but disabled without alternatives', (tester) async {
      Future<void> show(List<MediaSourceInfo> sources) async {
        await tester.pumpWidget(ProviderScope(overrides: [stateBoxProvider.overrideWithValue(box)],
          child: FluentApp(locale: const Locale('en'), localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales, home: ScaffoldPage(content: PlaybackSelectors(
              item: BaseItem(id: 'i', name: 'Movie', type: 'Movie', mediaSources: sources))))));
        await tester.pumpAndSettle();
      }
      Button button(IconData icon) => tester.widget<Button>(find.ancestor(of: find.byIcon(icon), matching: find.byType(Button)));
      await show([]);
      expect(find.text('—'), findsNWidgets(2));
      await show([_source('A')]);
      expect(find.text('A'), findsOneWidget);
      expect(button(FluentIcons.switch_widget).onPressed, isNull);
      expect(button(FluentIcons.music_note).onPressed, isNull);
      expect(button(FluentIcons.closed_caption).onPressed, isNotNull);
      await show(_item().mediaSources);
      expect(button(FluentIcons.switch_widget).onPressed, isNotNull);
    });

    testWidgets('a series shows no selectors', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(box)],
        child: FluentApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ScaffoldPage(
            content: PlaybackSelectors(item: BaseItem(id: 's', name: 'Show', type: 'Series', mediaSources: [_source('A')])),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('A'), findsNothing);
    });
  });
}
