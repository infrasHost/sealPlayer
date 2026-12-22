import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/storage/watch_history.dart';
import 'package:sealplayer2/features/backup/backup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Box<Object?> state;
  var boxNumber = 0;

  setUp(() async => state = await Hive.openBox<Object?>('backup_proxy_${boxNumber++}', bytes: Uint8List(0)));
  tearDown(() async => state.close());

  const storage = FlutterSecureStorage();

  test('failed backup commit rolls back restored settings and secrets', () async {
    const oldServers = '[{"id":"old"}]';
    final history = '${watchHistoryPrefix('old')}movie';
    await state.putAll({
      'locale': 'zh',
      'servers': oldServers,
      history: 'local history',
      'currentServer': 'old',
      'deviceId': 'this-machine',
    });
    FlutterSecureStorage.setMockInitialValues({
      'token.old': 'old-token',
      'secret.old': 'old-secret',
      'mihomo.profile.v1': 'old-profile',
      'unrelated': 'kept',
    });
    await expectLater(
      restoreBackup({
        'format': 'sealplayer2-backup',
        'servers': <Object?>[],
        'settings': {'locale': 'en'},
        'tokens': <String, String>{},
        'secrets': {'new': 'new-secret'},
      }, state, storage, commit: () async {
        await state.put('duringRestore', true);
        throw StateError('snapshot commit');
      }),
      throwsA(isA<StateError>()),
    );
    expect(state.get('locale'), 'zh');
    expect(state.get('servers'), oldServers);
    expect(state.get(history), 'local history');
    expect(state.get('currentServer'), 'old');
    expect(state.get('deviceId'), 'this-machine');
    expect(state.get('duringRestore'), isTrue);
    expect(await storage.readAll(), {
      'token.old': 'old-token',
      'secret.old': 'old-secret',
      'mihomo.profile.v1': 'old-profile',
      'unrelated': 'kept',
    });
  });

  test('history stays local and only removed accounts lose it on restore', () async {
    final kept = '${watchHistoryPrefix('kept')}movie';
    final removed = '${watchHistoryPrefix('old')}movie';
    await state.putAll({
      'servers': '[{"id":"old"},{"id":"kept"}]',
      kept: 'kept history',
      removed: 'old history',
    });
    FlutterSecureStorage.setMockInitialValues({});
    expect(isSetting(kept), isFalse);
    expect(collectBackup(state, {})['settings'], isEmpty);
    await restoreBackup({
      'servers': [
        {'id': 'kept'},
      ],
      'settings': {kept: 'foreign history', removed: 'foreign history'},
    }, state, storage);
    expect(state.get(kept), 'kept history');
    expect(state.get(removed), isNull);
  });

  test('portable playback preferences restore without another PC’s folders or output', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const portable = {
      'cache.days': 30,
      'startPage': 'favorites',
      'screenshotFormat': 'jpg',
      'sub.font': 'Arial',
      'danmaku.sources': [
        {'url': 'https://dan.test', 'enabled': true},
        {'url': 'https://api.dandanplay.net', 'enabled': false},
      ],
    };
    await state.putAll({
      ...portable,
      'screenshotDir': r'C:\Alice\shots',
      'audio.device': 'pc-a',
      'video.adapter': 'GPU A',
      'player.diskDir': r'C:\Alice\Cache',
      'search.history.a': ['private'],
    });
    final backup = collectBackup(state, {});
    final settings = backup['settings'] as Map<String, Object?>;
    expect(settings, portable);
    await state.clear();
    await state.put('screenshotDir', r'D:\Bob\shots');
    await state.put('video.adapter', 'GPU B');
    settings.addAll({
      'screenshotDir': r'C:\Alice\shots',
      'audio.device': 'pc-a',
      'video.adapter': 'GPU A',
      'player.diskDir': r'C:\Alice\Cache',
      'subtitleFontsDir': r'C:\Alice\fonts',
    });
    await restoreBackup(
      decodeBackup(encodeBackup(backup, password: 'pass'), password: 'pass'),
      state,
      storage,
    );
    expect(state.get('screenshotDir'), r'D:\Bob\shots');
    expect(state.get('subtitleFontsDir'), isNull);
    expect(state.get('audio.device'), isNull);
    expect(state.get('video.adapter'), isNull);
    expect(state.get('player.diskDir'), isNull);
    for (final entry in portable.entries) {
      expect(state.get(entry.key), entry.value);
    }
  });

  test('a proxy address is a setting only without a sign-in', () {
    expect(isSetting('proxy.address', 'proxy.example:8080'), isTrue);
    expect(isSetting('proxy.address', 'user:pass@proxy.example:8080'), isFalse);
    expect(isSetting('proxy.address'), isTrue);

    for (final key in ['mihomo.wizardDone', 'mihomo.status', 'mihomo.anything']) {
      expect(isSetting(key, true), isFalse, reason: key);
    }
    expect(isSetting('locale', 'en'), isTrue);
    expect(isSetting('proxy.mode', 'manual'), isTrue);
  });

  test('collecting keeps a bare address and leaves the profile and network state out', () async {
    await state.putAll({
      'locale': 'en',
      'proxy.address': 'proxy.example:8080',
      'mihomo.wizardDone': true,
      'mihomo.status': 'running',
    });
    FlutterSecureStorage.setMockInitialValues({
      'token.s1': 'token',
      'secret.trakt.clientId': 'client',
      'mihomo.profile.v1': '{"proxies":["user:pass@proxy"]}',
      'unrelated': 'kept',
    });

    final backup = collectBackup(state, await storage.readAll());

    expect(backup['settings'], {'locale': 'en', 'proxy.address': 'proxy.example:8080'});
    expect(backup['secrets'], {'trakt.clientId': 'client'});
  });

  test('a backup address with a sign-in is not collected', () async {
    await state.put('proxy.address', 'user:pass@proxy.example:8080');
    FlutterSecureStorage.setMockInitialValues({});

    final backup = collectBackup(state, await storage.readAll());

    expect(backup['settings'], isEmpty);
  });

  test('restoring takes a bare address and clears this machine\'s mihomo profile', () async {
    await state.putAll({
      'locale': 'zh',
      'proxy.address': 'local.example:8080',
      'mihomo.wizardDone': true,
      'mihomo.status': 'running',
    });
    FlutterSecureStorage.setMockInitialValues({
      'token.old': 'old-token',
      'secret.old': 'old-secret',
      'mihomo.profile.v1': 'local-profile',
      'unrelated': 'kept',
    });

    await restoreBackup({
      'format': 'sealplayer2-backup',
      'settings': {'locale': 'en', 'proxy.address': 'remote.example:8080', 'mihomo.wizardDone': false},
      'secrets': {'trakt.clientId': 'client'},
    }, state, storage);

    expect(state.get('locale'), 'en');
    expect(state.get('proxy.address'), 'remote.example:8080');
    expect(state.get('mihomo.wizardDone'), isNull);
    expect(state.get('mihomo.status'), isNull);
    expect(await storage.read(key: 'mihomo.profile.v1'), isNull);
    expect(await storage.readAll(), {
      'token.old': 'old-token',
      'secret.trakt.clientId': 'client',
      'unrelated': 'kept',
    });
  });

  test('restoring a signed-in address leaves the setting to the local profile', () async {
    await state.putAll({'proxy.address': 'local.example:8080', 'mihomo.wizardDone': true});
    FlutterSecureStorage.setMockInitialValues({'mihomo.profile.v1': 'local-profile'});

    await restoreBackup({
      'format': 'sealplayer2-backup',
      'settings': {'proxy.address': 'user:pass@proxy.example:8080', 'mihomo.wizardDone': true},
      'secrets': <String, String>{},
    }, state, storage);

    expect(state.get('proxy.address'), isNull);
    expect(state.get('mihomo.wizardDone'), isNull);
    expect(await storage.read(key: 'mihomo.profile.v1'), isNull);
  });

  test('a backup without settings leaves the local profile alone', () async {
    await state.put('mihomo.wizardDone', true);
    FlutterSecureStorage.setMockInitialValues({'mihomo.profile.v1': 'local-profile'});

    await restoreBackup({'format': 'sealplayer2-backup', 'secrets': <String, String>{}}, state, storage);

    expect(state.get('mihomo.wizardDone'), isTrue);
    expect(await storage.read(key: 'mihomo.profile.v1'), 'local-profile');
  });
}
