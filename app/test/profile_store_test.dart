import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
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
}
