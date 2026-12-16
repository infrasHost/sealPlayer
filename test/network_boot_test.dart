import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/settings/network_setup.dart';
import 'package:sealplayer2/features/trakt/trakt.dart';

class _Core extends Fake implements CoreProcess {
  _Core(this.number);
  final int number;
  final exit = Completer<int>();
  @override
  String get authority => '127.0.0.1:${10000 + number}';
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
  bool refuse = false;
  @override
  Future<CoreProcess> launch(NetworkProfile p) async {
    if (refuse) throw StateError('core unavailable');
    final c = _Core(launches.length);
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

  test(
    'unreferenced Windows changes leave the direct core and requests alone',
    () async {
      await boot.apply(const NetworkProfile(NetworkMode.direct));
      final owner = boot.launches.single;
      expect(boot.systemOff, isTrue);
      boot.windows = (server: 'proxy.test:8888', bypass: '');
      await boot.refreshSystem();
      expect(boot.systemOff, isFalse);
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
