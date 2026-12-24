import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/main.dart' show isPlaying;
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/features/network/network_panel.dart';
import 'package:sealplayer2/core/widgets/panel_segments.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_format.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';
import 'package:sealplayer2/core/router/panel_buttons.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'package:sealplayer2/features/home/home_page.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'package:sealplayer2/features/servers/login_page.dart';
import 'package:sealplayer2/features/settings/network_settings.dart';
import 'package:sealplayer2/features/settings/network_setup.dart';
import 'package:sealplayer2/features/startup/startup.dart';
import 'package:sealplayer2/features/trakt/trakt.dart';
import 'package:sealplayer2/player/playback_session.dart';

class _LocalPlayback extends Fake implements PlaybackSession {
  @override
  bool get offline => true;
  @override
  bool finished = false;
  @override
  Object? error;
}

class _Core extends Fake implements CoreProcess {
  _Core(this.number);
  final int number;
  int polls = 0;
  int groupPolls = 0;
  final measured = <String>[];
  final delayValues = <String, int>{};
  final selections = <String, String>{};
  @override
  Future<void> select(String group, String member) async {
    selections[group] = member;
  }

  @override
  Future<int> delay(String name, String url, int timeout) async {
    measured.add(name);
    return delayValues[name] ?? 85;
  }

  @override
  Future<Map<String, String>> groupStatus() async {
    groupPolls++;
    return {...selections};
  }

  @override
  Future<void> disconnectConnections(Map<String, String> changes) async {}

  @override
  Future<({List<NetworkConnection> rows, int up, int down, int memory})>
  connections() async {
    polls++;
    return (
      rows: <NetworkConnection>[],
      up: polls * 7,
      down: polls * 33,
      memory: 2048,
    );
  }

  final exit = Completer<int>();
  @override
  late String authority = '127.0.0.1:${10000 + number}';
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
  _Boot(
    Box<Object?> box,
    Future<String?> Function() read,
    Future<void> Function(String) save, {
    super.isPlaying,
  }) : super(box, read, save, Directory('.'));
  WindowsProxy? windows = (server: '', bypass: '');
  @override
  WindowsProxy? readSystem() => windows;
  final launches = <_Core>[];
  final initialSelections = <String, String>{};
  Completer<void>? starting;
  bool refuse = false;
  int? proxyPort;
  @override
  Uri get probeTarget => proxyPort == null
      ? super.probeTarget
      : Uri.parse('http://fixture.test/check');
  int probes = 0;
  int? latency;
  @override
  Future<int> probeCurrentLatency() async {
    probes++;
    return latency ?? await super.probeCurrentLatency();
  }

  bool missingGeo = false;
  @override
  Future<CoreProcess> launch(NetworkProfile p) async {
    if (starting != null) await starting!.future;
    if (missingGeo && p.ruleMode) throw const FormatException('geo');
    if (refuse) throw StateError('core unavailable');
    final c = _Core(launches.length)..selections.addAll(initialSelections);
    if (proxyPort != null) c.authority = 'seal:fixture@127.0.0.1:$proxyPort';
    launches.add(c);
    return c;
  }
}

void main() {
  late Box<Object?> state;
  String? stored;
  late _Boot boot;
  setUp(() async {
    stored = null;
    state = await Hive.openBox<Object?>('network-boot', bytes: Uint8List(0));
    boot = _Boot(state, () async => stored, (v) async {
      stored = v;
    });
    publishCore(null);
  });
  tearDown(() async {
    await boot.shutdown();
    await state.close();
  });

  test('failed installer launch restores the existing network profile', () async {
    await boot.apply(const NetworkProfile(NetworkMode.direct));
    final previous = stored;
    await expectLater(
      boot.launchUpdate(() async {
        expect(coreReady, isFalse);
        expect(boot.launches.single.alive, isFalse);
        throw const ProcessException('setup.exe', []);
      }),
      throwsA(isA<ProcessException>()),
    );
    expect(boot.phase, BootPhase.ready);
    expect(coreReady, isTrue);
    expect(boot.launches.last.alive, isTrue);
    expect(stored, previous);
  });

  test(
    'playback errors unlock network changes while the player stays open',
    () async {
      boot = _Boot(state, () async => null, (_) async {}, isPlaying: isPlaying);
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      final session = _LocalPlayback();
      PlaybackSession.active = session;
      addTearDown(() => PlaybackSession.active = null);
      expect(boot.isPlaying(), isTrue);
      await expectLater(
        boot.configure(const NetworkProfile(NetworkMode.system)),
        throwsA(isA<SubscriptionFailure>()),
      );
      session.error = const SocketException('offline');
      expect(boot.isPlaying(), isFalse);
      await boot.configure(const NetworkProfile(NetworkMode.system));
      expect(boot.profile!.mode, NetworkMode.system);
    },
  );

  test(
    'latency uses the maintenance route and honors timeout and offline state',
    () async {
      expect(formatBytes(1023), '1023 B');
      expect(formatRate(1536), '1.5 KB/s');
      expect(formatRate(1 << 30), '1.0 GB/s');
      await expectLater(boot.probeCurrentLatency(), throwsStateError);
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => proxy.close(force: true));
      boot.launches.single.authority = 'seal:test@127.0.0.1:${proxy.port}';
      final requests = <HttpRequest>[];
      proxy.listen((request) {
        requests.add(request);
        if (requests.length == 1) {
          request.response.statusCode = 204;
          request.response.close();
        }
      });
      boot.profile = boot.profile!.withSettings(
        probeUrl: 'http://custom.test/ping',
        timeout: 500,
      );
      expect(await boot.probeCurrentLatency(), greaterThanOrEqualTo(0));
      expect(requests.single.uri.path, '/ping');
      expect(
        requests.single.headers.value(HttpHeaders.proxyAuthorizationHeader),
        'Basic bWFpbnRlbmFuY2U6dGVzdA==',
      );
      await expectLater(
        boot.probeCurrentLatency(),
        throwsA(isA<TimeoutException>()),
      );
      expect(requests, hasLength(2));
    },
  );

  Widget networkApp(Widget content, {String language = 'en'}) => ProviderScope(
    overrides: [
      networkBootProvider.overrideWithValue(boot),
      stateBoxProvider.overrideWithValue(state),
    ],
    child: FluentApp(
      locale: Locale(language),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      home: ScaffoldPage(content: content),
    ),
  );

  Widget quickPanel({VoidCallback? manage}) => networkApp(
    Center(
      child: SizedBox(
        width: 308,
        height: 490,
        child: NetworkPanel(onManageFeeds: manage),
      ),
    ),
  );

  Future<_Core> nestedProxy(String selected) async {
    final policy = await readSubscriptionPolicy('''
proxies:
  - {name: West, type: http, server: west.example, port: 8080}
  - {name: East, type: http, server: east.example, port: 8080}
proxy-groups:
  - {name: Main, type: select, proxies: [West, Auto]}
  - {name: Auto, type: url-test, proxies: [West, East]}
rules: ['MATCH,Main']
''', fetch: (_) async => throw StateError('unexpected fetch'));
    const url = 'https://feed.example/nested';
    boot.initialSelections.addAll({
      'Seal proxy': selected,
      'Main': 'Auto',
      'Auto': 'East',
    });
    await boot.apply(
      NetworkProfile(
        NetworkMode.subscription,
        address: url,
        selected: selected,
        nodes: policy.nodes,
        feeds: [
          NetworkFeed(url, policy.nodes, policy: policy, groups: policy.groups),
        ],
      ),
      save: false,
    );
    return boot.launches.single;
  }

  testWidgets(
    'top tooltip, quick panel and settings share the live nested exit',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.reset);
      final core = await nestedProxy('Main');
      await tester.pumpWidget(
        networkApp(
          Row(
            children: [
              Column(
                children: [
                  NetworkButton(onPressed: () {}),
                  const SizedBox(
                    width: 308,
                    height: 490,
                    child: NetworkPanel(),
                  ),
                ],
              ),
              const Expanded(
                child: SingleChildScrollView(child: NetworkSettings()),
              ),
            ],
          ),
          language: 'zh',
        ),
      );
      await tester.pumpAndSettle();
      final settings = find.byType(NetworkSettings);
      final labels = AppLocalizations.of(tester.element(settings));
      Finder inSettings(String text) =>
          find.descendant(of: settings, matching: find.text(text));
      final tooltip = find.descendant(
        of: find.byType(NetworkButton),
        matching: find.byType(Tooltip),
      );
      void expectExit(String exit) {
        final status = '${labels.netProxyShort} · $exit';
        expect(
          tester.widget<Tooltip>(tooltip).message,
          '${labels.netSwitchTitle} · $status',
        );
        expect(find.widgetWithText(NetworkPanel, status), findsOneWidget);
        expect(find.textContaining('Seal proxy'), findsNothing);
      }

      const exit = 'Main → East';
      expectExit(exit);
      expect(inSettings(exit), findsAtLeastNWidgets(2));
      expect(inSettings('${labels.proxyEmbyHint} · $exit'), findsOneWidget);
      expect(inSettings('${labels.proxyOthersHint} · $exit'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('network-1')));
      await tester.pumpAndSettle();
      expect(inSettings(labels.netGlobalProxy(exit)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('network-2')));
      await tester.pumpAndSettle();
      expect(inSettings('${labels.netNodeCount(2)} · $exit'), findsOneWidget);

      final beforeRefresh = core.groupPolls;
      core.selections['Auto'] = 'West';
      await tester.pump(const Duration(seconds: 5));
      expect(core.groupPolls, beforeRefresh + 1);
      await tester.pumpAndSettle();
      expectExit('Main → West');
      expect(
        inSettings('${labels.netNodeCount(2)} · Main → West'),
        findsOneWidget,
      );
      expect(find.textContaining(exit), findsNothing);
      await tester.pumpWidget(const SizedBox());
      final polls = core.groupPolls;
      await tester.pump(const Duration(seconds: 5));
      expect(core.groupPolls, polls);
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'quick panel follows external switches between a node and a group',
    (tester) async {
      await nestedProxy('West');
      await tester.pumpWidget(quickPanel());
      await tester.pumpAndSettle();
      expect(find.text('Proxy · West'), findsOneWidget);
      expect(find.text('All nodes'), findsOneWidget);
      expect(find.text('East'), findsOneWidget);
      expect(find.text('Auto'), findsNothing);

      await boot.choose(boot.profile!.active!, 'Main', '');
      await tester.pumpAndSettle();
      expect(find.text('Proxy · Main → East'), findsOneWidget);
      expect(find.text('Main'), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('East'), findsNothing);
      expect(find.textContaining('Current global proxy'), findsOneWidget);

      await boot.choose(boot.profile!.active!, 'East', '');
      await tester.pumpAndSettle();
      expect(find.text('Proxy · East'), findsOneWidget);
      expect(find.text('All nodes'), findsOneWidget);
      expect(find.text('Auto'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'global latency waits for busy state and refreshes the live leaf',
    (tester) async {
      final core = await nestedProxy('Main');
      boot.busy = true;
      await tester.pumpWidget(quickPanel());
      await tester.pump(const Duration(milliseconds: 150));
      expect(core.measured, isEmpty);
      boot.busy = false;
      boot.notifyListeners();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(core.measured, ['East']);
      final top = find.byKey(const Key('networkLatency'));
      void expectLatency(int ms) {
        expect(
          find.descendant(of: top, matching: find.text('$ms ms')),
          findsOneWidget,
        );
        expect(find.text('Timed out'), findsNothing);
      }

      expectLatency(85);

      core.delayValues['East'] = 34;
      await tester.tap(find.byKey(const Key('networkLatency')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(core.measured, ['East', 'East']);
      expectLatency(34);
      core.delayValues['East'] = 60;
      final group = find.byIcon(FluentIcons.speed_high);
      await tester.ensureVisible(group);
      await tester.tap(group);
      await tester.pumpAndSettle();
      expectLatency(60);
      core.delayValues['East'] = 45;
      await boot.measure(['West', 'East']);
      await tester.pumpAndSettle();
      expectLatency(45);
      core.delayValues['West'] = 21;
      await boot.selectGroup('Main', 'West');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(boot.effectiveLeafNode, 'West');
      await boot.measure(['West']);
      await tester.pumpAndSettle();
      expectLatency(21);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'quick panel caches latency, previews an empty proxy and stops all traffic sampling on close',
    (tester) async {
      boot.latency = 42;
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      final core = boot.launches.single;
      var managed = false;
      await tester.pumpWidget(quickPanel(manage: () => managed = true));
      await tester.pump(const Duration(milliseconds: 149));
      expect(boot.probes, 0);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(boot.probes, 1);
      expect(find.text('42 ms'), findsOneWidget);
      final latency = find.byKey(const Key('networkLatency'));
      await tester.tap(latency);
      await tester.pump();
      expect(boot.probes, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Proxy'));
      await tester.pumpAndSettle();
      expect(find.text('No subscriptions yet.'), findsOneWidget);
      expect(boot.profile!.mode, NetworkMode.direct);
      expect(boot.launches, hasLength(1));
      expect(boot.notice, isEmpty);
      await tester.tap(find.text('Manage subscriptions'));
      expect(managed, isTrue);
      expect(core.polls, greaterThan(1));
      await tester.pumpWidget(const SizedBox());
      final polls = core.polls;
      await tester.pump(const Duration(seconds: 2));
      expect(core.polls, polls);
      expect(boot.monitor.total, isNull);
      await tester.pumpWidget(quickPanel());
      await tester.pumpAndSettle();
      expect(find.text('42 ms'), findsOneWidget);
      expect(boot.probes, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  const inactive = NetworkFeed(
    'https://feed.example/quick',
    [
      {
        'name': 'First',
        'type': 'http',
        'server': 'first.example',
        'port': 8080,
      },
      {
        'name': 'Recent',
        'type': 'http',
        'server': 'recent.example',
        'port': 8080,
      },
    ],
    label: 'Saved list',
    lastNode: 'Recent',
  );

  test(
    'activating a saved subscription selects its last node in one switch',
    () async {
      final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => proxy.close(force: true));
      proxy.listen((request) {
        request.response.statusCode = 204;
        request.response.close();
      });
      await boot.apply(
        const NetworkProfile(NetworkMode.direct, feeds: [inactive]),
      );
      boot.proxyPort = proxy.port;
      await boot.activate(inactive, switchToProxy: true);
      expect(boot.launches, hasLength(2));
      expect(boot.profile!.mode, NetworkMode.subscription);
      expect(boot.profile!.selected, 'Recent');
      expect(NetworkProfile.decode(stored!).active!.url, inactive.url);
    },
  );

  testWidgets(
    'server and Emby overrides can be cleared separately before previewing a saved subscription',
    (tester) async {
      boot.latency = 45;
      await state.put(
        'servers',
        jsonEncode([
          const Server(
            id: 'testing',
            name: 'Cinema',
            username: 'viewer',
            userId: 'user-1',
            routes: [ServerRoute(name: '', url: 'http://library.test')],
            routeOverride: NetworkRoute.direct,
          ).toJson(),
        ]),
      );
      await boot.apply(
        const NetworkProfile(
          NetworkMode.direct,
          emby: NetworkRoute.system,
          feeds: [inactive],
        ),
      );
      await tester.pumpWidget(quickPanel());
      await tester.pumpAndSettle();
      expect(find.textContaining('Cinema'), findsOneWidget);
      await tester.tap(find.widgetWithText(Button, 'Use default').first);
      await tester.pumpAndSettle();
      expect(boot.serverOverrides(NetworkRoute.direct), isEmpty);
      expect(find.textContaining('Emby uses System'), findsOneWidget);
      await tester.tap(find.widgetWithText(Button, 'Use default').first);
      await tester.pumpAndSettle();
      expect(boot.profile!.emby, NetworkRoute.inherit);
      await tester.tap(find.text('Proxy'));
      await tester.pumpAndSettle();
      expect(find.text('Saved list'), findsOneWidget);
      expect(boot.profile!.active, isNull);
      boot.starting = Completer<void>();
      boot.refuse = true;
      await tester.tap(find.text('Enable and switch to proxy'));
      await tester.pump();
      expect(boot.busy, isTrue);
      expect(
        tester.widget<PanelSegments>(find.byType(PanelSegments)).onChanged,
        isNull,
      );
      boot.starting!.complete();
      await tester.pumpAndSettle();
      expect(boot.profile!.mode, NetworkMode.direct);
      expect(boot.profile!.active, isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'quick panel applies system and direct modes, redacts Windows credentials and rolls back on failure',
    (tester) async {
      boot.latency = 30;
      boot.windows = (
        server: 'http://user:password@127.0.0.1:7890',
        bypass: '<local>;*.example.org',
      );
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      await tester.pumpWidget(quickPanel());
      await tester.pumpAndSettle();
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(boot.profile!.mode, NetworkMode.system);
      expect(find.textContaining('127.0.0.1:7890'), findsWidgets);
      expect(find.textContaining('password'), findsNothing);
      expect(find.textContaining('2 rules bypass the proxy.'), findsOneWidget);
      boot.windows = (server: '', bypass: '');
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(boot.systemOff, isTrue);
      boot.windows = null;
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(boot.systemUnavailable, isTrue);
      expect(find.textContaining('Automatic detection'), findsOneWidget);
      await tester.tap(find.text('Direct'));
      await tester.pumpAndSettle();
      expect(boot.profile!.mode, NetworkMode.direct);
      boot.refuse = true;
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      expect(boot.profile!.mode, NetworkMode.direct);
      expect(
        tester.widget<PanelSegments>(find.byType(PanelSegments)).selected,
        0,
      );
      expect(find.byType(InfoBar), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'playback shows new Windows settings separately from the live route',
    (tester) async {
      boot = _Boot(state, () async => null, (_) async {}, isPlaying: () => true)
        ..latency = 40
        ..windows = (server: '127.0.0.1:7890', bypass: '');
      await boot.apply(const NetworkProfile(NetworkMode.system));
      await tester.pumpWidget(quickPanel());
      await tester.pumpAndSettle();
      boot.windows = (server: '  ', bypass: '');
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.text('System proxy · 127.0.0.1:7890'), findsOneWidget);
      expect(find.text('System proxy is off'), findsOneWidget);
      expect(find.textContaining('after playback ends'), findsOneWidget);
      expect(boot.launches, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'playing allows a live group change and node timing but blocks network restarts',
    (tester) async {
      boot = _Boot(
        state,
        () async => null,
        (_) async {},
        isPlaying: () => true,
      );
      final policy = await readSubscriptionPolicy(
        '''
proxies:
  - {name: West, type: http, server: west.example, port: 8080}
  - {name: East, type: http, server: east.example, port: 8080}
proxy-groups:
  - {name: Region, type: select, proxies: [West, East]}
rules: ["MATCH,Region"]''',
        fetch: (_) async => throw StateError('unexpected request'),
      );
      const url = 'https://feed.example/test';
      await boot.apply(
        NetworkProfile(
          NetworkMode.subscription,
          address: url,
          selected: 'Region',
          nodes: policy.nodes,
          feeds: [NetworkFeed(url, policy.nodes, policy: policy)],
        ),
        save: false,
      );
      await tester.pumpWidget(quickPanel());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('East'));
      await tester.tap(find.text('East'));
      await tester.pumpAndSettle();
      expect(boot.launches.single.selections, {'Region': 'East'});
      await tester.tap(find.byIcon(FluentIcons.speed_high));
      await tester.pumpAndSettle();
      expect(boot.delays['East'], 85);
      boot.windows = (server: 'user:password@127.0.0.1:9080', bypass: '');
      final check = find.byTooltip('Check again');
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(find.text('System proxy · 127.0.0.1:9080'), findsOneWidget);
      expect(find.textContaining('password'), findsNothing);
      await tester.tap(find.text('Direct'));
      await tester.pumpAndSettle();
      expect(boot.profile!.mode, NetworkMode.subscription);
      expect(boot.launches, hasLength(1));
      expect(
        find.text('Stop playback before making this change.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  testWidgets(
    'cold start keeps one caption through setup, sign-in and recovery',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 720);
      addTearDown(tester.view.reset);
      await state.put('locale', 'en');
      final cache = await Hive.openBox<Object?>(
        'boot-cache',
        bytes: Uint8List(0),
      );
      addTearDown(cache.close);
      final local = Completer<void>();
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          deviceIdProvider.overrideWithValue('fixture'),
          networkBootProvider.overrideWithValue(boot),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      Rect caption() {
        final buttons = find.byType(WindowChromeButtons);
        expect(buttons, findsOneWidget);
        expect(
          tester
              .widget<WindowChromeScope>(find.byType(WindowChromeScope))
              .active,
          isTrue,
        );
        return tester.getRect(buttons);
      }

      await tester.pumpWidget(
        Startup(
          initialize: () async {
            await local.future;
            unawaited(boot.load());
            return UncontrolledProviderScope(
              container: container,
              child: NetworkGate(boot: boot, child: const SealApp()),
            );
          },
        ),
      );
      await tester.pump();
      final initial = caption();
      expect(find.byType(StartupProgress), findsOneWidget);
      final logo = find.byType(SvgPicture);
      final logoBounds = tester.getRect(logo);
      expect(logoBounds.center, const Offset(960, 360));
      expect(tester.getCenter(find.byType(ProgressRing)).dx, 320);
      local.complete();
      await tester.pumpAndSettle();
      expect(boot.phase, BootPhase.setup);
      expect(caption(), initial);
      expect(tester.getRect(logo), logoBounds);
      final waves = find.byType(RepeatingAnimationBuilder<double>);
      expect(
        tester.widget<RepeatingAnimationBuilder<double>>(waves).paused,
        isTrue,
      );
      final bounds = tester.getRect(waves);
      expect(bounds.left, 640);
      expect(bounds.bottomRight, const Offset(1280, 720));
      expect(tester.getCenter(find.text('Welcome to Seal Player')).dx, 960);
      expect(container.read(routerProvider.exists), isFalse);
      expect(container.read(traktProvider.exists), isFalse);
      final confirm = find.byKey(const Key('confirmNetwork'));
      expect(tester.getRect(confirm).right, lessThan(bounds.left));
      final proxy = find.text('Built-in proxy');
      final initialPosition = tester.getRect(proxy);
      await tester.tap(proxy);
      await tester.pumpAndSettle();
      expect(tester.getRect(proxy), initialPosition);
      expect(find.byType(TextBox), findsOneWidget);
      await tester.tap(find.text('Direct').first);
      await tester.pumpAndSettle();
      boot.starting = Completer<void>();
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(boot.phase, BootPhase.starting);
      expect(caption(), initial);
      expect(tester.getRect(logo), logoBounds);
      expect(tester.getRect(waves), bounds);
      expect(tester.getCenter(find.text('Seal Player')).dx, 960);
      expect(tester.getCenter(find.byType(ProgressRing)).dx, 320);
      expect(tester.getCenter(find.text('Connecting to the network…')).dx, 320);
      expect(container.read(routerProvider.exists), isFalse);
      boot.starting!.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(boot.phase, BootPhase.ready);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(tester.getRect(logo), logoBounds);
      expect(tester.getRect(waves), bounds);
      expect(
        tester.widget<RepeatingAnimationBuilder<double>>(waves).paused,
        isFalse,
      );
      expect(tester.getCenter(find.text('Connect your library')).dx, 960);
      expect(
        tester.getRect(find.byKey(const Key('serverHost'))).right,
        lessThan(bounds.left),
      );
      expect(caption(), initial);
      for (final size in const [
        Size(840, 360),
        Size(1365, 767),
        Size(1280, 720),
      ]) {
        tester.view.physicalSize = size;
        await tester.pump();
        final center = Offset(size.width * .75, size.height / 2);
        expect(tester.getCenter(logo), center);
        final title = tester.getRect(find.text('Connect your library'));
        expect(title.top, greaterThan(tester.getBottomLeft(logo).dy));
        expect(title.bottom, lessThanOrEqualTo(tester.getTopLeft(waves).dy));
      }
      await container
          .read(serversProvider.notifier)
          .put(
            const Server(
              id: 'library:user',
              name: 'Library',
              username: 'user',
              userId: 'user',
              routes: [ServerRoute(name: '', url: 'https://library.test')],
            ),
          );
      await tester.pumpAndSettle();
      expect(find.byType(HomePage), findsOneWidget);
      expect(caption(), initial);
      final home = tester.element(find.byType(HomePage));
      boot.refuse = true;
      boot.launches.single.exit.complete(1);
      await tester.pumpAndSettle();
      expect(boot.phase, BootPhase.failed);
      expect(tester.element(find.byType(HomePage)), same(home));
      expect(() => currentCoreAuthority, throwsStateError);
      expect(caption(), initial);
      boot.refuse = false;
      await boot.retry();
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(HomePage)), same(home));
      expect(caption(), initial);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(boot.shutdown);
    },
  );

  for (final playing in [true, false]) {
    testWidgets(
      'core recovery preserves ${playing ? 'offline playback' : 'a reconnecting download'} through failure and retry',
      (tester) async {
        await boot.apply(const NetworkProfile(NetworkMode.direct));
        final row = OfflineRecord.create(
          root: Directory.current.path,
          serverId: 'a',
          serverName: 'Library',
          item: BaseItem(id: 'x', name: 'Film'),
          source: MediaSourceInfo(id: 's'),
        ).copyWith(status: DownloadStatus.reconnecting);
        if (playing) {
          PlaybackSession.active = _LocalPlayback();
          addTearDown(() => PlaybackSession.active = null);
        }
        boot.latency = 42;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              stateBoxProvider.overrideWithValue(state),
              offlineProvider.overrideWithBuild(
                (_, _) => {if (!playing) row.id: row},
              ),
            ],
            child: NetworkGate(boot: boot, child: quickPanel()),
          ),
        );
        final panel = find.byType(NetworkPanel);
        final original = tester.element(panel);
        boot.starting = Completer<void>();
        boot.refuse = true;
        boot.launches.single.exit.complete(1);
        await tester.pump();
        await tester.pump();
        expect(boot.phase, BootPhase.starting);
        expect(tester.element(panel), same(original));
        boot.starting!.complete();
        await tester.pumpAndSettle();
        expect(boot.phase, BootPhase.failed);
        expect(tester.element(panel), same(original));
        final retry = find.descendant(of: panel, matching: find.text('Retry'));
        expect(retry.hitTestable(), findsOneWidget);
        boot.refuse = false;
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(boot.phase, BootPhase.ready);
        expect(tester.element(panel), same(original));
        expect(retry, findsNothing);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(boot.shutdown);
      },
    );
  }

  test(
    'unreferenced Windows changes leave the direct core and requests alone',
    () async {
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      final owner = boot.launches.single;
      expect(boot.systemOff, isTrue);
      boot.windows = (server: 'proxy.test:8888', bypass: '');
      await boot.refreshSystem();
      expect(boot.systemOff, isFalse);
      expect(boot.systemProxyState, boot.windows);
      boot.windows = null;
      await boot.refreshSystem();
      expect(boot.systemUnavailable, isTrue);
      expect(boot.systemWarning, isFalse);
      expect(boot.launches.single, same(owner));
      expect(owner.alive, isTrue);
      await boot.configure(
        boot.profile!.withSettings(others: NetworkRoute.system),
      );
      expect(boot.systemWarning, isTrue);
      boot.dismissSystemWarning();
      await boot.refreshSystem();
      expect(boot.systemWarning, isFalse);
      expect(boot.launches, hasLength(2));
    },
  );

  test(
    'server-only system routes synchronize on first use and defer changes during playback',
    () async {
      var playing = false;
      boot = _Boot(
        state,
        () async => null,
        (_) async {},
        isPlaying: () => playing,
      );
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      boot.windows = (server: 'proxy.test:8888', bypass: '');
      await boot.refreshSystem();
      await boot.refreshSystem(forServer: true);
      expect(boot.launches, hasLength(2));
      await state.put('servers', '[{"routeOverride":"system"}]');
      await boot.refreshSystem();
      expect(boot.launches, hasLength(2));
      playing = true;
      boot.windows = (server: '', bypass: '');
      await boot.refreshSystem();
      expect(boot.launches, hasLength(2));
      expect(boot.announcement, isEmpty);
      playing = false;
      await boot.refreshSystem();
      await boot.refreshSystem();
      expect(boot.launches, hasLength(3));
      expect(boot.systemOff, isTrue);
      boot.windows = null;
      await boot.refreshSystem();
      expect(boot.systemWarning, isTrue);
      expect(boot.launches, hasLength(4));
    },
  );

  test(
    'resetting the probe uses the default independent of the saved URL',
    () async {
      await boot.apply(
        const NetworkProfile(
          NetworkMode.direct,
          probeUrl: 'https://old.test/probe',
        ),
      );
      expect(boot.probeTarget.toString(), defaultProbe);
    },
  );

  testWidgets(
    'logged-in upgrade and queued history do not construct the business tree before confirmation',
    (tester) async {
      await state.putAll({
        'locale': 'en',
        'servers':
            '[{"id":"s","name":"Library","username":"test","userId":"u","routes":[{"name":"","url":"https://library.test"}]}]',
        'currentServer': 's',
        'proxy.mode': 'manual',
        'proxy.address': 'proxy.test:8888',
        'proxy.emby': false,
        'trakt.queue': '[{"kind":"movies","entry":{}}]',
      });
      final container = ProviderContainer(
        overrides: [stateBoxProvider.overrideWithValue(state)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: NetworkGate(boot: boot, child: const SealApp()),
        ),
      );
      await boot.load();
      await tester.pumpAndSettle();
      expect(find.text('Use the saved manual upstream'), findsOneWidget);
      expect(boot.initial.emby, NetworkRoute.direct);
      expect(container.read(traktProvider.exists), isFalse);
      expect(container.read(routerProvider.exists), isFalse);
      expect(boot.launches, isEmpty);
      expect(() => mpvProxy('https://library.test'), throwsStateError);
      boot.refuse = true;
      await tester.ensureVisible(find.byKey(const Key('confirmNetwork')));
      await tester.tap(find.byKey(const Key('confirmNetwork')));
      await tester.pumpAndSettle();
      expect(boot.phase, BootPhase.failed);
      expect(container.read(traktProvider.exists), isFalse);
      expect(container.read(routerProvider.exists), isFalse);
      expect(state.get('proxy.address'), 'proxy.test:8888');
      expect(stored, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'missing, corrupt and previously confirmed DIRECT are distinct cold starts',
    () async {
      await boot.load();
      expect(boot.phase, BootPhase.setup);
      expect(boot.initial.mode, NetworkMode.direct);
      stored = 'invalid';
      await boot.load();
      expect(boot.issue, 'profile');
      expect(boot.launches, isEmpty);
      stored = const NetworkProfile(NetworkMode.direct).encode();
      await boot.load();
      expect(boot.phase, BootPhase.ready);
      expect(
        mpvProxy('https://library.test'),
        'http://${boot.launches.single.authority}',
      );
    },
  );
  test(
    'successful migration keeps servers, queued writes and sign-in state; two crashes stop offline',
    () async {
      await state.putAll({
        'proxy.mode': 'manual',
        'proxy.address': 'proxy.test:8888',
        'proxy.others': false,
        'servers': '[]',
        'trakt.queue': '[]',
        'currentServer': 'local',
      });
      await boot.load();
      await boot.apply(boot.initial);
      final saved = NetworkProfile.decode(stored!);
      expect(
        (saved.mode, saved.address, saved.others),
        (
          NetworkMode.subscription,
          'local:manual-upstream',
          NetworkRoute.direct,
        ),
      );
      expect(saved.active!.local, isTrue);
      expect(saved.nodes.single['server'], 'proxy.test');
      expect(saved.nodes.single['port'], 8888);
      expect(boot.profile!.mode, NetworkMode.subscription);
      expect(state.containsKey('proxy.address'), isFalse);
      expect(state.get('currentServer'), 'local');
      expect(state.get('trakt.queue'), '[]');
      boot.launches.single.exit.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(boot.phase, BootPhase.ready);
      expect(boot.launches.length, 2);
      boot.launches.last.exit.complete(1);
      await Future<void>.delayed(Duration.zero);
      expect(boot.phase, BootPhase.failed);
      expect(boot.launches.length, 2);
      expect(() => mpvProxy('https://library.test'), throwsStateError);
    },
  );
  test(
    'manual upstream migration keeps empty credentials and can recover without losing feeds',
    () async {
      const feed = NetworkFeed('https://feed.example/list', [
        {'name': 'Test', 'type': 'http', 'server': 'localhost', 'port': 8080},
      ]);
      String legacy(String address) => NetworkProfile(
        NetworkMode.manual,
        address: address,
        feeds: const [feed],
      ).encode();
      stored = legacy('https://user:@proxy.example:443');
      await boot.load();
      expect(boot.phase, BootPhase.ready);
      expect(boot.profile!.active!.local, isTrue);
      expect(boot.profile!.active!.nodes.single, containsPair('tls', true));
      expect(boot.profile!.active!.nodes.single['username'], 'user');
      expect(boot.profile!.catalog.first.url, feed.url);
      stored = legacy('http://user:%20abc@proxy.example:8080');
      await boot.load();
      expect(boot.phase, BootPhase.failed);
      await boot.edit();
      expect(boot.initial.mode, NetworkMode.manual);
      expect(boot.initial.catalog.single.url, feed.url);
      await boot.apply(
        boot.initial.withSettings(address: 'proxy.example:8080'),
      );
      expect(boot.phase, BootPhase.ready);
      final saved = NetworkProfile.decode(stored!);
      expect(saved.catalog.first.url, feed.url);
      expect(saved.active!.local, isTrue);
    },
  );

  testWidgets(
    'a failed active profile can be deactivated without deleting the catalog',
    (tester) async {
      await state.put('locale', 'en');
      stored = const NetworkProfile(
        NetworkMode.direct,
        address: 'https://feed.example/list',
        selected: 'Test',
        nodes: [
          {'name': 'Test', 'type': 'http', 'server': 'localhost', 'port': 8080},
        ],
      ).encode();
      boot.refuse = true;
      await boot.load();
      expect(boot.phase, BootPhase.failed);
      await boot.edit();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [stateBoxProvider.overrideWithValue(state)],
          child: NetworkGate(boot: boot, child: const SizedBox()),
        ),
      );
      await tester.pumpAndSettle();
      final checkbox = find.byKey(const Key('deactivateNetworkFeed'));
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      boot.refuse = false;
      final confirm = find.byKey(const Key('confirmNetwork'));
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(boot.phase, BootPhase.ready);
      final saved = NetworkProfile.decode(stored!);
      expect(saved.active, isNull);
      expect(saved.catalog.single.lastNode, 'Test');
      await tester.runAsync(boot.shutdown);
    },
  );

  test(
    'shutdown during save does not publish, and waits for the write',
    () async {
      final write = Completer<void>(), started = Completer<void>();
      boot = _Boot(state, () async => null, (_) {
        started.complete();
        return write.future;
      });
      final apply = boot.apply(const NetworkProfile(NetworkMode.direct));
      await started.future;
      bool done = false;
      final stop = boot.shutdown().then((_) => done = true);
      await Future<void>.delayed(Duration.zero);
      expect(done, isFalse);
      write.complete();
      await Future.wait([apply, stop]);
      expect(boot.phase, isNot(BootPhase.ready));
      expect(boot.launches.single.alive, isFalse);
    },
  );

  testWidgets('failed setup keeps the attempted feed, selection and routes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1080, 480);
    addTearDown(tester.view.reset);
    await state.put('locale', 'en');
    await boot.load();
    const nodes = [
      {'name': 'West', 'type': 'http', 'server': 'localhost', 'port': 8080},
      {'name': 'East', 'type': 'http', 'server': 'localhost', 'port': 8081},
    ];
    const url = 'https://feed.example/list';
    const feed = NetworkFeed(
      url,
      nodes,
      groups: {
        'Region': ['West', 'East'],
      },
    );
    const draft = NetworkProfile(
      NetworkMode.subscription,
      address: url,
      nodes: nodes,
      selected: 'East',
      group: 'Region',
      feeds: [feed],
      emby: NetworkRoute.direct,
      others: NetworkRoute.system,
    );
    boot.refuse = true;
    boot.setupVia = NetworkMode.system;
    await boot.apply(draft);
    await boot.retry();
    expect(boot.phase, BootPhase.failed);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(state)],
        child: NetworkGate(boot: boot, child: const SealApp()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change connection'));
    await tester.pumpAndSettle();
    expect(boot.initial, same(draft));
    expect(boot.profile, isNull);
    expect(stored, isNull);
    expect(tester.widget<TextBox>(find.byType(TextBox)).controller!.text, url);
    expect(
      tester
          .widget<GlassCombo<NetworkMode>>(find.byType(GlassCombo<NetworkMode>))
          .value,
      NetworkMode.system,
    );
    expect(
      tester
          .widgetList<GlassCombo<String>>(find.byType(GlassCombo<String>))
          .map((combo) => combo.value),
      ['Region', 'East'],
    );
    expect(
      tester
          .widgetList<GlassCombo<NetworkRoute>>(
            find.byType(GlassCombo<NetworkRoute>),
          )
          .map((combo) => combo.value),
      [NetworkRoute.direct, NetworkRoute.system],
    );
    final confirm = find.byKey(const Key('confirmNetwork'));
    expect(confirm.hitTestable(), findsOneWidget);
    final initial = tester.getRect(confirm);
    await tester.ensureVisible(find.byType(GlassCombo<String>).last);
    await tester.pumpAndSettle();
    expect(tester.getRect(confirm), initial);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(boot.phase, BootPhase.failed);
    await boot.edit();
    expect(boot.initial.selected, 'East');
    expect(boot.initial.active?.groups, feed.groups);
    await tester.pumpWidget(const SizedBox());
  });

  test('a save error keeps the draft only until the next load', () async {
    const original = NetworkProfile(NetworkMode.direct);
    const draft = NetworkProfile(NetworkMode.system);
    boot = _Boot(
      state,
      () async => original.encode(),
      (_) async => throw StateError('disk'),
    );
    await boot.load();
    await boot.apply(draft);
    expect(boot.issue, 'save');
    await boot.edit();
    expect(boot.initial, same(draft));
    expect(boot.profile?.mode, original.mode);
    await boot.load();
    expect(boot.phase, BootPhase.ready);
    expect(boot.initial.mode, original.mode);
    expect(boot.setupVia, NetworkMode.direct);
  });

  testWidgets('Geo recovery can disable only the rule mode from the gate', (
    tester,
  ) async {
    await state.put('locale', 'en');
    final policy = await readSubscriptionPolicy(
      'proxies: [{name: West, type: http, server: west.example, port: 8080}]\nrules: ["GEOIP,CN,West", "MATCH,DIRECT"]',
      fetch: (_) async => throw StateError('unexpected request'),
    );
    const url = 'https://feed.example/rules';
    stored = NetworkProfile(
      NetworkMode.direct,
      address: url,
      selected: 'West',
      nodes: policy.nodes,
      feeds: [NetworkFeed(url, policy.nodes, policy: policy, useRules: true)],
    ).encode();
    boot.missingGeo = true;
    await boot.load();
    expect(boot.issue, 'geo');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(state)],
        child: NetworkGate(boot: boot, child: const SizedBox()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('temporarily disable rules'), findsOneWidget);
    await tester.tap(find.text('Change connection'));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('confirmNetwork'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(boot.phase, BootPhase.ready);
    final saved = NetworkProfile.decode(stored!);
    expect(saved.ruleMode, isFalse);
    expect(saved.selected, 'West');
    expect(saved.active?.url, url);
    expect(saved.active?.policy?.rules, isNotEmpty);
    await tester.runAsync(boot.shutdown);
  });

  testWidgets('setup distinguishes disabled and unavailable system proxy', (
    tester,
  ) async {
    await state.put('locale', 'en');
    await boot.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [stateBoxProvider.overrideWithValue(state)],
        child: NetworkGate(boot: boot, child: const SizedBox()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InfoBar), findsNothing);
    await tester.tap(find.text('Follow system proxy'));
    await tester.pumpAndSettle();
    expect(find.text('System proxy off · direct'), findsOneWidget);
    expect(
      tester.widget<InfoBar>(find.byType(InfoBar)).severity,
      InfoBarSeverity.info,
    );
    boot.windows = null;
    await tester.tap(find.text('Direct'));
    await tester.pumpAndSettle();
    expect(find.byType(InfoBar), findsNothing);
    await tester.tap(find.text('Follow default').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow system proxy').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Only requests that follow the system proxy'),
      findsOneWidget,
    );
    expect(
      tester.widget<InfoBar>(find.byType(InfoBar)).severity,
      InfoBarSeverity.warning,
    );
    expect(find.text('System proxy off · direct'), findsNothing);
    final confirm = find.byKey(const Key('confirmNetwork'));
    expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
  });
}
