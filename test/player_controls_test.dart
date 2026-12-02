import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/player/playback_session.dart';
import 'package:sealplayer2/player/ui/player_controls.dart';
import 'package:sealplayer2/player/ui/seek_bar.dart';
import 'support/fake_emby.dart';

void main() {
  late PlaybackSession session;
  final pins = <bool>[];
  late int captures;
  setUp(() async {
    captures = 0;
    pins.clear();
    final box = await Hive.openBox<Object?>('controls', bytes: Uint8List(0));
    final source = MediaSourceInfo(
      id: 'cut',
      mediaStreams: [
        for (final (i, s) in ['English', 'Chinese'].indexed)
          MediaStream(
            index: i + 2,
            type: MediaStreamType.subtitle,
            displayTitle: s,
          ),
        for (final (i, s) in ['Stereo', 'Commentary'].indexed)
          MediaStream(index: i, type: MediaStreamType.audio, displayTitle: s),
      ],
    );
    session = PlaybackSession(stubClient(StubHttpAdapter((_) => {})), box)
      ..item = BaseItem(
        id: 'item',
        name: 'Fixture movie',
        chapters: [
          const ChapterInfo(startPositionTicks: 0),
          const ChapterInfo(startPositionTicks: 10000000),
        ],
      )
      ..source = source
      ..sources = [source, MediaSourceInfo(id: 'alternate')]
      ..duration = 120
      ..position = 3
      ..subtitleIndex = 2;
  });
  tearDown(() async {
    await session.close();
    await Hive.close();
  });
  Future<void> show(WidgetTester t, double width) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 680);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      FluentApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        home: Align(
          alignment: Alignment.bottomCenter,
          child: PlayerBottomBar(
            session: session,
            onScreenshot: () => captures++,
            onMenu: pins.add,
            onSubtitleSearch: () {},
            onSubtitleStyle: () {},
            onDanmaku: () {},
            routes: const ['A', 'B'],
            route: 0,
            onRoute: (_) {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('player pin is round, sends its owner token and reflects native state', (t) async {
    const channel = MethodChannel('sealplayer/window');
    final calls = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async { calls.add(call); return null; });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    Future<void> showPin(bool pinned, {bool playback = true}) => t.pumpWidget(FluentApp(
      localizationsDelegates: const [...AppLocalizations.localizationsDelegates, FluentLocalizations.delegate],
      home: Center(child: WindowChromeScope(active: true, overVideo: playback, token: 7,
        hover: -1, pressed: false, maximized: false, layout: 0, pinned: pinned, child: const PlayerPinButton())),
    ));
    await showPin(false);
    expect(t.getSize(find.byType(WindowRoundButton)), const Size.square(40));
    await t.tap(find.byIcon(FluentIcons.pin));
    await t.pump(const Duration(milliseconds: 150));
    expect((calls.single.method, calls.single.arguments), ('chromeTogglePin', 7));
    expect(find.byIcon(FluentIcons.pin), findsOneWidget);
    await showPin(true);
    expect(find.byIcon(FluentIcons.pinned), findsOneWidget);
    expect(find.bySemanticsLabel('Stop keeping player on top'), findsOneWidget);
    await showPin(false, playback: false);
    expect(find.byType(WindowRoundButton), findsNothing);
  });

  testWidgets(
    'title and time surround seek; secondary selection excludes primary and pins controls',
    (t) async {
      await show(t, 1280);
      expect(
        t.getCenter(find.byIcon(FluentIcons.full_screen)).dx,
        greaterThan(1220),
      );
      expect(
        t.getBottomLeft(find.text('Fixture movie')).dy,
        lessThanOrEqualTo(t.getTopLeft(find.byType(SeekBar)).dy),
      );
      expect(
        t.getTopLeft(find.text('0:03')).dx,
        lessThan(t.getTopLeft(find.text('2:00')).dx),
      );
      await t.tap(find.byKey(const ValueKey('playerSubtitles')));
      await t.pumpAndSettle();
      expect(pins, [true]);
      expect(find.text('English'), findsOneWidget);
      await t.tap(find.text('Second subtitle'));
      await t.pumpAndSettle();
      expect(find.text('English'), findsNothing);
      await t.tap(find.text('Chinese'));
      await t.pumpAndSettle();
      expect((session.subtitleIndex, session.secondaryIndex), (2, 3));
      expect(pins, [true, false]);
    },
  );
  testWidgets(
    'narrow toolbar keeps low-frequency actions and subtitle access',
    (t) async {
      await show(t, 340);
      expect(t.takeException(), isNull);
      await t.tap(find.byKey(const ValueKey('playerMore')));
      await t.pumpAndSettle();
      final l = AppLocalizations.of(t.element(find.byType(PlayerBottomBar)));
      for (final name in [
        l.playerSpeed,
        l.mediaAudio,
        l.playerChapters,
        l.playerVersion,
        l.playerRoute,
        l.danmaku,
        l.playerScreenshot,
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      await t.tap(find.text(l.playerScreenshot));
      await t.pumpAndSettle();
      expect(captures, 1);
      expect(pins, [true, false]);
      await t.tap(find.byKey(const ValueKey('playerSubtitles')));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(pins, [true, false, true, false]);
    },
  );
  testWidgets(
    'live shows the current programme without VOD timeline or speed',
    (t) async {
      session.item = BaseItem(id: 'live', name: 'Channel', type: 'TvChannel');
      session.episodes = [
        BaseItem(
          id: 'live',
          name: 'Channel',
          type: 'TvChannel',
          currentProgram: BaseItem(id: 'now', name: 'Current programme'),
        ),
      ];
      await show(t, 400);
      expect(find.textContaining('Current programme'), findsOneWidget);
      expect(find.byType(SeekBar), findsNothing);
      await t.tap(find.byKey(const ValueKey('playerMore')));
      await t.pumpAndSettle();
      expect(find.text('Speed'), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
    },
  );
}
