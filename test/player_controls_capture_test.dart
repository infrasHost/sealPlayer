import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/widgets/seal_slider.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/player/playback_session.dart';
import 'package:sealplayer2/player/ui/player_controls.dart';

import 'support/fake_emby.dart';

const _captureKey = ValueKey('playerControlsCapture');

class _Harness extends StatelessWidget {
  const _Harness({required this.session});
  final PlaybackSession session;

  @override
  Widget build(BuildContext context) => FluentApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('en'),
    theme: sealTheme,
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      FluentLocalizations.delegate,
    ],
    home: Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Color(0xFF10151C))),
        Align(
          alignment: Alignment.bottomCenter,
          child: ListenableBuilder(
            listenable: session,
            builder: (context, _) => PlayerBottomBar(
              session: session,
              onScreenshot: () {},
              onMenu: (_) {},
              onSubtitleSearch: () {},
              onSubtitleStyle: () {},
              onDanmaku: () {},
              routes: const ['A', 'B'],
              route: 0,
              onRoute: (_) {},
            ),
          ),
        ),
      ],
    ),
  );
}

Future<void> _save(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: 1)))!;
  final data = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  ))!;
  final output = Directory('docs/local')..createSync(recursive: true);
  await tester.runAsync(
    () =>
        File('${output.path}${Platform.pathSeparator}$name')
            .writeAsBytes(data.buffer.asUint8List()),
  );
  image.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
          'packages/fluent_ui/FluentIcons',
        )..addFont(rootBundle.load('packages/fluent_ui/fonts/FluentIcons.ttf')))
        .load();
    await (FontLoader('MiSans')
          ..addFont(rootBundle.load('assets/fonts/MiSans-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/MiSans-Medium.ttf'))
          ..addFont(rootBundle.load('assets/fonts/MiSans-Semibold.ttf')))
        .load();
  });
  testWidgets('captures stable player control states', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 900);
    final box = await Hive.openBox<Object?>(
      'controls-capture',
      bytes: Uint8List(0),
    );
    final source = MediaSourceInfo(
      id: 'capture',
      mediaStreams: [
        for (final (index, title) in ['Stereo', 'Commentary'].indexed)
          MediaStream(
            index: index,
            type: MediaStreamType.audio,
            displayTitle: title,
          ),
        for (final (index, title) in ['English', 'Chinese'].indexed)
          MediaStream(
            index: index + 2,
            type: MediaStreamType.subtitle,
            displayTitle: title,
          ),
      ],
    );
    final session = PlaybackSession(stubClient(StubHttpAdapter((_) => {})), box)
      ..item = BaseItem(id: 'item', name: 'Fixture movie')
      ..source = source
      ..sources = [source]
      ..duration = 120
      ..loading = false
      ..position = 3
      ..subtitleIndex = 2;
    session.setVolume(65);
    addTearDown(() async {
      await session.close();
      await Hive.close();
      tester.view.reset();
    });

    await tester.pumpWidget(
      RepaintBoundary(
        key: _captureKey,
        child: _Harness(session: session),
      ),
    );
    await _save(tester, 'controls-order-default.png');

    await tester.tap(find.byKey(const ValueKey('playerSettings')));
    await _save(tester, 'controls-settings-menu.png');
    await tester.tap(find.byKey(const ValueKey('playerStatsToggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('playerSettings')));
    await tester.pumpAndSettle();
    await _save(tester, 'controls-settings-stats-enabled.png');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(
      location: tester.getCenter(find.byKey(const ValueKey('playerSettings'))),
    );
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('playerSettings'))),
    );
    await _save(tester, 'controls-hover-settings.png');
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('playerDanmaku'))),
    );
    await _save(tester, 'controls-hover-danmaku.png');
    await mouse.removePointer();

    final mute = find.byKey(const ValueKey('playerMute'));
    final press = await tester.startGesture(
      tester.getCenter(mute),
      kind: PointerDeviceKind.mouse,
    );
    await _save(tester, 'controls-pressed-mute.png');
    await press.up();
    await tester.pumpAndSettle();
    session.toggleMute();
    await tester.pumpAndSettle();

    final slider = find.byType(SealSlider);
    final bounds = tester.getRect(slider);
    final drag = await tester.startGesture(
      Offset(bounds.left + bounds.width * .65, bounds.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(18, 0));
    await tester.pumpAndSettle();
    await _save(tester, 'controls-volume-dragging.png');
    await drag.up();
    await tester.pumpAndSettle();
  });
}
