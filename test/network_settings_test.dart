import 'dart:async';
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
import 'package:sealplayer2/features/settings/network_feeds.dart';
import 'package:sealplayer2/features/settings/network_settings.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';

class _Boot extends NetworkBoot {
  _Boot(Box<Object?> box)
    : super(box, () async => null, (_) async {}, Directory('.'));

  Completer<String>? pending;

  @override
  Future<void> retry() async {
    phase = BootPhase.ready;
    notifyListeners();
  }

  @override
  Future<String> checkNetwork(String service) =>
      pending?.future ?? Future.value(service == 'IP' ? '192.0.2.41' : '17 ms');

  void update(NetworkProfile next) {
    profile = next;
    notifyListeners();
  }
}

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
        final boot = _Boot(box)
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
                ? '没能下载订阅，请向服务商确认链接是否有效。'
                : 'Could not download the subscription. Ask your provider to check the link.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('HTTP 403'), findsNothing);
        final notice = t.widget<InfoBar>(find.byType(InfoBar).first);
        notice.onClose!();
        await t.pumpAndSettle();
        expect(boot.notice, isEmpty);
        boot.phase = BootPhase.failed;
        boot.update(boot.profile!);
        await t.pumpAndSettle();
        expect(find.byType(SettingsCombo<NetworkRoute>), findsNothing);
        final recoveryLabels = AppLocalizations.of(
          t.element(find.byType(NetworkSettings)),
        );
        expect(find.text(recoveryLabels.netServiceOffline), findsOneWidget);
        await t.tap(find.text(recoveryLabels.netRetryService));
        await t.pumpAndSettle();
        expect(boot.phase, BootPhase.ready);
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
        Future<void> tap(Finder target) async {
          await t.ensureVisible(target);
          await t.tap(target);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }

        Future<void> open(int tab) => tap(find.byKey(ValueKey('network-$tab')));
        final original = boot.profile!;
        await tap(find.text('IP'));
        await tap(find.text('Cloudflare'));
        await open(4);
        await tap(find.text(lang == 'zh' ? '前往概览' : 'Go to Overview'));
        expect(find.text('IP · 192.0.2.41'), findsOneWidget);
        expect(find.text('Cloudflare · 17 ms'), findsOneWidget);
        await open(1);
        boot.update(original.withSettings(selected: 'West'));
        await open(0);
        expect(find.text('IP'), findsOneWidget);
        expect(find.text('Cloudflare'), findsOneWidget);

        final pending = boot.pending = Completer<String>();
        await tap(find.text('IP'));
        expect(find.text('IP · …'), findsOneWidget);
        boot.update(
          boot.profile!.withSettings(
            feeds: [
              original.active!.edit(selections: {'Main': 'West'}),
            ],
          ),
        );
        await t.pumpAndSettle();
        boot.pending = null;
        await tap(find.text('IP'));
        pending.complete('192.0.2.42');
        await t.pumpAndSettle();
        expect(find.text('IP · 192.0.2.41'), findsOneWidget);
        boot.update(boot.profile!.withSettings(mode: NetworkMode.direct));
        await t.pumpAndSettle();
        await tap(find.text('IP'));
        boot.startedAt = DateTime(2026);
        boot.update(boot.profile!);
        await t.pumpAndSettle();
        expect(find.text('IP'), findsOneWidget);
        boot.update(original);
        for (final tab in [1, 2, 3, 4, 5, 6, 0]) {
          await open(tab);
          if (tab == 1) expect(find.text('West'), findsWidgets);
          if (tab == 2) expect(find.text('Library'), findsWidgets);
          expect(find.text(url), findsNothing);
        }
        final labels = AppLocalizations.of(
          t.element(find.byType(NetworkSettings)),
        );
        boot.notice = 'staleSelection';
        boot.update(original);
        await t.pumpAndSettle();
        await tap(
          find.descendant(
            of: find.byType(InfoBar),
            matching: find.text(labels.netSources),
          ),
        );
        expect(find.byType(NetworkFeeds), findsOneWidget);
        boot.notice = '';
        boot.profile = NetworkProfile(
          NetworkMode.direct,
          feeds: [
            NetworkFeed(url, nodes, label: 'Library'),
            NetworkFeed('local:archive', [
              for (var index = 1; index <= 46; index++)
                {...nodes.first, 'name': 'Archive $index'},
            ], label: 'Archive'),
          ],
        );
        await open(0);
        expect(find.text(labels.netInactive), findsOneWidget);
        await open(1);
        await tap(find.text('Library'));
        await tap(find.text('Archive').last);
        expect(find.text('Archive 46'), findsOneWidget);
        expect(find.text('West'), findsNothing);
        await open(4);
        expect(find.text('Archive'), findsOneWidget);
        expect(find.textContaining('46'), findsOneWidget);
        expect(
          find.textContaining(lang == 'zh' ? '不含可用规则' : 'no usable rules'),
          findsOneWidget,
        );
        expect(find.text(labels.netEmpty), findsNothing);
        expect(find.text(labels.netActivate), findsOneWidget);
        expect(boot.profile!.active, isNull);
        expect(boot.profile!.mode, NetworkMode.direct);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
