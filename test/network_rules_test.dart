import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/network_rules.dart';

void main() {
  late NetworkBoot boot;
  late SubscriptionPolicy policy;
  late bool overview, proxies, feeds;
  setUpAll(() async {
    policy = await readSubscriptionPolicy(
      jsonEncode({
        'proxies': [
          {'name': 'West', 'type': 'http', 'server': 'west.example'},
        ],
        'rule-providers': {
          'Games': {
            'type': 'inline',
            'behavior': 'classical',
            'payload': ['IP-CIDR,192.0.2.0/24,no-resolve'],
          },
        },
        'rules': [
          'RULE-SET,Games,West',
          for (var index = 1; index < 5000; index++)
            'DOMAIN,domain$index.example,DIRECT',
          'MATCH,REJECT',
        ],
      }),
      fetch: (_) async => throw StateError('unexpected request'),
    );
  });
  setUp(() async {
    overview = proxies = feeds = false;
    final box = await Hive.openBox<Object?>(
      'rules-widget',
      bytes: Uint8List(0),
    );
    await box.put(
      'servers',
      jsonEncode([
        {
          'id': 'library',
          'name': 'Local',
          'alias': 'Private library',
          'routeOverride': 'subscription',
          'proxyPrivate': true,
          'routes': [
            {'url': 'https://server.example'},
          ],
        },
      ]),
    );
    boot = NetworkBoot(box, () async => null, (_) async {}, Directory('.'));
  });
  tearDown(() => boot.box.close());

  Future<void> mount(
    WidgetTester tester, {
    NetworkMode mode = NetworkMode.direct,
    bool local = false,
    bool enabled = true,
    bool empty = false,
    bool active = true,
  }) async {
    final source = local ? 'local:example' : 'https://feed.example/sub';
    boot.profile = empty
        ? const NetworkProfile(NetworkMode.direct)
        : NetworkProfile(
            mode,
            emby: NetworkRoute.direct,
            others: NetworkRoute.system,
            address: source,
            selected: 'West',
            nodes: policy.nodes,
            feeds: [
              NetworkFeed(
                source,
                policy.nodes,
                policy: policy,
                useRules: enabled,
              ),
            ],
          );
    if (!active) boot.profile = boot.profile!.withSettings(address: '');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(local ? 360 : 850, 850);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(boot.box)],
        child: FluentApp(
          theme: sealTheme,
          locale: Locale(local ? 'zh' : 'en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: ScaffoldPage(
            content: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: NetworkRules(
                boot: boot,
                onOverview: () => overview = true,
                onProxies: () => proxies = true,
                onFeeds: () => feeds = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'server override activates rules without duplicating app routing',
    (tester) async {
      await mount(tester);
      expect(find.text('App routing'), findsNothing);
      expect(find.text('Private library'), findsNothing);
      expect(find.text('Go to Overview'), findsOneWidget);
      expect(find.textContaining('Active · Applies only'), findsOneWidget);
      expect(find.textContaining('Unmatched requests'), findsOneWidget);
      expect(find.textContaining('System proxy unavailable'), findsNothing);
      expect(find.textContaining('server.example'), findsNothing);
      expect(find.textContaining('feed.example'), findsNothing);
      expect(find.byTooltip('Refresh now'), findsOneWidget);
      expect(find.text('1–25 / 5001'), findsOneWidget);
      expect(find.text('domain25.example'), findsNothing);
      expect(find.text('→ West'), findsOneWidget);
      await tap(tester, find.byTooltip('Next page').first);
      expect(find.text('26–50 / 5001'), findsOneWidget);
      expect(find.text('domain25.example'), findsOneWidget);
      await tester.enterText(find.byType(TextBox), 'reject');
      await tester.pumpAndSettle();
      expect(find.text('#5001  ·  MATCH'), findsOneWidget);
      expect(find.text('→ REJECT'), findsOneWidget);
      await tester.enterText(find.byType(TextBox), 'absent');
      await tester.pumpAndSettle();
      expect(find.text('No matching rules.'), findsOneWidget);
      await tap(tester, find.text('Proxy mode'));
      expect(proxies, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('default proxy route alone can use the active rules', (
    tester,
  ) async {
    await boot.box.delete('servers');
    await mount(tester, mode: NetworkMode.subscription);
    expect(find.textContaining('Active · Applies only'), findsOneWidget);
  });

  testWidgets(
    'inactive local rules and inline sets remain readable on a narrow screen',
    (tester) async {
      await mount(tester, local: true, enabled: false);
      await tap(tester, find.text('前往概览'));
      expect(overview, isTrue);
      expect(find.textContaining('已停用'), findsOneWidget);
      expect(find.textContaining('首条命中'), findsNothing);
      expect(find.byTooltip('立即更新'), findsNothing);
      await tap(tester, find.text('订阅规则').last);
      await tap(tester, find.text('Games').last);
      expect(find.text('Games · classical'), findsOneWidget);
      expect(find.text('192.0.2.0/24'), findsOneWidget);
      expect(find.textContaining('no-resolve'), findsOneWidget);
      expect(find.text('→ West'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('saved feed previews rules even with a server override', (
    tester,
  ) async {
    await mount(tester, active: false);
    expect(find.text('Private library'), findsNothing);
    expect(find.text('1–25 / 5001'), findsOneWidget);
    expect(find.text('→ West'), findsOneWidget);
    expect(find.text('Activate'), findsOneWidget);
    expect(find.textContaining('Add a subscription'), findsNothing);
    expect(find.textContaining('Active · Applies only'), findsNothing);
    expect(find.textContaining('Unmatched requests'), findsNothing);
    expect(find.textContaining('feed.example'), findsNothing);
    expect(boot.profile!.active, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty subscription opens the feeds page', (tester) async {
    await mount(tester, empty: true);
    expect(find.byType(TextBox), findsNothing);
    await tap(tester, find.text('Subscriptions'));
    expect(feeds, isTrue);
  });
}
