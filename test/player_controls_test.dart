import 'dart:async';
import 'dart:io';
import 'dart:ui' show SemanticsAction;
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/features/network/network_panel.dart';
import 'package:sealplayer2/features/beacon/beacon_panel.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/seal_slider.dart';
import 'package:sealplayer2/player/disk_cache.dart';
import 'package:sealplayer2/player/player_prefs.dart';
import 'package:sealplayer2/features/settings/playback_settings.dart';
import 'package:sealplayer2/player/ui/player_page.dart';
import 'package:sealplayer2/player/ui/search_dialogs.dart';
import 'package:sealplayer2/player/ui/side_panels.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'package:sealplayer2/player/playback_session.dart';
import 'package:sealplayer2/player/playback_logic.dart';
import 'package:sealplayer2/player/seek_preview.dart';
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
      ..loading = false
      ..position = 3
      ..subtitleIndex = 2;
  });
  tearDown(() async {
    await session.close();
    await Hive.close();
  });
  test('cache timestamps, contiguous ranges and relative fallback are bounded', () {
    expect(bufferedEnd({'cache-end': 55}, 25, 9437, 51, 8), 55);
    expect(bufferedEnd({'cache-end': 0}, 25, 9437, 51, 8), 51);
    expect(bufferedEnd({}, 25, 9437, 53, 3), 53);
    expect(bufferedEnd({}, 25, 9437, double.nan, 30), 55);
    expect(bufferedEnd({'cache-duration': 33}, 25, 54, null, null), 54);
    expect(bufferedEnd({'seekable-ranges': [
      {'start': 0, 'end': 10}, {'start': 50, 'end': 60}, {'start': 24, 'end': 31},
    ]}, 25, 9437, null, null), 31);
    expect(bufferedEnd({}, 25, 9437, null, -2), 0);
  });

  test('DXGI passes only an installed hardware adapter to mpv', () async {
    const channel = MethodChannel('sealplayer/video_host');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'adapters');
      return ['GPU A', 'GPU A', 'Microsoft Basic Render Driver', 'GPU B'];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await videoAdapters(), ['GPU A', 'GPU B']);
    expect(await adapterOptions(''), isEmpty);
    expect(await adapterOptions('GPU C'), isEmpty);
    expect(await adapterOptions('GPU B'), {'d3d11-adapter': 'GPU B'});
  });

  test('disk buffering is opt-in, stops at budget, and clears only closed packet files', () async {
    final dir = await Directory.systemTemp.createTemp('seal-playback-');
    addTearDown(() => dir.delete(recursive: true));
    final c = ProviderContainer(overrides: [
      stateBoxProvider.overrideWithValue(Hive.box<Object?>('controls')),
      supportDirProvider.overrideWithValue(dir.path),
    ]);
    addTearDown(c.dispose);
    expect(c.read(playerOptionsProvider).containsKey('cache-on-disk'), isFalse);
    c.read(prefDiskGB.provider.notifier).set(3);
    final defaults = c.read(playerOptionsProvider);
    expect(defaults['cache-on-disk'], 'yes');
    expect(defaults['demuxer-cache-dir'], contains('cache'));
    expect(defaults['demuxer-cache-unlink-files'], 'whendone');
    c.read(prefDiskDir.provider.notifier).set(dir.path);
    final target = c.read(playerOptionsProvider)['demuxer-cache-dir']!;
    await Directory(target).create();
    final other = await File('$target/notes.txt').writeAsString('safe');
    final file = await File('$target/mpv-cache-H4k90s.dat').writeAsBytes(Uint8List(3456));
    expect((await diskUsage(target)).bytes, 3456);
    final handle = await file.open();
    try {
      final stale = await File('$target/mpv-cache-ABCDEF.dat').writeAsString('stale');
      expect(await diskUsage(target, clear: true), (bytes: 3456, skipped: true));
      expect(file.existsSync(), isTrue);
      expect(stale.existsSync(), isFalse);
    } finally {
      await handle.close();
    }
    expect(await diskUsage(target, clear: true), (bytes: 0, skipped: false));
    expect(file.existsSync(), isFalse);
    expect(other.readAsStringSync(), 'safe');
    var stopped = 0;
    final budget = DiskBudget(42, () => stopped++);
    budget.consume(41);
    expect(stopped, 0);
    budget.consume(4);
    budget.consume(7);
    budget.observe(decodeCacheState('{"file-cache-bytes":99}'));
    expect(stopped, 1);
    final overhead = DiskBudget(42, () => stopped++);
    overhead.observe(decodeCacheState(null));
    overhead.observe(decodeCacheState('unavailable'));
    overhead.observe(decodeCacheState('{"total-bytes":90,"file-cache-bytes":41}'));
    expect(stopped, 1);
    overhead.observe(decodeCacheState('{"file-cache-bytes":42}'));
    overhead.consume(100);
    expect(stopped, 2);
  });

  test('cache and volume limits reach mpv and the volume control', () async {
    final box = Hive.box<Object?>('controls');
    final container = ProviderContainer(
      overrides: [
        stateBoxProvider.overrideWithValue(box),
        supportDirProvider.overrideWithValue('build'),
      ],
    );
    addTearDown(container.dispose);
    final defaults = container.read(playerOptionsProvider);
    expect(defaults['demuxer-max-bytes'], '150MiB');
    expect(defaults['demuxer-max-back-bytes'], '75MiB');
    expect(defaults['cache-secs'], '30');
    container.read(prefVolumeMax.provider.notifier).set(135);
    container.read(prefCacheMB.provider.notifier).set(1025);
    container.read(prefCacheSeconds.provider.notifier).set(300);
    container.read(prefHwdec.provider.notifier).set('d3d11va-copy');
    container.read(prefVideoOutput.provider.notifier).set('gpu');
    container.read(prefFastDecode.provider.notifier).set(true);
    container.read(prefStretchSubs.provider.notifier).set(true);
    container.read(prefHdr.provider.notifier).set(false);
    container.read(prefStereo.provider.notifier).set(true);
    container.read(prefAudioPassthrough.provider.notifier).set(true);
    container.read(prefAssOverride.provider.notifier).set('strip');
    container.read(prefSecondAssOverride.provider.notifier).set('force');
    final options = container.read(playerOptionsProvider);
    expect(options['hwdec'], 'd3d11va-copy');
    expect(options['vo'], 'gpu');
    expect(options['target-colorspace-hint'], 'no');
    expect(options['vd-lavc-fast'], 'yes');
    expect(options['stretch-image-subs-to-screen'], 'yes');
    expect(options['audio-channels'], 'stereo');
    expect(options['audio-spdif'], '');
    expect(options['sub-ass-override'], 'strip');
    expect(options['secondary-sub-ass-override'], 'force');
    expect(options['demuxer-max-bytes'], '1025MiB');
    expect(options['demuxer-max-back-bytes'], '512MiB');
    expect(options['cache-secs'], '300');
    final player = PlaybackSession(
      stubClient(StubHttpAdapter((_) => {})),
      box,
      options: options,
    );
    player.setVolume(180);
    expect(player.volume, 135);
    expect(session.volume, 100);
    await player.close();
  });

  testWidgets(
    'style controls, live preview and player properties use the same settings',
    (t) async {
      final box = Hive.box<Object?>('controls');
      final c = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          supportDirProvider.overrideWithValue('build'),
        ],
      );
      addTearDown(c.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: FluentApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ScaffoldPage(
              content: SingleChildScrollView(child: SubtitleSettings()),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(subtitleStylePrefs, hasLength(11));
      await t.tap(find.byType(SealSlider).first);
      await t.pumpAndSettle();
      expect(c.read(subtitleStyleProvider)['sub-font-size'], '60.0');
      c.read(prefSubBold.provider.notifier).set(true);
      c.read(prefSubShadow.provider.notifier).set(4);
      await t.pumpAndSettle();
      final sample = find.descendant(
        of: find.byType(SubtitlePreview),
        matching: find.byType(Text),
      );
      expect(t.widget<Text>(sample.last).style!.fontWeight, FontWeight.bold);
      expect(
        t.widget<Text>(sample.first).style!.shadows!.first.offset,
        const Offset(4, 4),
      );
      final reset = find.text(
        AppLocalizations.of(t.element(sample.first)).subStyleReset,
      );
      await t.ensureVisible(reset);
      await t.tap(reset);
      await t.pumpAndSettle();
      expect(c.read(subtitleStyleProvider)['sub-font-size'], '40.0');
      expect(c.read(subtitleStyleProvider)['sub-bold'], 'no');
    },
  );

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
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) => PlayerBottomBar(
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
      ),
  );
    await t.pumpAndSettle();
  }

  testWidgets('a 30s buffer on a 157min film extends beyond the thumb', (t) async {
    session
      ..position = 25
      ..duration = 9437
      ..buffered = 55;
    await show(t, 1000);
    final track = find.descendant(
      of: find.byType(SeekBar),
      matching: find.byType(CustomPaint),
    ).first;
    final render = t.renderObject(track);
    expect(render, paints..rrect()..rrect(color: const Color(0xA6FFFFFF), rrect: RRect.fromLTRBR(
      0, 10, t.getSize(track).width * 25 / 9437 + 11, 14, const Radius.circular(2))));
    session.buffered = 25;
    await show(t, 1000);
    expect(t.renderObject(track), isNot(paints..rrect(color: const Color(0xA6FFFFFF))));
  });

  testWidgets('video zoom changes the active view and only persists when enabled', (t) async {
    final box = Hive.box<Object?>('controls');
    await show(t, 1280);
    final l = AppLocalizations.of(t.element(find.byType(PlayerBottomBar)));
    await t.tap(find.byKey(const ValueKey('playerSettings')));
    await t.pumpAndSettle();
    await t.tap(find.text(l.videoZoom));
    await t.pumpAndSettle();
    await t.tap(find.text('16:9'));
    await t.pumpAndSettle();
    expect(session.zoom, VideoZoom.wide);
    expect(box.get(prefZoom.key), isNull);
    expect(VideoZoom.fill.properties['panscan'], '1');
    expect(VideoZoom.stretch.properties['keepaspect'], 'no');
    expect(VideoZoom.fit.properties, {'keepaspect': 'yes', 'panscan': '0', 'video-aspect-override': '-1'});
    await box.put(prefRememberZoom.key, true);
    session.setZoom(VideoZoom.cinema);
    Future<VideoZoom> nextZoom() async {
      final player = PlaybackSession(stubClient(StubHttpAdapter((_) => {})), box);
      final zoom = player.zoom;
      await player.close();
      return zoom;
    }
    expect(await nextZoom(), VideoZoom.cinema);
    await box.put(prefRememberZoom.key, false);
    expect(await nextZoom(), VideoZoom.fit);
  });

  void expectEpisodeFocus(WidgetTester tester, String label) {
    final cell = find.ancestor(
      of: find.text(label).hitTestable(),
      matching: find.byType(FocusableActionDetector),
    );
    expect(
      tester.widget<FocusableActionDetector>(cell.first).focusNode?.hasFocus,
      isTrue,
    );
  }

  testWidgets('OpenSubtitles search remains usable at minimum window size', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(520, 400);
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final box = Hive.box<Object?>('controls');
    await box.put('onlineSub.provider', 'openSubtitles');
    await t.pumpWidget(
      ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(box)],
        child: FluentApp(
          locale: const Locale('en'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: OnlineSubtitleDialog(item: session.item!),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(EditableText).hitTestable(), findsOneWidget);
    expect(find.text('Close').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('player respects typing, nested menu focus and idle panels', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1024, 840);
    addTearDown(t.view.reset);
    final messenger = t.binding.defaultBinaryMessenger;
    const channel = MethodChannel('sealplayer/video_host');
    final ime = <bool>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setInputMethod') ime.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final router = GoRouter(
      initialLocation: '/play/movie',
      routes: [
        GoRoute(
          path: '/play/movie',
          builder: (_, _) => const PlayerPage(itemId: 'movie'),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, state) => Text(state.uri.queryParameters['tab']!),
        ),
      ],
    );
    addTearDown(router.dispose);
    final pending = Completer<Object?>();
    final box = Hive.box<Object?>('controls');
    final boot =
        NetworkBoot(
            box,
            () async => null,
            (_) async {},
            Directory('.'),
            isPlaying: () => true,
          )
          ..phase = BootPhase.ready
          ..profile = const NetworkProfile(NetworkMode.direct);
    addTearDown(boot.shutdown);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          supportDirProvider.overrideWithValue('build'),
          networkBootProvider.overrideWithValue(boot),
          embyProvider.overrideWithValue(
            stubClient(StubHttpAdapter((_) => pending.future)),
          ),
        ],
        child: FluentApp.router(
          routerConfig: router,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
        ),
      ),
    );
    await t.pump();
    final player = PlaybackSession.active!
      ..loading = false
      ..item = session.item;
    player.setVolume(80);
    await t.pumpAndSettle();
    await box.putAll({
      prefHoldRate.key: 3.5,
      prefForward.key: 12.0,
      prefRewind.key: 6.0,
      prefVolumeStep.key: 10,
    });
    expect(player.seekStep(ahead: true, large: true), 36);
    expect(player.seekStep(ahead: false), -6);
    player.setSpeed(1.25);
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await t.pump(const Duration(milliseconds: 250));
    expect(player.speed, 1.25);
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await t.pump(const Duration(milliseconds: 150));
    expect(player.speed, 3.5);
    expect(find.textContaining('▶▶'), findsOneWidget);
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(player.speed, 1.25);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump(const Duration(milliseconds: 450));
    expect(player.holdingForward, isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(player.volume, 90);
    await t.pump();
    expect(
      t.widget<SealSlider>(find.byType(SealSlider).first).keyboardStep,
      10,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    player.setSpeed(1);
    await t.pumpAndSettle();
    final labels = AppLocalizations.of(t.element(find.byType(PlayerPage)));
    Future<void> choose(String label) async {
      await t.tap(find.byKey(const ValueKey('playerSubtitles')));
      await t.pumpAndSettle();
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    final network = find.byKey(const Key('networkButton'));
    final beacon = find.byKey(const Key('beaconButton'));
    final pin = find.byType(PlayerPinButton);
    t.view.physicalSize = const Size(360, 640);
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(WindowChromeButtons)).right, 348);
    expect(network.hitTestable(), findsOneWidget);
    expect(beacon.hitTestable(), findsOneWidget);
    t.view.physicalSize = const Size(1024, 840);
    await t.pumpAndSettle();
    expect(t.getRect(beacon).left - t.getRect(network).right, 8);
    expect(t.getRect(pin).left - t.getRect(beacon).right, 8);
    expect(find.byIcon(FluentIcons.people), findsOneWidget);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: t.getCenter(beacon));
    await mouse.moveTo(t.getCenter(network));
    await t.pump(const Duration(seconds: 4));
    expect(find.byType(WindowChromeBar), findsOneWidget);
    await player.setFullscreen(true);
    await t.pumpAndSettle();
    expect(pin, findsNothing);
    expect(network, findsOneWidget);
    expect(beacon, findsOneWidget);
    await mouse.removePointer();
    await t.tap(beacon);
    await t.pumpAndSettle();
    expect(find.byType(BeaconPanel), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Change server'), findsOneWidget);
    expect(find.byType(EditableText), findsOneWidget);
    expect(find.text('App ID'), findsNothing);
    await t.tap(find.text('Change server'));
    await t.pumpAndSettle();
    expect(find.text('beacon'), findsOneWidget);
    expect(ime.last, isTrue);
    router.pop();
    await t.pumpAndSettle();
    expect(PlaybackSession.active, same(player));
    expect(ime.last, isFalse);
    await t.enterText(find.byType(EditableText), 'K7M3-X9PA');
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    expect(player.fullscreen, isTrue);
    expect(ime.last, isTrue);
    await t.tap(network);
    await t.pumpAndSettle();
    expect(ime.last, isFalse);
    expect(find.byType(BeaconPanel), findsNothing);
    expect(find.byType(NetworkPanel), findsOneWidget);
    expect(find.byType(SidePanel), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    await t.tap(find.text('Proxy'));
    await t.pumpAndSettle();
    expect(find.text('No subscriptions yet.'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(beacon, findsOneWidget);
    await player.setFullscreen(false);
    await t.pumpAndSettle();
    expect(pin, findsOneWidget);
    expect(find.byType(NetworkPanel), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('playerDanmaku')));
    await t.pumpAndSettle();
    expect(find.byType(NetworkPanel), findsNothing);
    expect(find.byType(DanmakuPanel), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    await t.drag(find.byType(ListView), const Offset(0, -800));
    await t.pumpAndSettle();
    final block = find.byType(EditableText);
    expect(
      t.getRect(block).bottom,
      lessThan(t.getRect(find.byType(SidePanel)).bottom - 16),
    );
    await t.enterText(block, 'test');
    await t.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(player.muted, isFalse);
    await choose(labels.subStyleTitle);
    expect(find.byType(DanmakuPanel), findsNothing);
    final panel = find.byType(SidePanel);
    final glass = t.widget<WindowGlass>(
      find.descendant(of: panel, matching: find.byType(WindowGlass)).first,
    );
    expect(glass.radius, 14);
    expect(glass.blur, isFalse);
    expect(
      find.descendant(of: panel, matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    expect(t.getRect(panel).right, 1012);
    final field = find.byType(EditableText);
    await t.enterText(field, 'Mi Sans');
    await t.pump();
    for (final key in [
      LogicalKeyboardKey.keyF,
      LogicalKeyboardKey.keyM,
      LogicalKeyboardKey.bracketRight,
    ]) {
      await t.sendKeyEvent(key);
    }
    await t.pump(const Duration(seconds: 4));
    expect(player.fullscreen, isFalse);
    expect(player.muted, isFalse);
    expect(player.speed, 1);
    expect(find.byType(WindowChromeBar), findsOneWidget);
    final reset = find.text(labels.subStyleReset);
    await t.drag(find.byType(ListView), const Offset(0, -430));
    await t.pumpAndSettle();
    await t.ensureVisible(reset);
    expect(
      t.getRect(reset).bottom,
      lessThanOrEqualTo(t.getRect(panel).bottom - 16),
    );
    await t.tap(reset);
    await t.pumpAndSettle();
    expect(t.widget<EditableText>(field).controller.text, prefSubFont.fallback);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(SubtitleStylePanel), findsNothing);
    await choose(labels.onlineSubTitle);
    expect(find.byType(OnlineSubtitleDialog), findsOneWidget);
    expect(t.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    await t.tap(find.text(labels.close));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.keyM);
    expect(player.muted, isTrue);
    await t.pump(const Duration(seconds: 4));
    expect(find.byType(WindowChromeBar), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    await player.close();
  });

  testWidgets('hover keeps the timestamp when Emby has no generated previews', (t) async {
    final adapter = StubHttpAdapter((_) => (404, {}));
    session.preview = SeekPreview(stubClient(adapter), session.item!, 'cut');
    await show(t, 800);
    final slider = find.byType(SeekBar);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(t.getCenter(slider));
    await t.pump();
    expect(find.descendant(of: slider, matching: find.text('1:00')), findsOneWidget);
    expect(adapter.requests, isEmpty);
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    expect(adapter.requests.first.path, '/Videos/item/index.bif');
    expect(find.descendant(of: slider, matching: find.text('1:00')), findsOneWidget);
    expect(find.descendant(of: slider, matching: find.byType(Image)), findsNothing);
    await mouse.removePointer();
    await t.pump();
    expect(find.descendant(of: slider, matching: find.text('1:00')), findsNothing);
  });

  testWidgets('unknown duration never shows a false end or accepts a seek', (
    t,
  ) async {
    session
      ..duration = 0
      ..position = 643;
    await show(t, 800);
    expect(find.text('10:43'), findsOneWidget);
    expect(find.text('--:--'), findsOneWidget);
    final bar = find.byType(SeekBar);
    final slider = t.getSemantics(find.bySemanticsLabel('Playback position'));
    expect(
      slider.getSemanticsData().hasAction(SemanticsAction.increase),
      isFalse,
    );
    await t.dragFrom(t.getCenter(bar), const Offset(140, 0));
    expect(session.position, 643);
  });

  testWidgets(
    'cancelled long seeks clear the preview and sliders handle tiny widths',
    (t) async {
      session.duration = 10800;
      await show(t, 800);
      final slider = find.byType(SeekBar);
      final drag = await t.startGesture(t.getCenter(slider));
      await drag.moveBy(const Offset(44, 0));
      await t.pump();
      expect(session.scrubbing, isTrue);
      final preview = find.descendant(of: slider, matching: find.byType(Text));
      expect(t.widget<Text>(preview).maxLines, 1);
      expect(t.widget<Text>(preview).data!.split(':'), hasLength(3));
      await drag.cancel();
      await t.pump();
      expect(session.scrubbing, isFalse);
      expect(preview, findsNothing);
      expect(find.bySemanticsLabel('Playback position'), findsOneWidget);
      await t.pumpWidget(
        FluentApp(
          home: Center(
            child: SizedBox(
              width: 14,
              child: SealSlider(
                semanticLabel: 'test',
                value: 10,
                divisions: 10,
                onChanged: (_) => fail('track has no length'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byType(SealSlider));
    },
  );

  testWidgets(
    'player pin is round, sends its owner token and reflects native state',
    (t) async {
      const channel = MethodChannel('sealplayer/window');
      final calls = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      Future<void> showPin(bool pinned, {bool playback = true}) => t.pumpWidget(
        FluentApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: Center(
            child: WindowChromeScope(
              active: true,
              overVideo: playback,
              token: 7,
              hover: -1,
              pressed: false,
              maximized: false,
              layout: 0,
              pinned: pinned,
              child: const PlayerPinButton(),
            ),
          ),
        ),
      );
      await showPin(false);
      expect(t.getSize(find.byType(WindowRoundButton)), const Size.square(40));
      await t.tap(find.byIcon(FluentIcons.pin));
      await t.pump(const Duration(milliseconds: 150));
      expect(
        (calls.single.method, calls.single.arguments),
        ('chromeTogglePin', 7),
      );
      expect(find.byIcon(FluentIcons.pin), findsOneWidget);
      await showPin(true);
      expect(find.byIcon(FluentIcons.pinned), findsOneWidget);
      expect(
        find.bySemanticsLabel('Stop keeping player on top'),
        findsOneWidget,
      );
      await showPin(false, playback: false);
      expect(find.byType(WindowRoundButton), findsNothing);
    },
  );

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
      final buttons = find.descendant(
        of: find.byType(ToggleButton),
        matching: find.byType(Button),
      );
      expect(buttons, findsNWidgets(2));
      for (final button in t.widgetList<Button>(buttons)) {
        expect(button.style!.shape!.resolve({}), isA<StadiumBorder>());
      }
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
      expect(find.byIcon(FluentIcons.playback_rate1x), findsNothing);
      for (final name in [
        l.playerSpeed,
        l.mediaAudio,
        l.playerChapters,
        l.playerVersion,
        l.danmaku,
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('playerSettings')));
      await t.pumpAndSettle();
      expect(find.text(l.playerRoute), findsOneWidget);
      await t.tap(find.text(l.playerScreenshot));
      await t.pumpAndSettle();
      expect(captures, 1);
      expect(pins, [true, false, true, false]);
      await t.tap(find.byKey(const ValueKey('playerSubtitles')));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(pins, [true, false, true, false, true, false]);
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
  testWidgets('chapters use one snapshot and changing media closes the menu', (
    tester,
  ) async {
    await show(tester, 480);
    await tester.tap(find.byKey(const ValueKey('playerMore')));
    await tester.pumpAndSettle();
    session.position = 4;
    session.cancelCountdown();
    await tester.pumpAndSettle();
    expect(find.text('Chapters'), findsOneWidget);
    session.item = BaseItem(id: 'next', name: 'Next');
    await tester.tap(find.text('Chapters'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0:01'), findsOneWidget);
    session.cancelCountdown();
    await tester.pumpAndSettle();
    expect(find.text('Back'), findsNothing);
    expect(pins, [true, false]);
    await show(tester, 480);
    await tester.tap(find.byKey(const ValueKey('playerMore')));
    await tester.pumpAndSettle();
    expect(find.text('Chapters'), findsNothing);
    expect(find.text('Speed'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });

  testWidgets('a long series opens its episode picker inside the menu', (
    t,
  ) async {
    session.item = BaseItem(
      id: 'e820',
      name: 'Episode 820',
      type: 'Episode',
      seasonId: 's1',
      indexNumber: 820,
    );
    session.episodes = [
      for (var i = 1; i <= 1000; i++)
        BaseItem(
          id: 'e$i',
          name: 'Episode $i',
          type: 'Episode',
          seasonId: 's1',
          indexNumber: i,
          runTimeTicks: 45 * 10000000,
        ),
    ];
    await show(t, 340);
    await t.tap(find.byKey(const ValueKey('playerMore')));
    await t.pumpAndSettle();
    // Every tool is one row, so a long season crowds none of them.
    expect(find.text('Episodes'), findsOneWidget);
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('0.5×'), findsNothing);
    await t.tap(find.text('Episodes'));
    await t.pumpAndSettle();
    expect(find.text('Back'), findsOneWidget);
    // Details: number, title and runtime, with the still when there is room.
    final current = find.ancestor(
      of: find.text('Episode 820'),
      matching: find.byType(HoverButton),
    );
    expect(current, findsOneWidget);
    expect(
      find.descendant(of: current, matching: find.text('820')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: current, matching: find.text('0:45')),
      findsOneWidget,
    );
    // The playing episode is scrolled into view and holds the focus.
    expect(find.text('Episode 820').hitTestable(), findsOneWidget);
    expect(find.text('Episode 1'), findsNothing);
    expectEpisodeFocus(t, 'Episode 820');
    // The menu stayed open, so the controls are still pinned.
    expect(pins, [true]);
    await t.tap(find.text('Numbers only'));
    await t.pumpAndSettle();
    // Numbers only: every episode becomes a button, many per row.
    expect(find.text('Episode 820'), findsNothing);
    expect(find.text('820').hitTestable(), findsOneWidget);
    expect(find.text('Full details'), findsOneWidget);
    int columns() =>
        (t.widget<GridView>(find.byType(GridView)).gridDelegate
                as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount;
    final narrowColumns = columns();
    expect(narrowColumns, greaterThan(1));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pumpAndSettle();
    expectEpisodeFocus(t, '${820 + narrowColumns}');
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pumpAndSettle();
    expectEpisodeFocus(t, '820');
    await t.tap(find.text('Full details'));
    await t.pumpAndSettle();
    expect(find.text('Episode 820').hitTestable(), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Back'), findsNothing);
    expect(find.text('Episodes'), findsOneWidget);
    expect(pins, [true]);
    final episodeRow = find.ancestor(
      of: find.text('Episodes'),
      matching: find.byType(HoverButton),
    );
    expect(
      t
          .widget<FocusableActionDetector>(
            find.descendant(
              of: episodeRow,
              matching: find.byType(FocusableActionDetector),
            ),
          )
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(pins, [true, false]);
    // A wide window opens the same page straight from its own toolbar button.
    await show(t, 1280);
    await t.tap(find.byIcon(FluentIcons.playlist_music).last);
    await t.pumpAndSettle();
    // Opened straight onto the page, it has no rows to go back to.
    expect(find.text('Back'), findsNothing);
    expect(find.text('Episode 820').hitTestable(), findsOneWidget);
    await t.tap(find.text('Numbers only'));
    await t.pumpAndSettle();
    expect(columns(), greaterThan(narrowColumns));
    expect(find.text('820').hitTestable(), findsOneWidget);
    session.item = session.episodes[820];
    session.cancelCountdown();
    await t.pumpAndSettle();
    expect(pins, [true, false, true, false]);
    expect(find.byType(GridView), findsNothing);
    await show(t, 1280);
    await t.tap(find.byIcon(FluentIcons.playlist_music).last);
    await t.pumpAndSettle();
    expectEpisodeFocus(t, 'Episode 821');
    await t.tap(find.text('Numbers only'));
    await t.pumpAndSettle();
    expectEpisodeFocus(t, '821');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(pins, [true, false, true, false, true, false]);
  });

  testWidgets('a short number picker shrinks to two content rows', (t) async {
    session.item = BaseItem(
      id: 'e6',
      name: 'Episode 6',
      type: 'Episode',
      seasonId: 's1',
      indexNumber: 6,
    );
    session.episodes = [
      for (var i = 1; i <= 12; i++)
        BaseItem(
          id: 'e$i',
          name: 'Episode $i',
          type: 'Episode',
          seasonId: 's1',
          indexNumber: i,
        ),
    ];
    await show(t, 340);
    await t.tap(find.byKey(const ValueKey('playerMore')));
    await t.pumpAndSettle();
    await t.tap(find.text('Episodes'));
    await t.pumpAndSettle();
    expect(find.text('Episode 6').hitTestable(), findsOneWidget);
    await t.tap(find.text('Numbers only'));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(GridView)).height, lessThan(320));
    expect(t.getSize(find.byType(GlassMenu)).height, lessThan(320));
    expect(find.text('6').hitTestable(), findsOneWidget);
    expectEpisodeFocus(t, '6');
  });

  testWidgets('player feature buttons keep the requested order', (t) async {
    await show(t, 1280);
    expect(find.descendant(
      of: find.byKey(const ValueKey('playerAudio')),
      matching: find.byIcon(FluentIcons.music_note),
    ), findsOneWidget);
    final keys = [
      'playerSpeed',
      'playerAudio',
      'playerSubtitles',
      'playerDanmaku',
      'playerSettings',
      'playerFullscreen',
    ];
    final bounds = [
      for (final key in keys) t.getRect(find.byKey(ValueKey(key))),
    ];
    final lefts = [for (final rect in bounds) rect.left];
    expect(lefts, orderedEquals([...lefts]..sort()));
    for (var i = 1; i < bounds.length; i++) {
      expect(bounds[i].left - bounds[i - 1].right, SealSpace.md);
    }
    expect(
      t.getRect(find.byKey(const ValueKey('playerFullscreen'))).right,
      closeTo(1280 - SealSpace.xl, 0.01),
    );
    final version = find.ancestor(
      of: find.byIcon(FluentIcons.switch_widget),
      matching: find.byType(HoverButton),
    );
    final chapters = find.ancestor(
      of: find.byIcon(FluentIcons.bulleted_list),
      matching: find.byType(HoverButton),
    );
    expect(t.getRect(chapters).left - t.getRect(version).right, SealSpace.md);
  });

  testWidgets('settings menu lists five iconed tools in order', (t) async {
    session.hwdecCurrent = 'nvdec';
    await show(t, 1280);
    final l = AppLocalizations.of(t.element(find.byType(PlayerBottomBar)));
    await t.tap(find.byKey(const ValueKey('playerSettings')));
    await t.pumpAndSettle();

    final rows = find.byType(GlassMenuRow);
    expect(rows, findsNWidgets(5));
    final tops = [for (var i = 0; i < 5; i++) t.getTopLeft(rows.at(i)).dy];
    expect(tops, orderedEquals([...tops]..sort()));
    for (final name in [
      l.videoZoom,
      l.playerRoute,
      l.playerScreenshot,
      l.playerStats,
      '${l.playerSoftwareDecoding}  (${l.playerNow('nvdec')})',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.byIcon(FluentIcons.aspect_ratio), findsOneWidget);
    expect(find.byIcon(FluentIcons.internet_sharing), findsOneWidget);
    expect(find.byIcon(FluentIcons.camera), findsOneWidget);
    expect(find.byIcon(FluentIcons.info), findsOneWidget);
    expect(find.byIcon(FluentIcons.code), findsOneWidget);
    expect(session.statsVisible, isFalse);
    final decoding = find.byKey(const ValueKey('playerSoftwareDecodingToggle'));
    expect(t.widget<GlassMenuRow>(decoding).item.selected, isFalse);
    await t.tap(decoding);
    await t.pumpAndSettle();
    expect(session.softwareDecoding, isTrue);
  });

  testWidgets('compact More uses music note and speed submenu omits decoding', (t) async {
    await show(t, 340);
    final l = AppLocalizations.of(t.element(find.byType(PlayerBottomBar)));
    await t.tap(find.byKey(const ValueKey('playerMore')));
    await t.pumpAndSettle();

    expect(find.byIcon(FluentIcons.music_note), findsOneWidget);
    await t.tap(find.text(l.playerSpeed));
    await t.pumpAndSettle();
    expect(find.text(l.playerSoftwareDecoding), findsNothing);
  });

  testWidgets('bottom controls do not overflow at layout breakpoints', (t) async {
    session.episodes = [session.item!];
    for (final width in [300.0, 320.0, 340.0, 559.0, 560.0, 899.0, 900.0]) {
      await show(t, width);
      expect(t.takeException(), isNull, reason: 'width $width');
      final adjacent = find.byKey(ValueKey(width < 560 ? 'playerPause' : 'playerNext'));
      final mute = find.byKey(const ValueKey('playerMute'));
      expect(
        t.getRect(mute).left - t.getRect(adjacent).right,
        width < 560 ? SealSpace.sm : SealSpace.md,
      );
    }
  });

  testWidgets('stats menu item toggles mpv stats for this playback session', (t) async {
    await show(t, 1280);
    expect(session.statsVisible, isFalse);
    await t.tap(find.byKey(const ValueKey('playerSettings')));
    await t.pumpAndSettle();
    final toggle = find.byKey(const ValueKey('playerStatsToggle'));
    expect(t.widget<GlassMenuRow>(toggle).item.selected, isFalse);
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(session.statsVisible, isTrue);
    expect(find.byType(GlassMenu), findsNothing);
    await t.tap(find.byKey(const ValueKey('playerSettings')));
    await t.pumpAndSettle();
    expect(t.widget<GlassMenuRow>(toggle).item.selected, isTrue);
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(session.statsVisible, isFalse);
  });

  testWidgets('volume shows an integer while dragging and hides on release', (t) async {
    session.setVolume(65);
    await show(t, 1280);
    final slider = find.byType(SealSlider);
    final bounds = t.getRect(slider);
    final painter = find.descendant(of: slider, matching: find.byType(CustomPaint));
    expect(t.getSize(painter), Size(bounds.width, 28));
    final drag = await t.startGesture(
      Offset(bounds.left + bounds.width * .65, bounds.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(18, 0));
    await t.pumpAndSettle();
    final label = find.textContaining('%');
    expect(label, findsOneWidget);
    final labelRect = t.getRect(label);
    expect(labelRect.left, greaterThanOrEqualTo(bounds.left));
    expect(labelRect.right, lessThanOrEqualTo(bounds.right));
    expect(labelRect.bottom, lessThan(bounds.center.dy));
    await drag.up();
    await t.pumpAndSettle();
    expect(find.textContaining('%'), findsNothing);

    final volume = t.widget<SealSlider>(slider);
    expect(volume.valueLabel!(0), '0%');
    expect(volume.valueLabel!(65), '65%');
  });

  testWidgets('volume boost has a 100% marker and compact readout', (t) async {
    final previous = session;
    session = PlaybackSession(
      stubClient(StubHttpAdapter((_) => {})),
      Hive.box<Object?>('controls'),
      options: const {'volume-max': '150'},
    )
      ..item = previous.item
      ..source = previous.source
      ..sources = previous.sources
      ..duration = 120
      ..loading = false;
    addTearDown(previous.close);
    session.setVolume(135);

    await show(t, 1280);
    final slider = t.widget<SealSlider>(find.byType(SealSlider));
    expect(slider.breakpointValue, 100);
    expect(slider.valueLabel!(100), '100%');
    expect(slider.valueLabel!(135), '135% · Boost');
    expect(slider.semanticLabel, 'Volume 135, Boost');

    await show(t, 320);
    expect(
      t.widget<SealSlider>(find.byType(SealSlider)).valueLabel!(135),
      '+35%',
    );
  });

  testWidgets('bar buttons animate radial glows on hover and press without resizing', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    session.episodes = [session.item!];
    await show(t, 1280);
    final speed = find.byKey(const ValueKey('playerSpeed'));
    expect(find.text('1×'), findsOneWidget);
    expect(find.descendant(of: speed, matching: find.byType(Icon)), findsNothing);
    expect(t.getSize(speed).width, lessThan(56));
    expect(t.getSize(speed).height, 40);
    expect(t.widget<Text>(find.text('1×')).style!.fontSize, 16);
    final danmaku = find.byKey(const ValueKey('playerDanmaku'));
    final danmakuSize = t.getSize(danmaku);
    expect(danmakuSize, const Size(40, 40));
    expect(t.widget<Icon>(find.descendant(
      of: danmaku,
      matching: find.byType(Icon),
    )).size, 24);
    expect(t.widget<Icon>(find.descendant(
      of: find.byKey(const ValueKey('playerPause')),
      matching: find.byType(Icon),
    )).size, 28);
    expect(danmaku.hitTestable(), findsOneWidget);
    final hover = await t.createGesture(kind: PointerDeviceKind.mouse);
    await hover.addPointer(location: Offset.zero);
    await t.pump();
    await hover.moveTo(t.getCenter(danmaku));
    await t.pump(SealMotion.fast);
    final hoverState = t.widget<HoverButtonInherited>(find.descendant(
      of: danmaku,
      matching: find.byType(HoverButtonInherited),
    ));
    expect(hoverState.states, contains(WidgetState.hovered));
    final hoverScale = t.widget<AnimatedScale>(find.descendant(
      of: danmaku,
      matching: find.byType(AnimatedScale),
    ));
    final hoverOpacity = t.widget<AnimatedOpacity>(find.descendant(
      of: danmaku,
      matching: find.byType(AnimatedOpacity),
    ));
    expect(hoverScale.scale, 1);
    expect(hoverScale.duration, SealMotion.fast);
    expect(hoverScale.curve, Curves.easeOutCubic);
    expect(hoverOpacity.opacity, 1);
    expect(hoverOpacity.duration, SealMotion.fast);
    expect(hoverOpacity.curve, Curves.easeOutCubic);
    final hoverGlowFinder = find.descendant(
      of: danmaku,
      matching: find.byType(AnimatedContainer),
    ).last;
    final hoverGlow = t.widget<AnimatedContainer>(hoverGlowFinder);
    expect(t.getSize(hoverGlowFinder), const Size(40, 40));
    final hoverGradient = (hoverGlow.decoration! as BoxDecoration).gradient!
        as RadialGradient;
    expect(hoverGradient.colors.first, SealColors.accent.withValues(alpha: 0.28));
    expect(hoverGradient.colors.last, SealColors.accent.withValues(alpha: 0));
    expect(hoverGlow.decoration, isA<BoxDecoration>().having(
      (decoration) => decoration.gradient,
      'gradient',
      isA<RadialGradient>(),
    ));
    expect(t.getSize(danmaku), danmakuSize);
    await hover.moveTo(Offset.zero);
    await t.pump(SealMotion.fast);
    final exitedState = t.widget<HoverButtonInherited>(find.descendant(
      of: danmaku,
      matching: find.byType(HoverButtonInherited),
    ));
    expect(exitedState.states, isNot(contains(WidgetState.hovered)));
    expect(t.widget<AnimatedScale>(find.descendant(
      of: danmaku,
      matching: find.byType(AnimatedScale),
    )).scale, 0.5);
    expect(t.widget<AnimatedOpacity>(find.descendant(
      of: danmaku,
      matching: find.byType(AnimatedOpacity),
    )).opacity, 0);
    await hover.removePointer();
    await t.pump();

    final mute = find.byKey(const ValueKey('playerMute'));
    final press = await t.startGesture(t.getCenter(mute), kind: PointerDeviceKind.mouse);
    await t.pumpAndSettle();
    final pressScale = t.widget<AnimatedScale>(find.descendant(
      of: mute,
      matching: find.byType(AnimatedScale),
    ));
    expect(pressScale.scale, 1);
    expect(pressScale.duration, SealMotion.fast);
    expect(pressScale.curve, Curves.easeOutCubic);
    final pressOpacity = t.widget<AnimatedOpacity>(find.descendant(
      of: mute,
      matching: find.byType(AnimatedOpacity),
    ));
    expect(pressOpacity.opacity, 1);
    final pressedGlow = t.widget<AnimatedContainer>(find.descendant(
      of: mute,
      matching: find.byType(AnimatedContainer),
    ).last);
    final pressedGradient = (pressedGlow.decoration! as BoxDecoration).gradient!
        as RadialGradient;
    expect(pressedGradient.colors.first, SealColors.accent.withValues(alpha: 0.42));
    expect(t.getSize(mute), const Size(40, 40));
    await press.up();
    await t.pumpAndSettle();

    final previous = find.byKey(const ValueKey('playerPrevious'));
    final disabledState = t.widget<HoverButtonInherited>(find.descendant(
      of: previous,
      matching: find.byType(HoverButtonInherited),
    ));
    expect(disabledState.states, contains(WidgetState.disabled));
    expect(t.widget<AnimatedOpacity>(find.descendant(
      of: previous,
      matching: find.byType(AnimatedOpacity),
    )).opacity, 0);
    expect(t.getSize(previous), const Size(40, 40));
  });
}
