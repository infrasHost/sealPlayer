import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';

class _Core extends Fake implements CoreProcess {
  final exit = Completer<int>();
  final choices = {'A': 'B', 'B': 'East', 'Seal proxy': 'West'};
  final puts = <(String, String)>[];
  final disconnects = <Map<String, String>>[];
  Completer<Map<String, String>>? pending;
  int reads = 0;
  bool failNextGlobal = false;

  @override
  String get authority => '127.0.0.1:11101';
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
  @override
  Future<CoreProcess> launch(NetworkProfile p) async => core = _Core();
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
      boot.measuring.add('East');
      core.choices['B'] = 'West';
      await tester.pump(const Duration(seconds: 5));
      expect(boot.liveGroups['B'], 'West');
      final last = core.pending = Completer<Map<String, String>>();
      await tester.pump(const Duration(seconds: 5));
      alsoStop();
      await boot.edit();
      last.complete({'A': 'East'});
      await tester.pump(const Duration(seconds: 6));
      expect(core.reads, reads + 3);
      expect(boot.liveGroups, isEmpty);
      expect(writes.last, isNull);
    },
  );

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
