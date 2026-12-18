import 'dart:async';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/player/playback_session.dart';
import 'package:sealplayer2/player/ui/player_page.dart';

import 'support/fake_emby.dart';

void main() {
  testWidgets(
    'CRT survives pop, contracts to a line and a point, then clears',
    (tester) async {
      tester.view.physicalSize = const Size(480, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final boundary = GlobalKey();
      final state = await Hive.openBox<Object?>('crt', bytes: Uint8List(0));
      addTearDown(Hive.close);
      final pending = Completer<Object?>();
      const host = MethodChannel('sealplayer/video_host');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(host, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(host, null));
      var taps = 0;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => GestureDetector(
              onTap: () => taps++,
              child: const ColoredBox(color: Color(0xffff0000)),
            ),
          ),
          GoRoute(
            path: '/play/movie',
            pageBuilder: (_, _) =>
                const NoTransitionPage(child: PlayerPage(itemId: 'movie')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: ProviderScope(
            overrides: [
              stateBoxProvider.overrideWithValue(state),
              supportDirProvider.overrideWithValue('build'),
              embyProvider.overrideWithValue(
                stubClient(StubHttpAdapter((_) => pending.future)),
              ),
            ],
            child: FluentApp.router(
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                FluentLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            ),
          ),
        ),
      );
      Future<void> leavePlayer({
        bool loaded = true,
        bool failed = false,
        bool systemBack = false,
      }) async {
        router.push('/play/movie');
        await tester.pump();
        await tester.pump();
        final session = PlaybackSession.active!..loading = !loaded;
        if (failed) session.error = StateError('Playback failed');
        if (systemBack) {
          await session.setFullscreen(true);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(session.fullscreen, isFalse);
          expect(PlaybackSession.active, session);
          await tester.binding.handlePopRoute();
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await tester.pump();
        expect(find.byType(PlayerPage), findsNothing);
        expect(PlaybackSession.active, isNull);
      }

      Future<List<int>> frame(int elapsed) async {
        await tester.pump(Duration(milliseconds: elapsed));
        final layer =
            boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        return (await tester.runAsync(() async {
          final image = await layer.toImage();
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final samples = [
            for (final offset in [
              480 * 5 + 120,
              480 * 160 + 120,
              480 * 160 + 240,
            ])
              pixels.getUint8(4 * offset),
          ];
          image.dispose();
          return samples;
        }))!;
      }

      await leavePlayer(systemBack: true);
      final snow = await frame(0);
      expect(snow, everyElement(inInclusiveRange(4, 45)));
      expect(await frame(35), snow);
      expect((await frame(60)).first, 0);
      expect(await frame(65), [0, greaterThan(100), greaterThan(190)]);
      expect(await frame(65), [0, 0, greaterThan(200)]);
      await tester.tapAt(const Offset(160, 90));
      expect(taps, 1);
      expect(await frame(55), everyElement(inExclusiveRange(0, 255)));
      expect(await frame(40), everyElement(255));

      await leavePlayer();
      expect(await frame(0), snow);
      await leavePlayer(loaded: false);
      expect(await frame(0), everyElement(255));
      await leavePlayer(failed: true);
      expect(await frame(0), everyElement(255));
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await leavePlayer();
      expect(await frame(0), everyElement(255));
    },
  );
}
