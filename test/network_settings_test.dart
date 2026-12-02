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
import 'package:sealplayer2/features/settings/network_settings.dart';

void main() {
  for (final lang in ['zh', 'en']) {
    testWidgets(
      'network settings: $lang filter, masked edit and narrow layout',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(lang == 'zh' ? 760 : 420, 700);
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
            overrides: [networkBootProvider.overrideWithValue(boot)],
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
        if (Platform.environment['SEAL_RENDER_NETWORK'] == '1') {
          final boundary =
              key.currentContext!.findRenderObject() as RenderRepaintBoundary;
          await t.runAsync(() async {
            final image = await boundary.toImage();
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File(
              'build/phase4-network-$lang.png',
            ).writeAsBytes(data.buffer.asUint8List());
            image.dispose();
          });
        }
        final edit = find.text(lang == 'zh' ? '编辑订阅' : 'Edit subscription');
        await t.ensureVisible(edit);
        await t.tap(edit);
        await t.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(ContentDialog),
            matching: find.byWidgetPredicate(
              (w) => w is TextBox && w.obscureText,
            ),
          ),
          findsOneWidget,
        );
        await t.tap(find.text(lang == 'zh' ? '取消' : 'Cancel'));
        await t.pumpAndSettle();
        final filter = find.byType(TextBox);
        await t.ensureVisible(filter);
        await t.enterText(filter, 'missing');
        await t.pumpAndSettle();
        expect(
          find.text(lang == 'zh' ? '没有匹配的节点。' : 'No matching nodes.'),
          findsOneWidget,
        );
        final enablePanel = find.text(
          lang == 'zh' ? '启用本机面板' : 'Enable the local dashboard',
        );
        final openPanel = find.text(lang == 'zh' ? '打开面板' : 'Open dashboard');
        expect(openPanel, findsNothing);
        await t.ensureVisible(enablePanel);
        await t.tap(enablePanel);
        await t.pumpAndSettle();
        expect(openPanel, findsOneWidget);
        expect(
          boot.panel,
          isNull,
          reason: 'Enabling the entry must not start the listener',
        );
        await t.tap(enablePanel);
        await t.pumpAndSettle();
        expect(openPanel, findsNothing);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
