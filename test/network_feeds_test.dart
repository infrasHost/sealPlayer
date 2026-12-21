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
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/network_feeds.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';

class _Core extends Fake implements CoreProcess {
  final exit = Completer<int>();
  @override
  String get authority => 'seal:fixture@127.0.0.1:12345';
  @override
  bool get alive => !exit.isCompleted;
  @override
  Future<int> get exited => exit.future;
  @override
  Future<void> stop() async {
    if (alive) exit.complete(0);
  }
}

class _Boot extends NetworkBoot {
  _Boot(Box<Object?> box, NetworkProfile profile)
    : super(box, () async => profile.encode(), (_) async {}, Directory('.'));

  @override
  Future<CoreProcess> launch(NetworkProfile profile) async => _Core();
}

void main() {
  const source = 'https://provider.invalid/private-feed-key';
  const proxiedServer =
      '[{"id":"library","alias":"Cinema","routeOverride":"subscription"}]';
  const nodes = [
    {'name': 'North', 'type': 'http', 'server': 'localhost', 'port': 8080},
  ];
  const remote = NetworkFeed(
    source,
    nodes,
    label: 'Studio',
    via: NetworkMode.system,
    interval: 6,
    usedBytes: 1 << 30,
    totalBytes: 4 << 30,
    expires: 1893456000000,
    updated: 1767225600000,
  );
  const local = NetworkFeed(
    'local:fixture',
    [
      ...nodes,
      {'name': 'West', 'type': 'http', 'server': 'localhost', 'port': 8081},
    ],
    label: 'Offline',
    enabled: false,
    lastNode: 'West',
  );
  late _Boot boot;
  late Box<Object?> box;
  var visits = 0;

  setUp(() async {
    box = await Hive.openBox<Object?>('feeds', bytes: Uint8List(0));
    visits = 0;
    boot = _Boot(
      box,
      const NetworkProfile(
        NetworkMode.direct,
        address: source,
        nodes: nodes,
        selected: 'North',
        feeds: [remote, local],
      ),
    );
    await boot.load();
    expect(boot.phase, BootPhase.ready);
  });
  tearDown(() async {
    await boot.shutdown();
    await box.close();
  });

  Future<AppLocalizations> show(
    WidgetTester tester, {
    bool narrow = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(narrow ? 340 : 910, 730);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FluentApp(
        theme: sealTheme,
        locale: Locale(narrow ? 'en' : 'zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        home: ScaffoldPage(
          content: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ListenableBuilder(
              listenable: boot,
              builder: (_, _) =>
                  NetworkFeeds(boot: boot, onProxies: () => visits++),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(NetworkFeeds)));
  }

  testWidgets(
    'two-column cards show usage and reorder without changing the active feed',
    (tester) async {
      final labels = await show(tester);
      expect(find.text('1.0 GB / 4.0 GB'), findsOneWidget);
      expect(tester.widget<ProgressBar>(find.byType(ProgressBar)).value, 25);
      expect(find.textContaining('到期'), findsOneWidget);
      expect(find.textContaining('private-feed-key'), findsNothing);
      expect(find.textContaining(local.url), findsNothing);
      expect(find.byTooltip(labels.netDelete), findsNWidgets(2));
      expect(find.byTooltip(labels.netRefresh), findsOneWidget);
      expect(find.byType(SettingsSwitch), findsOneWidget);
      expect(find.textContaining('自动更新 6 小时'), findsOneWidget);
      await tester.tap(find.text('管理节点'));
      await tester.pumpAndSettle();
      expect(visits, 1);
      await tester.tap(find.byType(SettingsSwitch));
      await tester.pumpAndSettle();
      expect(boot.profile!.active!.enabled, isFalse);
      expect(find.textContaining('自动更新 关闭'), findsOneWidget);
      final first = tester.getCenter(find.text('Studio'));
      final second = tester.getCenter(find.text('Offline'));
      expect(first.dy, second.dy);
      await tester.drag(
        find.byIcon(FluentIcons.gripper_dots_vertical).first,
        second - first,
      );
      await tester.pumpAndSettle();
      expect(boot.profile!.catalog.first.local, isTrue);
      expect(boot.profile!.active!.url, source);
      await tester.tap(find.text('使用此订阅'));
      await tester.pumpAndSettle();
      expect(boot.profile!.active!.url, local.url);
      expect(boot.profile!.selected, 'West');
      expect(boot.profile!.mode, NetworkMode.direct);
      await tester.tap(find.byTooltip(labels.netDelete).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.netDelete).last);
      await tester.pumpAndSettle();
      expect(boot.profile!.catalog.single.local, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('direct routing allows deleting the sole active feed', (
    tester,
  ) async {
    await boot.removeFeed(local);
    final labels = await show(tester);
    expect(boot.profile!.active!.url, source);
    await tester.tap(find.byTooltip(labels.netDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.text(labels.netDelete).last);
    await tester.pumpAndSettle();
    expect(boot.profile!.catalog, isEmpty);
    expect(boot.profile!.active, isNull);
    expect(boot.profile!.selected, isEmpty);
    expect(boot.profile!.mode, NetworkMode.direct);
  });

  testWidgets('one server override protects only the active feed', (
    tester,
  ) async {
    await box.put('servers', proxiedServer);
    await show(tester);
    final buttons = find.widgetWithIcon(IconButton, FluentIcons.delete);
    expect(tester.widget<IconButton>(buttons.first).onPressed, isNull);
    expect(tester.widget<IconButton>(buttons.last).onPressed, isNotNull);
    expect(find.byTooltip('Cinema 正在使用此订阅，请先切换出口。'), findsOneWidget);
  });

  testWidgets('deletion rechecks server overrides after confirmation', (
    tester,
  ) async {
    final labels = await show(tester);
    await tester.tap(find.byTooltip(labels.netDelete).first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ContentDialog),
        matching: find.text('Studio'),
      ),
      findsOneWidget,
    );
    await box.put('servers', proxiedServer);
    await tester.tap(find.text(labels.netDelete).last);
    await tester.pumpAndSettle();
    expect(find.byType(ContentDialog), findsNothing);
    expect(boot.profile!.active!.url, source);
    expect(boot.profile!.catalog, hasLength(2));
    expect(find.byTooltip('Cinema 正在使用此订阅，请先切换出口。'), findsOneWidget);
  });

  testWidgets('group reset lists invalid choices and requires consent', (
    tester,
  ) async {
    final labels = await show(tester, narrow: true);
    final context = tester.element(find.byType(NetworkFeeds));
    for (final accept in [false, true]) {
      final result = context.confirmFeedReset(['Main group', 'Backup group']);
      await tester.pumpAndSettle();
      expect(find.textContaining('Main group'), findsOneWidget);
      expect(find.textContaining('Backup group'), findsOneWidget);
      expect(find.textContaining('private-feed-key'), findsNothing);
      await tester.tap(find.text(accept ? 'Reset and update' : labels.cancel));
      await tester.pumpAndSettle();
      expect(await result, accept);
      expect(find.byType(ContentDialog), findsNothing);
    }
  });

  testWidgets(
    'inactive subscriptions can choose another node before activation',
    (tester) async {
      final labels = await show(tester, narrow: true);
      await tester.ensureVisible(find.byTooltip(labels.netChoose));
      await tester.tap(find.byTooltip(labels.netChoose));
      await tester.pumpAndSettle();
      expect(find.text('West'), findsOneWidget);
      await tester.tap(find.text('West'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('North'));
      await tester.pumpAndSettle();
      expect(boot.profile!.active!.url, source);
      await tester.tap(find.text(labels.netUse));
      await tester.pumpAndSettle();
      expect(boot.profile!.active!.url, local.url);
      expect(boot.profile!.selected, 'North');
      expect(boot.profile!.mode, NetworkMode.direct);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'English narrow editor masks links and changes saved options without a download',
    (tester) async {
      final labels = await show(tester, narrow: true);
      expect(
        tester.getCenter(find.text('Offline')).dy,
        greaterThan(tester.getCenter(find.text('Studio')).dy),
      );
      expect(tester.widget<TextBox>(find.byType(TextBox)).obscureText, isTrue);
      expect(
        tester.widget<PasswordBox>(find.byType(PasswordBox)).revealMode,
        PasswordRevealMode.peekAlways,
      );
      await tester.tap(find.byTooltip(labels.netEditSource).first);
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(ContentDialog),
        matching: find.byType(TextBox),
      );
      final address = tester.widget<TextBox>(fields.last);
      expect(address.obscureText, isTrue);
      expect(address.controller!.text, source);
      await tester.enterText(fields.first, 'New studio');
      await tester.tap(find.text(labels.netSystem));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.netInherit).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.netHours(6)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.netHours(12)).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.netSave));
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      final saved = boot.profile!.active!;
      expect(saved.label, 'New studio');
      expect(saved.via, isNull);
      expect(saved.interval, 12);
      expect(saved.usedBytes, remote.usedBytes);
      expect(saved.nodes, nodes);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'invalid imports stay masked and never replace the active profile',
    (tester) async {
      final labels = await show(tester);
      await tester.enterText(
        find.byType(TextBox),
        'http://provider.invalid/unsafe',
      );
      await tester.tap(find.text('导入'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextBox>(find.byType(TextBox).last).obscureText,
        isTrue,
      );
      await tester.tap(find.text(labels.netSave));
      await tester.pumpAndSettle();
      expect(find.text(labels.netSubAddress), findsOneWidget);
      await tester.tap(find.text(labels.cancel));
      await tester.pumpAndSettle();
      expect(boot.profile!.active!.url, source);
      expect(boot.profile!.catalog, hasLength(2));
    },
  );

  testWidgets('keyboard reorder keeps focus on the same subscription', (
    tester,
  ) async {
    await show(tester, narrow: true);
    Focus.of(tester.element(find.text('Manage nodes'))).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(boot.profile!.catalog.last.url, source);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(boot.profile!.catalog.first.url, source);
    expect(boot.profile!.active!.url, source);
    expect(tester.takeException(), isNull);
  });

  testWidgets('local file imports retain no path or automatic refresh', (
    tester,
  ) async {
    final labels = await show(tester);
    const selector = MethodChannel('plugins.flutter.io/file_selector');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final fixture = Directory.systemTemp.createTempSync('seal-feeds-');
    final file = File('${fixture.path}/private-name.yaml')
      ..writeAsStringSync(
        'proxies:\n  - {name: West, type: http, server: localhost, port: 8080}\n',
      );
    addTearDown(() => fixture.deleteSync(recursive: true));
    messenger.setMockMethodCallHandler(selector, (_) async => [file.path]);
    addTearDown(() => messenger.setMockMethodCallHandler(selector, null));
    await tester.runAsync(() => tester.tap(find.byKey(const Key('feedFile'))));
    for (
      var attempt = 0;
      attempt < 100 && find.text('导入本地配置').evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('导入本地配置'), findsOneWidget);
    await tester.enterText(find.byType(TextBox).last, 'Imported');
    await tester.tap(find.text(labels.netSave));
    await tester.pumpAndSettle();
    final saved = boot.profile!.catalog.last;
    expect(saved.local, isTrue);
    expect(saved.enabled, isFalse);
    expect(saved.label, 'Imported');
    expect(saved.nodes.single['name'], 'West');
    expect(boot.profile!.encode(), isNot(contains('private-name')));
    expect(tester.takeException(), isNull);
  });
}
