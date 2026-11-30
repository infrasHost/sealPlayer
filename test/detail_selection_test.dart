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
import 'package:sealplayer2/features/detail/detail_playback.dart';
import 'package:sealplayer2/player/playback_logic.dart';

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

    test('only the version is remembered; a picked primary line clears a same second line', () {
      final c = container();
      final notifier = c.read(detailSelectionProvider('i').notifier);

      notifier.chooseSource('B');
      expect(c.read(detailSelectionProvider('i')).sourceId, 'B');
      expect(box.get('version.i'), 'B');
      expect(box.get('audio.i'), isNull);

      notifier.chooseAudio(1);
      notifier.chooseSubtitle(3);
      notifier.chooseSecondary(3);
      final state = c.read(detailSelectionProvider('i'));
      expect(state.subtitleIndex, isNull);
      expect(state.secondaryIndex, 3);
      expect(box.get('subtitle.i'), isNull);
      expect(box.get('secondary.i'), isNull);
    });

    test('picking a secondary line leaves a still-defaulted primary on its default', () {
      final c = container();
      final notifier = c.read(detailSelectionProvider('i').notifier);
      notifier.chooseSecondary(3);
      expect(c.read(detailSelectionProvider('i')).subtitleIndex, isNull);
      expect(c.read(detailSelectionProvider('i')).secondaryIndex, 3);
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
      expect(find.text('Current selection'), findsNWidgets(3), reason: 'the version, its default audio and default subtitle');

      notifier.chooseSubtitle(-1);
      await tester.pumpAndSettle();
      expect(find.text('Current selection'), findsNWidgets(2), reason: 'the off card is selected but never marked');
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
