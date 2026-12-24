import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/cached.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/backup/backup.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';

void main() {
  test('long multi-byte cache keys hash safely and reopen cleanly', () async {
    final dir = await Directory.systemTemp.createTemp('seal_cache_key_');
    addTearDown(() async {
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    final storage = await openStorage(dir.path);
    final longTag = List.filled(100, '中').join();
    final key = 'server-1|grid|tag=$longTag';
    expect(utf8.encode(key).length, greaterThan(255));
    expect(utf8.encode(cacheStorageKey(key)).length, lessThanOrEqualTo(200));

    final item = BaseItem.fromJson(const {'Id': 'm1', 'Name': 'Movie 1'});
    await cacheItemList(storage.cache, key, [item]);
    await storage.cache.flush();
    await Hive.close();

    final reopened = await openStorage(dir.path);
    final read = readItemList(reopened.cache, key, 7);
    expect(read, isNotNull);
    expect(read!.single.id, 'm1');
  });

  test('openStorage rebuilds a corrupted cache box without touching state', () async {
    final dir = await Directory.systemTemp.createTemp('seal_cache_corrupt_');
    addTearDown(() async {
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    final first = await openStorage(dir.path);
    await first.state.put('keep', 'yes');
    await first.state.flush();
    final cachePath = first.cache.path!;
    await Hive.close();

    File(cachePath).writeAsBytesSync(List<int>.filled(64, 0xFF));
    final recovered = await openStorage(dir.path);
    expect(recovered.state.get('keep'), 'yes');
    expect(recovered.cache.isEmpty, isTrue);
  });

  test('decodeBackup rejects invalid version and malformed top-level fields', () {
    Uint8List pack(Map<String, Object?> data) => encodeBackup(data);
    final base = <String, Object?>{
      'format': 'sealplayer-backup',
      'version': 1,
      'servers': <Object?>[],
    };

    expect(
      () => decodeBackup(pack({...base, 'version': 0})),
      throwsA(isA<BackupException>().having((e) => e.error, 'error', BackupError.invalid)),
    );
    expect(
      () => decodeBackup(pack({...base, 'currentServer': 123})),
      throwsA(isA<BackupException>().having((e) => e.error, 'error', BackupError.invalid)),
    );
    expect(
      () => decodeBackup(pack({...base, 'tokens': 'bad'})),
      throwsA(isA<BackupException>().having((e) => e.error, 'error', BackupError.invalid)),
    );
    expect(
      () => decodeBackup(pack({...base, 'tokens': {'a': 1}})),
      throwsA(isA<BackupException>().having((e) => e.error, 'error', BackupError.invalid)),
    );
    expect(
      () => decodeBackup(pack({...base, 'settings': 'bad'})),
      throwsA(isA<BackupException>().having((e) => e.error, 'error', BackupError.invalid)),
    );
  });

  test('OfflineRecord preserves isPrivate and ProviderIds in Hive index JSON', () {
    final record = OfflineRecord.create(
      root: r'C:\Downloads',
      serverId: 'srv1',
      serverName: 'PrivateSrv',
      item: BaseItem.fromJson(const {
        'Id': 'ep1',
        'Name': 'Episode 1',
        'Type': 'Episode',
        'ProviderIds': {'Tmdb': '12345', 'Imdb': 'tt1234567'},
      }),
      source: MediaSourceInfo.fromJson(const {'Id': 'src1', 'Container': 'mkv'}),
      isPrivate: true,
    );

    final indexJson = jsonEncode(record.toJson(index: true));
    final decoded = OfflineRecord.decode(indexJson);
    expect(decoded.isPrivate, isTrue);
    expect(decoded.item.providerIds['Tmdb'], '12345');
    expect(decoded.item.providerIds['Imdb'], 'tt1234567');
  });
}
