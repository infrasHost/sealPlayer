import 'dart:io';
import 'dart:ui' as ui;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/settings/network_settings.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';

void main() {
  for (final lang in ['zh', 'en']) {
    testWidgets(
      'network settings: $lang overview, editable routes and native tabs',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(lang == 'zh' ? 1100 : 420, 900);
        addTearDown(t.view.reset);
        final box = await Hive.openBox<Object?>(
          'view-$lang',
          bytes: Uint8List(0),
        );
        addTearDown(box.close);
        final nodes = [
          for (final name in ['North', 'West'])
            {'name': name, 'type': 'http', 'server': 'localhost', 'port': 443},
        ];
        const url = 'https://source.invalid/list';
        final boot =
            NetworkBoot(box, () async => null, (_) async {}, Directory('.'))
              ..notice = 'http:403'
              ..phase = BootPhase.ready
              ..profile = NetworkProfile(
                NetworkMode.subscription,
                address: url,
                nodes: nodes,
                selected: 'North',
                feeds: [
                  NetworkFeed(
                    url,
                    nodes,
                    label: 'Library',
                    groups: {
                      'Main': ['North', 'West'],
                    },
                  ),
                ],
              );
        final key = GlobalKey();
        final font = FontLoader('MiSans')
          ..addFont(rootBundle.load('assets/fonts/MiSans-Regular.ttf'));
        await font.load();
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              networkBootProvider.overrideWithValue(boot),
              stateBoxProvider.overrideWithValue(box),
            ],
            child: RepaintBoundary(
              key: key,
              child: FluentApp(
                debugShowCheckedModeBanner: false,
                theme: sealTheme,
                locale: Locale(lang),
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: const [
                  ...AppLocalizations.localizationsDelegates,
                  FluentLocalizations.delegate,
                ],
                home: const ScaffoldPage(
                  content: SingleChildScrollView(
                    padding: EdgeInsets.all(24),
                    child: NetworkSettings(),
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.textContaining(
            lang == 'zh'
                ? '订阅下载失败（HTTP 403）'
                : 'Subscription download failed (HTTP 403)',
          ),
          findsOneWidget,
        );
        expect(find.text(url), findsNothing);
        expect(t.takeException(), isNull);

        expect(
          find.text(lang == 'zh' ? '默认网络出口' : 'Default network route'),
          findsOneWidget,
        );
        expect(find.byType(SettingsCombo<NetworkRoute>), findsNWidgets(2));
        expect(find.text('Library'), findsOneWidget);
        expect(find.text('MetaCubeXD'), findsNothing);
        if (Platform.environment['SEAL_RENDER_NETWORK'] == '1') {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await t.runAsync(() async {
            final image = await boundary.toImage();
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File(
              'docs/local/network-overview-$lang.png',
            ).writeAsBytes(data.buffer.asUint8List());
            image.dispose();
          });
        }
        for (final tab in [1, 2, 3, 4, 5, 6, 0]) {
          final target = find.byKey(ValueKey('network-$tab'));
          await t.ensureVisible(target);
          await t.tap(target);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          if (tab == 1) expect(find.text('West'), findsWidgets);
          if (tab == 2) expect(find.text('Library'), findsWidgets);
          expect(find.text(url), findsNothing);
        }
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
