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
import 'package:sealplayer2/features/settings/settings_widgets.dart';

void main() {
  for (final lang in ['zh', 'en']) {
    testWidgets(
      'network settings: $lang filter, masked edit, attached hint, right switch and narrow layout',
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

        // The group title owns a line, and the refresh hint stays on its field's line.
        final interval = find.text(
          lang == 'zh' ? '自动更新间隔' : 'Refresh interval',
        );
        final autoHint = find.text(
          lang == 'zh'
              ? '自动更新经当前节点依次刷新启用的订阅，不会自行改走救援线路。'
              : 'Enabled subscriptions refresh in turn through the active node. '
                    'Updates never switch to a rescue route on their own.',
        );
        expect(interval, findsOneWidget);
        expect(autoHint, findsOneWidget);
        final labelRect = t.getRect(interval);
        final hintRect = t.getRect(autoHint);
        expect(
          hintRect.left,
          closeTo(labelRect.left, 0.5),
          reason: 'the hint aligns with its setting label',
        );
        expect(
          hintRect.top - labelRect.bottom,
          lessThanOrEqualTo(24),
          reason: 'the hint follows its setting line',
        );
        final sourceTitle = find
            .text(lang == 'zh' ? '订阅管理' : 'Subscriptions')
            .first;
        final titleRect = t.getRect(sourceTitle);
        expect(
          titleRect.left,
          closeTo(labelRect.left, 0.5),
          reason: 'the group title shares the rows indent',
        );
        expect(
          titleRect.bottom,
          lessThan(labelRect.top),
          reason: 'the group title keeps its own line',
        );
        expect(t.widget<Text>(autoHint).style?.fontSize, 14);
        expect(t.widget<Text>(sourceTitle).style?.fontSize, 16);
        expect(
          t
              .getRect(
                find.ancestor(of: interval, matching: find.byType(SettingsRow)),
              )
              .height,
          greaterThanOrEqualTo(60),
          reason: 'a setting row keeps a roomy hit target',
        );
        expect(find.byType(SettingsSwitch), findsNWidgets(2));
        final width = t.view.physicalSize.width / t.view.devicePixelRatio;
        for (var i = 0; i < 2; i++) {
          expect(
            t.getRect(find.byType(SettingsSwitch).at(i)).right,
            closeTo(width - 44, 2),
            reason: 'switches stay in the right column at every width',
          );
        }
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
