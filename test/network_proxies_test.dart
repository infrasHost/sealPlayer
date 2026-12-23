import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/network_proxies.dart';

class _Core extends Fake implements CoreProcess {
  final exit = Completer<int>();
  final selections = {'Auto': 'East'};
  final measured = <String>[];
  final puts = <(String, String)>[];
  int statusReads = 0;
  bool fail = false;

  @override
  String get authority => '127.0.0.1:11000';
  @override
  bool get alive => !exit.isCompleted;
  @override
  Future<int> get exited => exit.future;
  @override
  Future<void> stop() async {
    if (alive) exit.complete(0);
  }

  @override
  Future<void> select(String group, String member) async {
    puts.add((group, member));
    selections[group] = member;
  }

  @override
  Future<Map<String, String>> groupStatus() async {
    statusReads++;
    if (fail) throw StateError('offline');
    return {...selections};
  }

  @override
  Future<int> delay(String name, String url, int timeout) async {
    measured.add(name);
    return name == 'West' ? -1 : 27;
  }
}

class _Boot extends NetworkBoot {
  _Boot(Box<Object?> box)
    : super(box, () async => null, (_) async {}, Directory('.'));
  late _Core core;
  @override
  Future<CoreProcess> launch(NetworkProfile profile) async => core = _Core();
}

void main() {
  late _Boot boot;
  late NetworkProfile profile;
  late bool opened;
  setUp(() async {
    opened = false;
    boot = _Boot(
      await Hive.openBox<Object?>('proxy-widgets', bytes: Uint8List(0)),
    );
    final policy = await readSubscriptionPolicy('''
proxies:
  - {name: West, type: http, server: west.example}
  - {name: East, type: socks5, server: east.example, port: 1080, udp: true}
  - {name: South, type: http, server: south.example}
proxy-groups:
  - {name: Main, type: select, proxies: [West, East, Auto, DIRECT]}
  - {name: Auto, type: url-test, proxies: [West, East]}
rules: ['MATCH,Main']
''', fetch: (_) async => throw StateError('unexpected fetch'));
    const source = 'https://example.test/feed';
    profile = NetworkProfile(
      NetworkMode.direct,
      address: source,
      selected: 'West',
      nodes: policy.nodes,
      feeds: [
        NetworkFeed(
          source,
          policy.nodes,
          label: 'Library',
          policy: policy,
          groups: policy.groups,
        ),
      ],
    );
    await boot.apply(profile, save: false);
  });
  tearDown(() async {
    await boot.shutdown();
    await boot.box.close();
  });

  Future<void> mount(
    WidgetTester tester, {
    String language = 'en',
    double width = 920,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 780);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FluentApp(
        theme: sealTheme,
        locale: Locale(language),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        home: ScaffoldPage(
          content: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: NetworkProxies(boot: boot, onFeeds: () => opened = true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('global group and node selections remain in sync', (
    tester,
  ) async {
    await mount(tester);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey(('', 'West')))).dy,
      tester.getTopLeft(find.byKey(const ValueKey(('', 'East')))).dy,
    );
    expect(find.text('UDP'), findsOneWidget);
    expect(find.text('SOCKS5'), findsOneWidget);
    await tap(tester, find.text('Auto'));
    expect(boot.profile!.selected, 'Auto');
    expect(boot.exitLabel, 'Auto → East');
    await tap(tester, find.byKey(const ValueKey(('group-toggle', 'Main'))));
    expect(find.text('South'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey(('Main', 'East'))));
    expect(boot.core.puts, [
      ('Seal proxy', 'Auto'),
      ('Main', 'East'),
      ('Seal proxy', 'Main'),
    ]);
    expect(boot.profile!.active!.selections['Main'], 'East');
    expect(boot.profile!.group, isEmpty);
    expect(boot.profile!.selected, 'Main');
    expect(boot.profile!.mode, NetworkMode.direct);
    expect(boot.exitLabel, 'Main → East');
    await tester.pumpAndSettle();
    expect(find.text('Global proxy · Main → East'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey(('', 'West'))));
    expect(boot.profile!.selected, 'West');
    expect(boot.profile!.active!.selections['Main'], 'East');
    await tap(tester, find.byKey(const ValueKey(('Main', 'East'))));
    expect(boot.profile!.selected, 'Main');
    expect(boot.profile!.active!.selections['Main'], 'East');
    expect(boot.exitLabel, 'Main → East');
    expect(find.byTooltip('Current global proxy'), findsOneWidget);
    await tap(tester, find.text('Rule'));
    expect(boot.profile!.ruleMode, isTrue);
    expect(find.byTooltip('Set as global proxy'), findsNothing);
    await tap(tester, find.byKey(const ValueKey(('Main', 'West'))));
    expect(boot.profile!.active!.selections['Main'], 'West');
    expect(boot.profile!.selected, 'Main');
    expect(boot.exitLabel, 'Main → West');
    await tap(tester, find.text('Global'));
    expect(boot.profile!.ruleMode, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow layout expands and collapses groups independently', (
    tester,
  ) async {
    await mount(tester, language: 'zh', width: 340);
    await tap(tester, find.byTooltip('全部收起').first);
    expect(find.text('West'), findsNothing);
    await tap(tester, find.byKey(const ValueKey(('group-toggle', 'Auto'))));
    await tap(tester, find.byKey(const ValueKey(('group-toggle', 'Main'))));
    expect(find.byKey(const ValueKey(('Auto', 'West'))), findsOneWidget);
    expect(find.byKey(const ValueKey(('Main', 'West'))), findsOneWidget);
    expect(find.text('South'), findsNothing);
    await tap(tester, find.byKey(const ValueKey(('Main', 'West'))));
    expect(boot.profile!.selected, 'Main');
    await tap(tester, find.byKey(const ValueKey(('group-toggle', 'Main'))));
    expect(find.byKey(const ValueKey(('Auto', 'West'))), findsOneWidget);
    expect(find.byKey(const ValueKey(('Main', 'West'))), findsNothing);
    await tap(tester, find.byTooltip('全部展开').first);
    expect(find.byKey(const ValueKey(('', 'West'))), findsOneWidget);
    expect(find.byKey(const ValueKey(('Auto', 'West'))), findsOneWidget);
    expect(find.byKey(const ValueKey(('Main', 'West'))), findsOneWidget);
    expect(find.byKey(const ValueKey(('', 'South'))), findsOneWidget);
    await tap(tester, find.byTooltip('全部收起').first);
    expect(find.text('West'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large feeds bound expansion and search all hidden nodes', (
    tester,
  ) async {
    final names = List.generate(90, (index) => 'Node $index');
    final feed = NetworkFeed(
      profile.address,
      [
        for (final name in names) {'name': name, 'type': 'http'},
      ],
      groups: {for (var index = 0; index < 7; index++) 'Group $index': names},
    );
    boot.profile = profile.withSettings(feeds: [feed], selected: names.first);
    await mount(tester);
    await tap(tester, find.byTooltip('Collapse all').first);
    await tap(tester, find.byTooltip('Expand all').first);
    expect(find.text('Node 0'), findsNWidgets(8));
    expect(find.text('Node 25'), findsNothing);
    await tap(tester, find.textContaining('Show more').first);
    expect(find.byKey(const ValueKey(('Group 0', 'Node 25'))), findsOneWidget);
    expect(find.text('Node 25'), findsOneWidget);
    await tester.enterText(find.byType(TextBox), 'Node 89');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(('', 'Node 89'))), findsOneWidget);
    expect(find.text('Node 0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'measures one, nested leaves or all and retains status on errors',
    (tester) async {
      await mount(tester);
      await tap(tester, find.byTooltip('Test latency · East'));
      expect(boot.core.measured, ['East']);
      expect(find.text('27 ms'), findsOneWidget);
      boot.core.measured.clear();
      await tap(tester, find.byTooltip('Test group · Main'));
      expect(boot.core.measured, unorderedEquals(['West', 'East']));
      expect(find.text('Failed'), findsOneWidget);
      boot.core.measured.clear();
      await tap(tester, find.text('Test all'));
      expect(boot.core.measured, unorderedEquals(['West', 'East', 'South']));
      expect(find.textContaining('Auto test  ·  2  ·  East'), findsOneWidget);
      boot.core.fail = true;
      await tester.pump(const Duration(seconds: 6));
      expect(find.textContaining('Auto test  ·  2  ·  East'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow Chinese layout filters, sorts and accepts keyboard selection',
    (tester) async {
      await mount(tester, language: 'zh', width: 360);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey(('', 'West')))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey(('', 'East')))).dy,
        ),
      );
      await tap(tester, find.text('订阅顺序'));
      await tap(tester, find.text('按名称排序'));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey(('', 'East')))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey(('', 'West')))).dy,
        ),
      );
      await tester.enterText(find.byType(TextBox), 'nothing');
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的节点。'), findsOneWidget);
      await tester.enterText(find.byType(TextBox), 'eAs');
      await tester.pumpAndSettle();
      expect(find.text('West'), findsNothing);
      Focus.of(tester.element(find.text('East'))).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(boot.profile!.selected, 'East');
      await tap(tester, find.text('所有节点'));
      expect(find.byKey(const ValueKey(('', 'East'))), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('probe dialog validates HTTPS and bounds before saving', (
    tester,
  ) async {
    await mount(tester, width: 380);
    await tap(tester, find.byTooltip('Test settings'));
    final fields = find.descendant(
      of: find.byType(ContentDialog),
      matching: find.byType(TextBox),
    );
    await tester.enterText(fields.first, 'http://probe.example');
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(fields.first, 'https://probe.example');
    await tester.enterText(fields.last, '900');
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.enterText(fields.last, '5000');
    await tester.pump();
    await tap(tester, find.text('Save'));
    expect(boot.profile!.probeUrl, 'https://probe.example');
    expect(boot.profile!.timeout, 5000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved feed previews nodes until explicit activation', (
    tester,
  ) async {
    await boot.configure(profile.withSettings(address: ''));
    await mount(tester, width: 360);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('West'), findsOneWidget);
    expect(find.textContaining('Add a subscription'), findsNothing);
    expect(find.textContaining('Global proxy ·'), findsNothing);
    expect(find.byIcon(FluentIcons.check_mark), findsNothing);
    expect(boot.profile!.active, isNull);
    expect(boot.core.statusReads, 0);
    expect(boot.core.measured, isEmpty);

    await tap(tester, find.text('Activate'));
    expect(boot.profile!.active!.url, profile.address);
    expect(boot.profile!.mode, NetworkMode.direct);
    expect(find.text('Global proxy · West'), findsOneWidget);
    expect(boot.core.statusReads, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty catalog links to subscriptions', (tester) async {
    boot.profile = const NetworkProfile(NetworkMode.direct);
    await mount(tester);
    await tap(tester, find.text('Subscriptions'));
    expect(opened, isTrue);
  });

  testWidgets('old groups filter nodes without becoming selectable proxies', (
    tester,
  ) async {
    final feed = NetworkFeed(
      profile.address,
      profile.nodes,
      groups: {
        'Favorites': ['West', 'East'],
      },
    );
    boot.profile = profile.withSettings(feeds: [feed]);
    await mount(tester);
    await tap(tester, find.byTooltip('Collapse all').first);
    await tap(
      tester,
      find.byKey(const ValueKey(('group-toggle', 'Favorites'))),
    );
    expect(find.text('South'), findsNothing);
    expect(find.byTooltip('Set as global proxy'), findsNothing);
    await tap(tester, find.byKey(const ValueKey(('Favorites', 'West'))));
    expect(boot.profile!.selected, 'West');
    await tap(tester, find.byKey(const ValueKey(('Favorites', 'East'))));
    expect(boot.profile!.selected, 'East');
    expect(boot.profile!.group, 'Favorites');
    expect(boot.profile!.active!.selections, isEmpty);
    await tap(tester, find.byKey(const ValueKey(('group-toggle', ''))));
    await tap(tester, find.byKey(const ValueKey(('', 'West'))));
    expect(boot.profile!.selected, 'West');
    expect(boot.profile!.group, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
