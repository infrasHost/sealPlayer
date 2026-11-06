import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/backup.dart';
import 'package:sealplayer/app/profile_store.dart';
import 'package:sealplayer/app/server_history.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/emby/models/enums.dart';

class MemoryTokenStore implements TokenStore {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

AppPreferences _prefsWithSecrets() => const AppPreferences(
      recommendFilter: 'Horror',
      player: PlayerPreferences(
        openSubtitlesApiKey: 'os-key',
        assrtToken: 'assrt-token',
      ),
      trakt: TraktPreferences(clientId: 'trakt-client'),
      backupWebDav: WebDavBackupConfig(
        serverAddress: 'https://dav.test',
        username: 'alice',
        password: 'dav-password',
        filePath: '/b.json',
      ),
    );

void main() {
  late Directory directory;
  late Box<dynamic> stateBox;
  late Box<dynamic> cacheBox;
  late MemoryTokenStore tokens;
  late DateTime now;
  late ProfileStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sealplayer_store_test_');
    Hive.init(directory.path);
    final suffix = DateTime.now().microsecondsSinceEpoch;
    stateBox = await Hive.openBox<dynamic>('state_$suffix');
    cacheBox = await Hive.openBox<dynamic>('cache_$suffix');
    tokens = MemoryTokenStore();
    now = DateTime.utc(2026, 1, 1);
    store = ProfileStore.forTesting(
      state: stateBox,
      cache: cacheBox,
      tokenStore: tokens,
      clock: () => now,
    );
  });

  tearDown(() async {
    await stateBox.close();
    await cacheBox.close();
    await directory.delete(recursive: true);
  });

  test('legacy servers migrate to disconnected profiles without credentials',
      () {
    final profiles = ProfileStore.profilesFromLegacy([
      ServerEntry(
        serverUrl: 'https://media.example.com:8920',
        username: 'alice',
        lastUsed: DateTime.utc(2025, 12, 1),
      ),
    ]);
    expect(profiles, hasLength(1));
    expect(profiles.single.displayName, 'media.example.com');
    expect(profiles.single.username, 'alice');
    expect(profiles.single.userId, isEmpty);
    expect(profiles.single.toJson(), isNot(contains('password')));
  });

  test('tokens are keyed only by profile id and can be removed', () async {
    const profile = ServerProfile(
      id: 'profile-a',
      displayName: 'A',
      serverUrl: 'https://a.example',
      username: 'alice',
      userId: 'user-a',
    );
    await store.writeToken(profile, 'secret-token');
    expect(
        tokens.values, {'sealplayer.profile.profile-a.token': 'secret-token'});
    expect(await store.readToken(profile), 'secret-token');
    await store.deleteToken(profile);
    expect(await store.readToken(profile), isNull);
  });

  test('manual server order wins over most-recently-used on reload', () async {
    final recentlyUsed = ServerProfile(
      id: 'a',
      displayName: 'A',
      serverUrl: 'https://a.example',
      username: 'alice',
      lastUsedAt: DateTime.utc(2026, 5, 1),
      sortOrder: 1,
    );
    final older = ServerProfile(
      id: 'b',
      displayName: 'B',
      serverUrl: 'https://b.example',
      username: 'bob',
      lastUsedAt: DateTime.utc(2026, 1, 1),
      sortOrder: 0,
    );
    await store.saveProfiles([recentlyUsed, older]);

    final loaded = await store.loadProfiles();
    expect(loaded.map((e) => e.id), ['b', 'a']);
    expect(loaded.map((e) => e.sortOrder), [0, 1]);
  });

  test('profiles without a manual order keep the legacy last-used order',
      () async {
    final a = ServerProfile(
      id: 'a',
      displayName: 'A',
      serverUrl: 'https://a.example',
      username: 'alice',
      lastUsedAt: DateTime.utc(2026, 5, 1),
    );
    final b = ServerProfile(
      id: 'b',
      displayName: 'B',
      serverUrl: 'https://b.example',
      username: 'bob',
      lastUsedAt: DateTime.utc(2026, 1, 1),
    );
    await store.saveProfiles([b, a]);

    final loaded = await store.loadProfiles();
    expect(loaded.map((e) => e.id), ['a', 'b']);
    expect(loaded.map((e) => e.sortOrder), [null, null]);
  });

  test('cache TTL rejects expired data but supports stale offline fallback',
      () async {
    await store.putCache('server-a|favorites', ['one']);
    expect(
      store
          .readCache(
            'server-a|favorites',
            maxAge: const Duration(days: 30),
          )
          ?.stale,
      isFalse,
    );

    now = now.add(const Duration(days: 31));
    expect(
      store.readCache(
        'server-a|favorites',
        maxAge: const Duration(days: 30),
      ),
      isNull,
    );
    final stale = store.readCache(
      'server-a|favorites',
      maxAge: const Duration(days: 30),
      allowStale: true,
    );
    expect(stale, isNotNull);
    expect(stale!.stale, isTrue);
    expect(stale.value, ['one']);
  });

  test('Hive-style dynamic maps normalize recursively for cached media', () {
    final raw = <dynamic, dynamic>{
      'Id': 'movie-1',
      'Name': 'Cached Movie',
      'ImageTags': <dynamic, dynamic>{'Primary': 'poster-tag'},
      'UserData': <dynamic, dynamic>{'IsFavorite': true},
      'People': [
        <dynamic, dynamic>{
          'Id': 'person-1',
          'Name': 'Actor',
          'Type': 'Actor',
        },
      ],
      'MediaSources': [
        <dynamic, dynamic>{
          'Id': 'source-1',
          'MediaStreams': [
            <dynamic, dynamic>{'Index': 0, 'Type': 'Video'},
          ],
        },
      ],
    };

    final normalized = normalizePersistedJson(raw);
    expect(normalized, isA<Map<String, dynamic>>());
    final item = BaseItem.fromJson(normalized! as Map<String, dynamic>);
    expect(item.primaryImageTag, 'poster-tag');
    expect(item.userData?.isFavorite, isTrue);
    expect(item.people.single.name, 'Actor');
    expect(
      item.mediaSources.single.mediaStreams.single.type,
      MediaStreamType.video,
    );
  });

  group('preference secrets', () {
    test('savePreferences strips credentials from the plaintext Hive box',
        () async {
      await store.savePreferences(_prefsWithSecrets());

      final stored = normalizePersistedJson(stateBox.get('preferences'))
          as Map<String, dynamic>;
      final player = stored['player'] as Map<String, dynamic>;
      final trakt = stored['trakt'] as Map<String, dynamic>;
      final webDav = stored['backupWebDav'] as Map<String, dynamic>;

      expect(player['openSubtitlesApiKey'], '');
      expect(player['assrtToken'], '');
      expect(trakt['clientId'], '');
      expect(webDav['password'], '');
      // Non-secret fields must survive untouched.
      expect(stored['recommendFilter'], 'Horror');
      expect(webDav['serverAddress'], 'https://dav.test');
      expect(webDav['username'], 'alice');

      // The secrets live in the secure store instead.
      expect(tokens.values.values, contains('os-key'));
      expect(tokens.values.values, contains('assrt-token'));
      expect(tokens.values.values, contains('trakt-client'));
      expect(tokens.values.values, contains('dav-password'));
    });

    test('loadPreferences merges the secrets back', () async {
      await store.savePreferences(_prefsWithSecrets());

      final restored = store.loadPreferences();

      expect(restored.player.openSubtitlesApiKey, 'os-key');
      expect(restored.player.assrtToken, 'assrt-token');
      expect(restored.trakt.clientId, 'trakt-client');
      expect(restored.backupWebDav.password, 'dav-password');
      expect(restored.recommendFilter, 'Horror');
    });

    test('a fresh store hydrates secrets before loading preferences', () async {
      await store.savePreferences(_prefsWithSecrets());

      // Simulate a new process over the same boxes / secure store.
      final fresh = ProfileStore.forTesting(
        state: stateBox,
        cache: cacheBox,
        tokenStore: tokens,
        clock: () => now,
      );
      await fresh.hydrateSecrets();
      final restored = fresh.loadPreferences();

      expect(restored.player.openSubtitlesApiKey, 'os-key');
      expect(restored.player.assrtToken, 'assrt-token');
      expect(restored.trakt.clientId, 'trakt-client');
      expect(restored.backupWebDav.password, 'dav-password');
    });

    test('legacy plaintext preferences stay readable', () async {
      // Old installs stored the secrets directly in the Hive box; with an
      // empty secure store they must still be returned.
      await stateBox.put('preferences', _prefsWithSecrets().toJson());

      final restored = store.loadPreferences();

      expect(restored.player.openSubtitlesApiKey, 'os-key');
      expect(restored.player.assrtToken, 'assrt-token');
      expect(restored.trakt.clientId, 'trakt-client');
      expect(restored.backupWebDav.password, 'dav-password');
    });
  });
}
