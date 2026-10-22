library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

import 'app_preferences.dart';
import 'server_history.dart';
import 'server_profile.dart';

/// Hive preserves JSON-like values but may deserialize nested maps as
/// `Map<dynamic, dynamic>`. Normalize them recursively before handing cached
/// payloads back to strongly typed model factories.
Object? normalizePersistedJson(Object? value) {
  if (value is Map) {
    return <String, dynamic>{
      for (final entry in value.entries)
        entry.key.toString(): normalizePersistedJson(entry.value),
    };
  }
  if (value is List) {
    return value.map(normalizePersistedJson).toList();
  }
  return value;
}

abstract interface class TokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this.storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage storage;

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => storage.delete(key: key);
}

class ProfileStore {
  ProfileStore._(
    this._state,
    this._cache,
    this._tokenStore,
    this._clock,
  );

  final Box<dynamic> _state;
  final Box<dynamic> _cache;
  final TokenStore _tokenStore;
  final DateTime Function() _clock;

  static Future<ProfileStore> open({
    TokenStore tokenStore = const SecureTokenStore(),
  }) async {
    await Hive.initFlutter();
    final state = await Hive.openBox<dynamic>('sealplayer_state_v2');
    final cache = await Hive.openBox<dynamic>('sealplayer_cache_v2');
    final store = ProfileStore._(state, cache, tokenStore, DateTime.now);
    await store._migrateLegacyHistory();
    return store;
  }

  static ProfileStore forTesting({
    required Box<dynamic> state,
    required Box<dynamic> cache,
    required TokenStore tokenStore,
    DateTime Function()? clock,
  }) =>
      ProfileStore._(state, cache, tokenStore, clock ?? DateTime.now);

  Future<List<ServerProfile>> loadProfiles() async {
    final raw = _state.get('profiles');
    if (raw is! List) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(normalizePersistedJson)
        .whereType<Map<String, dynamic>>()
        .map(ServerProfile.fromJson)
        .where((e) => e.serverUrl.isNotEmpty)
        .toList()
      ..sort((a, b) =>
          (b.lastUsedAt ?? DateTime(0)).compareTo(a.lastUsedAt ?? DateTime(0)));
  }

  Future<void> saveProfiles(List<ServerProfile> profiles) => _state.put(
        'profiles',
        profiles.map((e) => e.toJson()).toList(),
      );

  String? get activeProfileId => _state.get('activeProfileId') as String?;

  Future<void> setActiveProfileId(String? profileId) =>
      _state.put('activeProfileId', profileId);

  AppPreferences loadPreferences() {
    final raw = _state.get('preferences');
    final normalized = normalizePersistedJson(raw);
    return normalized is Map<String, dynamic>
        ? AppPreferences.fromJson(normalized)
        : const AppPreferences();
  }

  Future<void> savePreferences(AppPreferences preferences) =>
      _state.put('preferences', preferences.toJson());

  Future<String?> readToken(ServerProfile profile) =>
      _tokenStore.read(profile.tokenKey);

  Future<void> writeToken(ServerProfile profile, String token) =>
      _tokenStore.write(profile.tokenKey, token);

  Future<void> deleteToken(ServerProfile profile) =>
      _tokenStore.delete(profile.tokenKey);

  /// Free-form secret kept in the secure store (e.g. the Trakt access token).
  Future<String?> readSecret(String key) => _tokenStore.read(key);

  Future<void> writeSecret(String key, String value) =>
      _tokenStore.write(key, value);

  Future<void> deleteSecret(String key) => _tokenStore.delete(key);

  Future<void> putCache(String key, Object value) => _cache.put(key, {
        'storedAt': _clock().toUtc().toIso8601String(),
        'value': value,
      });

  CacheReadResult? readCache(
    String key, {
    required Duration maxAge,
    bool allowStale = false,
  }) {
    final raw = _cache.get(key);
    if (raw is! Map) return null;
    final storedAt = DateTime.tryParse(raw['storedAt']?.toString() ?? '');
    if (storedAt == null) return null;
    final stale = _clock().toUtc().difference(storedAt) > maxAge;
    if (stale && !allowStale) return null;
    return CacheReadResult(
      value: raw['value'],
      storedAt: storedAt,
      stale: stale,
    );
  }

  Future<void> clearDataCache({String? serverId}) async {
    if (serverId == null) {
      await _cache.clear();
      return;
    }
    final keys = _cache.keys
        .whereType<String>()
        .where((key) => key.startsWith('$serverId|'))
        .toList();
    await _cache.deleteAll(keys);
  }

  Future<void> _migrateLegacyHistory() async {
    if (_state.get('legacyServersMigrated') == true) return;
    final existing = await loadProfiles();
    if (existing.isEmpty) {
      final history = await ServerHistory.open();
      final legacy = await history.load();
      final profiles = profilesFromLegacy(legacy);
      if (profiles.isNotEmpty) await saveProfiles(profiles);
    }
    await _state.put('legacyServersMigrated', true);
  }

  static List<ServerProfile> profilesFromLegacy(List<ServerEntry> legacy) =>
      legacy
          .map(
            (entry) => ServerProfile(
              id: generateProfileId(),
              displayName:
                  Uri.tryParse(entry.serverUrl)?.host.isNotEmpty == true
                      ? Uri.parse(entry.serverUrl).host
                      : 'Emby',
              serverUrl: entry.serverUrl,
              username: entry.username,
              lastUsedAt: entry.lastUsed,
            ),
          )
          .toList();
}

class CacheReadResult {
  const CacheReadResult({
    required this.value,
    required this.storedAt,
    required this.stale,
  });

  final Object? value;
  final DateTime storedAt;
  final bool stale;
}
