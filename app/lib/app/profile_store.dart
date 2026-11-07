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

  /// Secure-store keys for the preference secrets that must not be written
  /// into the plaintext Hive box.
  static const _webDavPasswordKey = 'sealplayer.pref.webdavPassword';
  static const _openSubtitlesApiKeyKey =
      'sealplayer.pref.openSubtitlesApiKey';
  static const _assrtTokenKey = 'sealplayer.pref.assrtToken';
  static const _traktClientIdKey = 'sealplayer.pref.traktClientId';

  static const _secretKeys = <String>{
    _webDavPasswordKey,
    _openSubtitlesApiKeyKey,
    _assrtTokenKey,
    _traktClientIdKey,
  };

  final Box<dynamic> _state;
  final Box<dynamic> _cache;
  final TokenStore _tokenStore;
  final DateTime Function() _clock;

  /// In-memory mirror of the secure store. [loadPreferences] must stay
  /// synchronous (AppState reads it during init), so it merges the secrets
  /// from this cache instead of awaiting the async secure store.
  final Map<String, String> _secretCache = <String, String>{};

  static Future<ProfileStore> open({
    TokenStore tokenStore = const SecureTokenStore(),
  }) async {
    await Hive.initFlutter();
    final state = await Hive.openBox<dynamic>('sealplayer_state_v2');
    final cache = await Hive.openBox<dynamic>('sealplayer_cache_v2');
    final store = ProfileStore._(state, cache, tokenStore, DateTime.now);
    await store._migrateLegacyHistory();
    await store.hydrateSecrets();
    return store;
  }

  /// Load the preference secrets from the secure store into the in-memory
  /// cache. [open] calls this automatically; tests using [forTesting] can
  /// call it explicitly to simulate a fresh process.
  Future<void> hydrateSecrets() async {
    for (final key in _secretKeys) {
      final value = await readSecret(key);
      if (value == null) {
        _secretCache.remove(key);
      } else {
        _secretCache[key] = value;
      }
    }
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
      ..sort((a, b) {
        // A manual order (sidebar reorder dialog) wins over the legacy
        // most-recently-used ordering. Profiles without an explicit position
        // keep that legacy behaviour and follow the ordered ones.
        final orderA = a.sortOrder;
        final orderB = b.sortOrder;
        if (orderA != null && orderB != null) return orderA.compareTo(orderB);
        if (orderA != null) return -1;
        if (orderB != null) return 1;
        return (b.lastUsedAt ?? DateTime(0))
            .compareTo(a.lastUsedAt ?? DateTime(0));
      });
  }

  Future<void> saveProfiles(List<ServerProfile> profiles) => _state.put(
        'profiles',
        profiles.map((e) => e.toJson()).toList(),
      );

  String? get activeProfileId => _state.get('activeProfileId') as String?;

  Future<void> setActiveProfileId(String? profileId) =>
      _state.put('activeProfileId', profileId);

  AppPreferences loadPreferences() {
    final normalized = normalizePersistedJson(_state.get('preferences'));
    if (normalized is! Map<String, dynamic>) return const AppPreferences();
    final json = Map<String, dynamic>.from(normalized);

    // Merge the secrets back from the secure store cache. When the cache has
    // no value for a field we keep whatever is in the Hive box, so plaintext
    // secrets written by older versions stay readable until the next save.
    void merge(String parentKey, String field, String cacheKey) {
      final secret = _secretCache[cacheKey];
      if (secret == null || secret.isEmpty) return;
      final parent = json[parentKey];
      if (parent is Map<String, dynamic>) parent[field] = secret;
    }

    merge('backupWebDav', 'password', _webDavPasswordKey);
    merge('player', 'openSubtitlesApiKey', _openSubtitlesApiKeyKey);
    merge('player', 'assrtToken', _assrtTokenKey);
    merge('trakt', 'clientId', _traktClientIdKey);

    return AppPreferences.fromJson(json);
  }

  /// Persist preferences with the credential fields stripped into the secure
  /// store rather than the plaintext Hive box.
  Future<void> savePreferences(AppPreferences preferences) async {
    final json = Map<String, dynamic>.from(preferences.toJson());
    await Future.wait([
      _persistSecret(_webDavPasswordKey, preferences.backupWebDav.password),
      _persistSecret(
        _openSubtitlesApiKeyKey,
        preferences.player.openSubtitlesApiKey,
      ),
      _persistSecret(_assrtTokenKey, preferences.player.assrtToken),
      _persistSecret(_traktClientIdKey, preferences.trakt.clientId),
    ]);

    final player = Map<String, dynamic>.from(
      json['player'] as Map<String, dynamic>,
    )
      ..['openSubtitlesApiKey'] = ''
      ..['assrtToken'] = '';
    final trakt = Map<String, dynamic>.from(
      json['trakt'] as Map<String, dynamic>,
    )
      ..['clientId'] = '';
    final webDav = Map<String, dynamic>.from(
      json['backupWebDav'] as Map<String, dynamic>,
    )
      ..['password'] = '';
    json['player'] = player;
    json['trakt'] = trakt;
    json['backupWebDav'] = webDav;

    await _state.put('preferences', json);
  }

  Future<void> _persistSecret(String key, String value) async {
    if (value.isEmpty) {
      _secretCache.remove(key);
      await deleteSecret(key);
    } else {
      _secretCache[key] = value;
      await writeSecret(key, value);
    }
  }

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
