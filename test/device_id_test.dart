import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/storage/device_id.dart';
import 'package:sealplayer2/features/backup/backup.dart';

void main() {
  const uuid = '12345678-90AB-CDef-0123-456789ABCDEF';
  const digest =
      '78ccb806899e23f49456f76c26efbeda6bf0b0758491daaf00ad4672ec749f0d';
  const fallback = '0123456789abcdef0123456789abcdef';
  late Box<Object?> state;

  setUp(() async {
    state = await Hive.openBox<Object?>('device', bytes: Uint8List(0));
  });
  tearDown(() => state.close());

  test('keeps the existing UUID digest and caches only that digest', () async {
    var reads = 0;
    Future<String> read() async {
      reads++;
      return uuid;
    }

    expect(await deviceIdFor(state, readHardwareId: read), digest);
    expect(await deviceIdFor(state, readHardwareId: read), digest);
    expect(reads, 1);
    expect(state.toMap(), {'deviceId': digest});
    final settings = collectBackup(state, const {})['settings'];
    expect(settings, isNot(contains('deviceId')));
  });

  test('keeps the legacy fallback until the hardware is available', () async {
    await state.put('deviceId', fallback);
    final id = await deviceIdFor(
      state,
      readHardwareId: () async => throw StateError('Unavailable'),
    );
    expect(id, fallback);
    expect(await deviceIdFor(state, readHardwareId: () async => uuid), digest);
    expect(state.get('deviceId'), digest);
  });

  test('a late hardware result cannot change the active identity', () async {
    final pending = Completer<String>();
    final id = await deviceIdFor(
      state,
      readHardwareId: () => pending.future,
      timeout: Duration.zero,
    );
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    pending.complete(uuid);
    await Future<void>.delayed(Duration.zero);
    expect(state.get('deviceId'), id);
    expect(await deviceIdFor(state, readHardwareId: () async => ''), id);
  });

  test('invalid cached IDs and empty values generate a new fallback', () async {
    await state.put('deviceId', 'x' * 64);
    final id = await deviceIdFor(state, readHardwareId: () async => '  ');
    expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(state.get('deviceId'), id);
  });

  test('a cache write failure keeps the hardware identity', () async {
    final id = await deviceIdFor(
      state,
      readHardwareId: () async {
        await state.close();
        return uuid;
      },
    );
    expect(id, digest);
  });
}
