import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/storage/network_snapshot.dart';

void main() {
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
}
