import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';

class _Core extends Fake implements CoreProcess {
  final exit = Completer<int>();
  final choices = {'A': 'B', 'B': 'East', 'Seal proxy': 'West'};
  final puts = <(String, String)>[];
  final disconnects = <Map<String, String>>[];
  Completer<Map<String, String>>? pending;
  int reads = 0;
  bool failNextGlobal = false;

  final measured = <String>[];
  final probes = <String, Completer<int>>{};
  @override
  Future<int> delay(String name, String url, int timeout) async {
    measured.add(name);
    return await probes[name]?.future ?? 32;
  }

  @override
  String authority = '127.0.0.1:11101';
  @override
  bool get alive => !exit.isCompleted;
  @override
  Future<int> get exited => exit.future;
  @override
  Future<void> stop() async {
    if (alive) exit.complete(0);
  }

  @override
  Future<Map<String, String>> groupStatus() async {
    reads++;
    final read = pending;
    pending = null;
    return read == null ? {...choices} : read.future;
  }

  @override
  Future<void> select(String group, String member) async {
    puts.add((group, member));
    choices[group] = member;
    if (group == 'Seal proxy' && failNextGlobal) {
      failNextGlobal = false;
      throw StateError('lost response');
    }
  }

  @override
  Future<void> disconnectConnections(Map<String, String> changes) async {
    disconnects.add(changes);
  }
}

class _Boot extends NetworkBoot {
  _Boot(Box<Object?> box, Future<void> Function(String) save)
    : super(box, () async => null, save, Directory('.'));
  late _Core core;
  WindowsProxy? windows = (server: '', bypass: '');
  int launches = 0;
  int? port;
  @override
  WindowsProxy? readSystem() => windows;
  @override
  Future<CoreProcess> launch(NetworkProfile p) async {
    launches++;
    core = _Core();
    if (port != null) core.authority = 'seal:fixture@127.0.0.1:$port';
    return core;
  }
}

void main() {
  late _Boot boot;
  late NetworkFeed feed;
  late NetworkProfile profile;
  late String saved;
  setUp(() async {
    final box = await Hive.openBox<Object?>('group-state', bytes: Uint8List(0));
    boot = _Boot(box, (value) async => saved = value);
    final policy = await readSubscriptionPolicy('''
proxies:
  - {name: West, type: http, server: west.example}
  - {name: East, type: http, server: east.example}
proxy-groups:
  - {name: B, type: url-test, proxies: [West, East]}
  - {name: A, type: select, proxies: [B, West, East]}
  - {name: Parent, type: select, proxies: [A, East]}
  - {name: Root, type: select, proxies: [Parent, West]}
rules: ['MATCH,A']
''', fetch: (_) async => throw StateError('unexpected download'));
    feed = NetworkFeed(
      'https://example.test/feed',
      policy.nodes,
      policy: policy,
      groups: policy.groups,
    );
    profile = NetworkProfile(
      NetworkMode.direct,
      address: feed.url,
      nodes: feed.nodes,
      feeds: [feed],
      selected: 'West',
    );
    await boot.apply(profile);
  });
  tearDown(() async {
    await boot.shutdown();
    await boot.box.close();
  });

  testWidgets(
    'activation resolves nested automatic groups, handles cycles and remembers a valid exit',
    (tester) async {
      await boot.activate(feed);
      expect(boot.profile!.selected, 'A');
      expect(boot.resolveExitChain(), ['A', 'B', 'East']);
      expect(boot.exitLabel, 'A → East');
      expect(boot.effectiveLeafNode, 'East');
      boot.core.choices['B'] = 'A';
      final release = boot.observeGroups();
      await tester.pump();
      expect(boot.resolveExitChain(), ['A', 'B']);
      expect(boot.effectiveLeafNode, isNull);
      release();
      await boot.activate(feed.edit(lastNode: 'East'));
      expect(boot.resolveExitChain(), ['East']);
      await boot.activate(feed.edit(lastNode: 'gone'));
      expect(boot.profile!.selected, 'A');
    },
  );

  testWidgets(
    'a poll cannot undo a selection or swallow its refresh, even during measurement',
    (tester) async {
      final core = boot.core;
      final stale = core.pending = Completer<Map<String, String>>();
      final stop = boot.observeGroups(), alsoStop = boot.observeGroups();
      final reads = core.reads;
      final writes = <String?>[];
      boot.addListener(() => writes.add(boot.liveGroups['A']));
      await boot.selectGroup('A', 'East');
      expect(core.puts, [('A', 'East'), ('Seal proxy', 'A')]);
      expect(core.disconnects, [
        {'A': 'East', 'Seal proxy': 'A'},
      ]);
      expect(boot.effectiveLeafNode, 'East');
      expect(core.reads, reads);
      stale.complete({'A': 'West'});
      await tester.pump();
      expect(writes, isNot(contains('West')));
      expect(core.reads, reads + 1);
      stop();
      final pendingDelay = core.probes['East'] = Completer<int>();
      final measurement = boot.measure(['East']);
      expect(boot.measuring, ['East']);
      core.choices['B'] = 'West';
      await tester.pump(const Duration(seconds: 5));
      expect(boot.liveGroups['B'], 'West');
      final last = core.pending = Completer<Map<String, String>>();
      await tester.pump(const Duration(seconds: 5));
      alsoStop();
      await boot.edit();
      await measurement;
      expect(boot.measuring, isEmpty);
      pendingDelay.complete(77);
      last.complete({'A': 'East'});
      await tester.pump(const Duration(seconds: 6));
      expect(core.reads, reads + 3);
      expect(boot.liveGroups, isEmpty);
      expect(boot.delays, isEmpty);
      expect(writes.last, isNull);
    },
  );

  test(
    'overlapping batches coalesce and stale group probes cannot repopulate delays',
    () async {
      await boot.configure(profile.withSettings(parallelism: 1));
      final core = boot.core;
      final west = core.probes['West'] = Completer<int>();
      final all = boot.measure(['West', 'East']);
      final top = boot.measure(['West']);
      final extra = boot.measure(['East', 'B']);
      expect(core.measured, ['West']);
      expect(boot.measuring, ['West', 'East', 'B']);
      west.completeError(StateError('probe error'));
      await Future.wait([all, top, extra]);
      expect(core.measured, ['West', 'East', 'B']);
      expect(boot.measuring, isEmpty);
      expect(boot.delays, {'West': -1, 'East': 32, 'B': 32});
      boot.delays.addAll({'A': 1, 'Root': 2, 'Parent': 3});
      final old = core.probes['A'] = Completer<int>();
      final inFlight = boot.measure(['A']);
      await boot.selectGroup('A', 'East');
      old.complete(99);
      await inFlight;
      await Future<void>.delayed(Duration.zero);
      expect(boot.delays, {'East': 32, 'B': 32});
      await boot.choose(feed, 'East', '');
      expect(boot.delays, {'B': 32});
    },
  );

  test(
    'route identity uses selection values, split routes and the live leaf',
    () async {
      final chosen = feed.edit(selections: {'A': 'B', 'Parent': 'A'});
      await boot.configure(
        profile.withSettings(feeds: [chosen], selected: 'A'),
      );
      final first = boot.checkRoute;
      await boot.configure(
        profile.withSettings(
          feeds: [
            feed.edit(selections: {'Parent': 'A', 'A': 'B'}),
          ],
          selected: 'A',
        ),
      );
      expect(boot.checkRoute, first);
      await Future<void>.delayed(Duration.zero);
      boot.core.choices['B'] = 'West';
      final stop = boot.observeGroups();
      await Future<void>.delayed(Duration.zero);
      stop();
      expect(boot.checkRoute, isNot(first));
      final route = boot.checkRoute;
      final previous = boot.profile!;
      boot.profile = previous.withSettings(emby: NetworkRoute.direct);
      expect(boot.checkRoute, isNot(route));
      boot.profile = previous.withSettings(others: NetworkRoute.direct);
      expect(boot.checkRoute, isNot(route));
    },
  );

  test(
    'saving an inherited route refreshes Windows and updates warnings for server overrides',
    () async {
      final root = ProviderContainer(
        overrides: [
          networkBootProvider.overrideWithValue(boot),
          stateBoxProvider.overrideWithValue(boot.box),
        ],
      );
      addTearDown(root.dispose);
      const server = Server(
        id: 'home',
        name: 'Home',
        username: 'alex',
        userId: 'user',
        routeOverride: NetworkRoute.direct,
        routes: [ServerRoute(name: 'A', url: 'http://one.test')],
      );
      final store = root.read(serversProvider.notifier);
      await store.put(server);
      await boot.configure(profile.withSettings(emby: NetworkRoute.system));
      boot.windows = (server: 'proxy.test:8080', bypass: '');
      final inherited = server.copyWith(routeOverride: NetworkRoute.inherit);
      await store.saveSettings(server, inherited);
      expect(boot.appliedSystemProxy, boot.windows);
      boot.windows = null;
      await boot.configure(profile);
      expect(boot.systemWarning, isFalse);
      final warnings = <bool>[];
      boot.addListener(() => warnings.add(boot.systemWarning));
      final system = server.copyWith(routeOverride: NetworkRoute.system);
      await store.saveSettings(inherited, system);
      expect(warnings.last, isTrue);
      boot.dismissSystemWarning();
      await store.saveSettings(system, server);
      await store.saveSettings(server, system);
      expect(warnings.last, isTrue);
    },
  );

  test('concurrent server probes share one Windows proxy refresh', () async {
    final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => proxy.close(force: true));
    final requests = <HttpRequest>[];
    proxy.listen((r) async {
      requests.add(r);
      r.response.headers.contentType = ContentType.json;
      r.response.write('{}');
      await r.response.close();
    });
    boot.port = proxy.port;
    boot.windows = (server: 'proxy.test:8080', bypass: '');
    final root = ProviderContainer(
      overrides: [
        networkBootProvider.overrideWithValue(boot),
        stateBoxProvider.overrideWithValue(boot.box),
        deviceIdProvider.overrideWithValue('fixture'),
      ],
    );
    addTearDown(root.dispose);
    const server = Server(
      id: 'home',
      name: 'Home',
      username: 'alex',
      userId: 'user',
      routeOverride: NetworkRoute.system,
      routes: [
        ServerRoute(name: 'A', url: 'http://one.test'),
        ServerRoute(name: 'B', url: 'http://two.test'),
        ServerRoute(name: 'C', url: 'http://three.test'),
      ],
    );
    final store = root.read(serversProvider.notifier);
    final result = await Future.wait(
      server.routes.map((route) => store.probeRoute(server, route)),
    );
    expect(result, everyElement(isNonNegative));
    expect(requests, hasLength(3));
    expect(boot.launches, 2);
    expect(boot.appliedSystemProxy, boot.windows);
    expect(boot.notice, isEmpty);
    expect(boot.busy, isFalse);
  });

  test(
    'a failed second selection restores both controller groups and disk',
    () async {
      final events = <NetworkProfile>[];
      final changes = routeChanges.listen(events.add);
      addTearDown(changes.cancel);
      boot.core.failNextGlobal = true;
      await expectLater(boot.selectGroup('A', 'East'), throwsStateError);
      expect(boot.core.choices, {'A': 'B', 'B': 'East', 'Seal proxy': 'West'});
      expect(boot.profile, same(profile));
      expect(saved, profile.encode());
      expect(boot.core.disconnects, isEmpty);
      expect(events, isEmpty);
    },
  );

  test(
    'rule selections leave the default exit intact and only broadcast real changes',
    () async {
      await boot.configure(profile.withSettings(ruleMode: true));
      final events = <NetworkProfile>[];
      final changes = routeChanges.listen(events.add);
      addTearDown(changes.cancel);
      await boot.selectGroup('A', 'East');
      await boot.selectGroup('A', 'East');
      expect(boot.core.puts, [('A', 'East')]);
      expect(events.single.selected, 'West');
      expect(boot.core.disconnects, [
        {'A': 'East'},
      ]);
    },
  );
}
