import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/storage/network_snapshot.dart';
import 'package:sealplayer2/main.dart' show readStartupProfile;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late NetworkSnapshot snapshot;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('network_snapshot_');
    snapshot = NetworkSnapshot(dir);
  });
  tearDown(() => dir.delete(recursive: true));

  List<File> slots() =>
      dir
          .listSync()
          .whereType<File>()
          .where((f) => !f.path.endsWith('.tmp'))
          .toList()
        ..sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));

  test('round trips encrypted data without a temporary left behind', () async {
    const marker = 'subscription-marker-1234';
    await snapshot.write(marker);

    expect(await snapshot.read(), marker);
    final raw = slots().single.readAsBytesSync();
    expect(latin1.decode(raw), isNot(contains(marker)));
    expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty);
  });

  test('falls back to the older slot when the newest is damaged', () async {
    await snapshot.write('first');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await snapshot.write('second');
    expect(await snapshot.read(), 'second');

    final files = slots();
    expect(files, hasLength(2));
    files.last.writeAsBytesSync([1, 2, 3]);
    expect(await snapshot.read(), 'first');

    // The damaged slot takes the next write, keeping the good slot intact.
    await snapshot.write('third');
    expect(await snapshot.read(), 'third');
  });

  test('throws when every existing slot is damaged', () async {
    await snapshot.write('first');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await snapshot.write('second');
    for (final file in slots()) {
      file.writeAsBytesSync([1, 2, 3]);
    }

    await expectLater(snapshot.read(), throwsA(isA<FileSystemException>()));
  });

  test('returns null without slots and after clear', () async {
    expect(await snapshot.read(), isNull);
    await snapshot.write('value');
    await snapshot.clear();
    expect(await snapshot.read(), isNull);
    expect(dir.listSync(), isEmpty);
  });

  test(
    'legacy migration never overwrites a newer snapshot or replays after reset',
    () async {
      final state = await Hive.openBox<Object?>(
        'migration',
        bytes: Uint8List(0),
      );
      addTearDown(state.close);
      final legacy = const NetworkProfile(NetworkMode.direct).encode();
      final current = const NetworkProfile(NetworkMode.system).encode();
      const storage = FlutterSecureStorage();
      FlutterSecureStorage.setMockInitialValues({
        profileStorageKey: legacy,
        'other': 'keep',
      });
      await expectLater(
        readStartupProfile(snapshot, state, 'invalid'),
        throwsFormatException,
      );
      expect(await snapshot.read(), isNull);
      expect(await storage.read(key: profileStorageKey), legacy);
      expect(await readStartupProfile(snapshot, state, legacy), legacy);
      expect(await storage.readAll(), {'other': 'keep'});
      expect(await snapshot.read(), legacy);
      await snapshot.write(current);
      expect(await readStartupProfile(snapshot, state, legacy), current);
      await snapshot.clear();
      expect(await readStartupProfile(snapshot, state, legacy), isNull);
    },
  );
}
