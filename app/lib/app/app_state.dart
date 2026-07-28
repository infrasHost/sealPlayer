/// Global application state for multi-server profiles and preferences.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../emby/emby_auth.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../player/player_launcher.dart';
import '../player/playback_service.dart';
import 'app_preferences.dart';
import 'desktop_window.dart';
import 'device_id.dart';
import 'image_cache.dart';
import 'profile_store.dart';
import 'server_history.dart';
import 'server_profile.dart';

const String _playerExe = 'sealPlayer-player.exe';
const String _packagedPlayerRelPath = 'player/sealPlayer-player.exe';
const String _devPlayerRelPath =
    'player/build/RelWithDebInfo/sealPlayer-player.exe';

class AppState extends ChangeNotifier {
  AppState();

  factory AppState.test({
    List<ServerSession> sessions = const [],
    AppPreferences preferences = const AppPreferences(dataCacheEnabled: false),
    String? activeServerId,
  }) {
    final state = AppState()
      .._preferences = preferences
      .._deviceId = 'sealplayer-test-device'
      .._initialized = true
      .._activeServerId = activeServerId;
    state._sessions.addAll(sessions);
    state._activeServerId ??=
        sessions.isEmpty ? null : sessions.first.profile.id;
    return state;
  }

  ProfileStore? _store;
  String? _deviceId;
  AppPreferences _preferences = const AppPreferences();
  final List<ServerSession> _sessions = [];
  String? _activeServerId;
  bool _initialized = false;
  bool _busy = false;
  String? _lastError;

  bool get initialized => _initialized;
  bool get busy => _busy;
  String? get lastError => _lastError;
  AppPreferences get preferences => _preferences;
  List<ServerSession> get sessions => List.unmodifiable(_sessions);
  List<ServerSession> get availableSessions =>
      _sessions.where((session) => session.canBrowse).toList();
  bool get hasProfiles => _sessions.isNotEmpty;

  ServerSession? get activeSession {
    if (_sessions.isEmpty) return null;
    final id = _activeServerId;
    if (id != null) {
      for (final session in _sessions) {
        if (session.profile.id == id) return session;
      }
    }
    return _sessions.first;
  }

  String? get activeServerId => activeSession?.profile.id;
  EmbyClient? get client => activeSession?.client;
  PlaybackService? get playback => activeSession?.playback;
  bool get isLoggedIn => activeSession?.isOnline ?? false;

  /// Compatibility view used by the old login widget during migration.
  List<ServerEntry> get recentServers => _sessions
      .map(
        (session) => ServerEntry(
          serverUrl: session.profile.serverUrl,
          username: session.profile.username,
          lastUsed: session.profile.lastUsedAt,
        ),
      )
      .toList();

  Future<void> initialize() async {
    if (_initialized) return;
    _store = await ProfileStore.open();
    _preferences = _store!.loadPreferences();
    _deviceId = await loadOrCreateDeviceId();

    final profiles = await _store!.loadProfiles();
    _sessions
      ..clear()
      ..addAll(profiles.map((profile) => ServerSession(profile: profile)));
    _activeServerId = _store!.activeProfileId;
    if (_activeServerId == null && _sessions.isNotEmpty) {
      _activeServerId = _sessions.first.profile.id;
    }

    await Future.wait(_sessions.map(_restoreSession));
    _initialized = true;
    notifyListeners();
  }

  Future<void> _restoreSession(ServerSession session) async {
    final token = await _store!.readToken(session.profile);
    if (token == null || token.isEmpty || session.profile.userId.isEmpty) {
      session.status = ServerSessionStatus.reauthRequired;
      return;
    }
    final client = _makeClient(
      session.profile.serverUrl,
      EmbyCredentials(
        deviceId: _deviceId!,
        userId: session.profile.userId,
        token: token,
      ),
    );
    session
      ..status = ServerSessionStatus.connecting
      ..client = client
      ..playback = _makePlayback(client);
    try {
      await client.validateCredentials();
      session
        ..status = ServerSessionStatus.online
        ..lastError = null;
    } catch (error) {
      session.lastError = error.toString();
      if (error is EmbyApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        session
          ..status = ServerSessionStatus.reauthRequired
          ..client = null
          ..playback = null;
      } else {
        // Retain the authenticated client so cached screens can still attempt a
        // refresh and recover automatically when the server comes back.
        session.status = ServerSessionStatus.offline;
      }
    }
  }

  EmbyClient _makeClient(String serverUrl, EmbyCredentials credentials) =>
      EmbyClient(
        serverUrl: serverUrl,
        credentials: credentials,
        ignoreCertificateErrors: _preferences.network.ignoreCertificateErrors,
        httpProxy: _preferences.network.httpProxy,
      );

  PlaybackService _makePlayback(EmbyClient client) => PlaybackService(
        client: client,
        launcher: PlayerLauncher(executablePath: _resolvePlayerPath()),
        preferences: () => _preferences.player,
        networkPreferences: () => _preferences.network,
        language: () => switch (_preferences.localeMode) {
          AppLocaleMode.zh => 'zh_CN',
          AppLocaleMode.en => 'en_US',
          AppLocaleMode.system => Platform.localeName,
        },
        beforeLaunch: () async {
          if (_preferences.player.hideShellDuringPlayback) {
            await DesktopWindowController.instance.hideForPlayback();
          }
        },
        afterExit: () async {
          if (_preferences.player.hideShellDuringPlayback) {
            await DesktopWindowController.instance.restoreAfterPlayback();
          }
        },
      )..onReportError = (error) => debugPrint('report error: $error');

  ServerSession? sessionFor(String serverId) {
    for (final session in _sessions) {
      if (session.profile.id == serverId) return session;
    }
    return null;
  }

  Future<bool> addServer({
    String? displayName,
    required String serverUrl,
    required String username,
    required String password,
    String note = '',
  }) async {
    _setBusy(true);
    _lastError = null;
    try {
      final normalizedUrl = _normalizeServerUrl(serverUrl);
      final client = _makeClient(
        normalizedUrl,
        EmbyCredentials(deviceId: _deviceId ??= await loadOrCreateDeviceId()),
      );
      final auth = await client.authenticateByName(username.trim(), password);
      var resolvedName = displayName?.trim() ?? '';
      if (resolvedName.isEmpty) {
        try {
          final info = await client.getPublicSystemInfo();
          resolvedName = info['ServerName']?.toString().trim() ?? '';
        } catch (_) {
          // Authentication is sufficient; public information is cosmetic.
        }
      }
      if (resolvedName.isEmpty) {
        resolvedName = Uri.parse(normalizedUrl).host;
      }
      final profile = ServerProfile(
        id: generateProfileId(),
        displayName: resolvedName,
        serverUrl: normalizedUrl,
        username: auth.user.name.isNotEmpty ? auth.user.name : username.trim(),
        userId: auth.user.id,
        note: note.trim(),
        lastUsedAt: DateTime.now(),
      );
      await _store!.writeToken(profile, auth.accessToken);
      final session = ServerSession(
        profile: profile,
        status: ServerSessionStatus.online,
        client: client,
        playback: _makePlayback(client),
      );
      _sessions.insert(0, session);
      _activeServerId = profile.id;
      await _persistProfiles();
      await _store!.setActiveProfileId(profile.id);
      notifyListeners();
      return true;
    } catch (error) {
      _lastError = error.toString();
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> reconnectServer(
    String serverId, {
    required String username,
    required String password,
  }) async {
    final session = sessionFor(serverId);
    if (session == null) return false;
    _setBusy(true);
    _lastError = null;
    try {
      final client = _makeClient(
        session.profile.serverUrl,
        EmbyCredentials(deviceId: _deviceId!),
      );
      final auth = await client.authenticateByName(username.trim(), password);
      final updated = session.profile.copyWith(
        username: auth.user.name.isNotEmpty ? auth.user.name : username.trim(),
        userId: auth.user.id,
        lastUsedAt: DateTime.now(),
      );
      session
        ..profile = updated
        ..client = client
        ..playback = _makePlayback(client)
        ..status = ServerSessionStatus.online
        ..lastError = null;
      await _store!.writeToken(updated, auth.accessToken);
      await _persistProfiles();
      notifyListeners();
      return true;
    } catch (error) {
      session
        ..status = ServerSessionStatus.reauthRequired
        ..lastError = error.toString();
      _lastError = error.toString();
      notifyListeners();
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> switchServer(String serverId) async {
    if (sessionFor(serverId) == null || _activeServerId == serverId) return;
    _activeServerId = serverId;
    final session = sessionFor(serverId)!;
    session.profile = session.profile.copyWith(lastUsedAt: DateTime.now());
    await _store?.setActiveProfileId(serverId);
    await _persistProfiles();
    notifyListeners();
  }

  Future<void> updateProfile(ServerProfile profile) async {
    final session = sessionFor(profile.id);
    if (session == null) return;
    session.profile = profile;
    await _persistProfiles();
    notifyListeners();
  }

  Future<void> removeServer(String serverId) async {
    final session = sessionFor(serverId);
    if (session == null) return;
    session.playback?.stop();
    await _store!.deleteToken(session.profile);
    await _store!.clearDataCache(serverId: serverId);
    _sessions.remove(session);
    if (_activeServerId == serverId) {
      _activeServerId = _sessions.isEmpty ? null : _sessions.first.profile.id;
      await _store!.setActiveProfileId(_activeServerId);
    }
    await _persistProfiles();
    notifyListeners();
  }

  Future<void> updatePreferences(AppPreferences preferences) async {
    final networkChanged = preferences.network.toJson().toString() !=
        _preferences.network.toJson().toString();
    final closeToTrayChanged =
        preferences.closeToTray != _preferences.closeToTray;
    _preferences = preferences;
    await _store?.savePreferences(preferences);
    if (closeToTrayChanged) {
      await DesktopWindowController.instance
          .setCloseToTray(preferences.closeToTray);
    }
    if (networkChanged) {
      // Recreate clients so proxy and certificate policy take effect.
      for (final session in _sessions) {
        final token = await _store!.readToken(session.profile);
        if (token == null || session.profile.userId.isEmpty) continue;
        final client = _makeClient(
          session.profile.serverUrl,
          EmbyCredentials(
            deviceId: _deviceId!,
            userId: session.profile.userId,
            token: token,
          ),
        );
        session
          ..client = client
          ..playback = _makePlayback(client);
      }
    }
    notifyListeners();
  }

  Future<MultiServerItems> searchAll(
    String term, {
    List<String> includeItemTypes = const [
      'Movie',
      'Series',
      'Episode',
      'Video',
      'BoxSet',
      'Person',
    ],
  }) =>
      _loadAcrossServers(
        cacheNamespace: 'search|${term.trim().toLowerCase()}|'
            '${includeItemTypes.join(',')}',
        loader: (client) => client.search(
          term,
          limit: 60,
          includeItemTypes: includeItemTypes,
        ),
      );

  Future<MultiServerItems> loadFavorites() => _loadAcrossServers(
        cacheNamespace: 'favorites',
        loader: (client) => client.getFavorites(limit: 100),
      );

  Future<MultiServerItems> loadAggregate({
    List<String> includeItemTypes = const ['Movie', 'Series'],
    int limitPerServer = 60,
  }) async {
    final result = await _loadAcrossServers(
      cacheNamespace: 'aggregate|${includeItemTypes.join(',')}',
      loader: (client) => client.getItems(
        recursive: true,
        includeItemTypes: includeItemTypes,
        limit: limitPerServer,
        sortBy: 'DateCreated',
        sortOrder: 'Descending',
      ),
    );
    final sorted = sortAggregateItems(result.items);
    return result.copyWith(items: sorted);
  }

  /// Cached, server-scoped query used by active-server pages. The result keeps
  /// the same partial/stale flags as cross-server queries, which lets the UI
  /// render cached data while writes and playback remain disabled offline.
  Future<MultiServerItems> loadServerItems(
    String serverId, {
    required String cacheNamespace,
    required Future<ItemsResult> Function(EmbyClient client) loader,
  }) async {
    final session = sessionFor(serverId);
    if (session == null || !session.canBrowse) {
      return MultiServerItems(
        items: const [],
        failedServerIds: [serverId],
      );
    }
    final result = await _loadSessionItems(
      session,
      cacheNamespace: cacheNamespace,
      loader: loader,
    );
    return MultiServerItems(
      items: result.items,
      failedServerIds: result.error == null ? const [] : [serverId],
      staleServerIds: result.stale ? [serverId] : const [],
    );
  }

  Future<ServerItemsPage> loadServerPage(
    String serverId, {
    required String cacheNamespace,
    required Future<ItemsResult> Function(EmbyClient client) loader,
  }) async {
    final session = sessionFor(serverId);
    if (session == null || !session.canBrowse) {
      return ServerItemsPage(
          serverId: serverId, error: StateError('server unavailable'));
    }
    final cacheKey = '$serverId|page|$cacheNamespace';
    final maxAge = Duration(days: _preferences.dataCacheDays);
    ServerItemsPage? decode(CacheReadResult cached) {
      final raw = cached.value;
      if (raw is! Map) return null;
      final items = _decodeCachedItems(serverId, raw['items']);
      return ServerItemsPage(
        serverId: serverId,
        items: items,
        totalRecordCount: (raw['total'] as num?)?.toInt() ?? items.length,
        stale: cached.stale,
      );
    }

    if (_preferences.dataCacheEnabled) {
      final fresh = _store!.readCache(cacheKey, maxAge: maxAge);
      if (fresh != null) {
        final page = decode(fresh);
        if (page != null) {
          unawaited(_refreshPageCache(cacheKey, session, loader));
          return page;
        }
      }
    }
    try {
      final response = await loader(session.client!);
      if (_preferences.dataCacheEnabled) {
        await _store!.putCache(cacheKey, {
          'items': response.items.map((item) => item.toJson()).toList(),
          'total': response.totalRecordCount,
        });
      }
      session
        ..status = ServerSessionStatus.online
        ..lastError = null;
      return ServerItemsPage(
        serverId: serverId,
        items: response.items
            .map((item) => ScopedMediaItem(serverId: serverId, item: item))
            .toList(),
        totalRecordCount: response.totalRecordCount,
      );
    } catch (error) {
      session
        ..status = ServerSessionStatus.offline
        ..lastError = error.toString();
      if (_preferences.dataCacheEnabled) {
        final cached = _store!.readCache(
          cacheKey,
          maxAge: maxAge,
          allowStale: true,
        );
        if (cached != null) {
          final page = decode(cached);
          if (page != null) return page.copyWith(stale: true, error: error);
        }
      }
      return ServerItemsPage(serverId: serverId, error: error);
    }
  }

  Future<void> _refreshPageCache(
    String cacheKey,
    ServerSession session,
    Future<ItemsResult> Function(EmbyClient client) loader,
  ) async {
    try {
      final response = await loader(session.client!);
      await _store!.putCache(cacheKey, {
        'items': response.items.map((item) => item.toJson()).toList(),
        'total': response.totalRecordCount,
      });
      session.status = ServerSessionStatus.online;
    } catch (_) {
      // A fresh cache entry is already being displayed.
    }
  }

  Future<MultiServerItems> _loadAcrossServers({
    required String cacheNamespace,
    required Future<ItemsResult> Function(EmbyClient client) loader,
  }) async {
    final results = await Future.wait(
      availableSessions.map(
        (session) => _loadSessionItems(
          session,
          cacheNamespace: cacheNamespace,
          loader: loader,
        ),
      ),
    );
    return MultiServerItems(
      items: [for (final result in results) ...result.items],
      failedServerIds: [
        for (final result in results)
          if (result.error != null) result.serverId,
      ],
      staleServerIds: [
        for (final result in results)
          if (result.stale) result.serverId,
      ],
    );
  }

  Future<_SessionItems> _loadSessionItems(
    ServerSession session, {
    required String cacheNamespace,
    required Future<ItemsResult> Function(EmbyClient client) loader,
  }) async {
    final cacheKey = '${session.profile.id}|$cacheNamespace';
    final maxAge = Duration(days: _preferences.dataCacheDays);
    if (_preferences.dataCacheEnabled) {
      final fresh = _store!.readCache(cacheKey, maxAge: maxAge);
      if (fresh != null) {
        final items = _decodeCachedItems(session.profile.id, fresh.value);
        unawaited(_refreshCache(cacheKey, session, loader));
        return _SessionItems(serverId: session.profile.id, items: items);
      }
    }
    try {
      final response = await loader(session.client!);
      final items = response.items
          .map((item) => ScopedMediaItem(
                serverId: session.profile.id,
                item: item,
              ))
          .toList();
      if (_preferences.dataCacheEnabled) {
        await _store!.putCache(
          cacheKey,
          response.items.map((item) => item.toJson()).toList(),
        );
      }
      session
        ..status = ServerSessionStatus.online
        ..lastError = null;
      return _SessionItems(serverId: session.profile.id, items: items);
    } catch (error) {
      session
        ..status = ServerSessionStatus.offline
        ..lastError = error.toString();
      if (_preferences.dataCacheEnabled) {
        final stale = _store!.readCache(
          cacheKey,
          maxAge: maxAge,
          allowStale: true,
        );
        if (stale != null) {
          return _SessionItems(
            serverId: session.profile.id,
            items: _decodeCachedItems(session.profile.id, stale.value),
            stale: true,
            error: error,
          );
        }
      }
      return _SessionItems(
        serverId: session.profile.id,
        items: const [],
        error: error,
      );
    }
  }

  Future<void> _refreshCache(
    String cacheKey,
    ServerSession session,
    Future<ItemsResult> Function(EmbyClient client) loader,
  ) async {
    try {
      final response = await loader(session.client!);
      await _store!.putCache(
        cacheKey,
        response.items.map((item) => item.toJson()).toList(),
      );
      session.status = ServerSessionStatus.online;
    } catch (_) {
      // The already returned cache remains usable.
    }
  }

  List<ScopedMediaItem> _decodeCachedItems(String serverId, Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(normalizePersistedJson)
        .whereType<Map<String, dynamic>>()
        .map((item) => ScopedMediaItem(
              serverId: serverId,
              item: BaseItem.fromJson(item),
            ))
        .toList();
  }

  Future<void> clearDataCache() async {
    await _store!.clearDataCache();
    notifyListeners();
  }

  Future<void> clearImageCache() => SealImageCache.clear();

  Future<void> _persistProfiles() => _store == null
      ? Future<void>.value()
      : _store!.saveProfiles(_sessions.map((e) => e.profile).toList());

  // Compatibility wrappers for the previous single-server login screen.
  Future<void> loadHistory() async {}

  Future<void> forgetServer(ServerEntry entry) async {
    final match = _sessions.where(
      (session) =>
          session.profile.serverUrl == entry.serverUrl &&
          session.profile.username == entry.username,
    );
    if (match.isNotEmpty) await removeServer(match.first.profile.id);
  }

  Future<bool> login(String serverUrl, String username, String password) =>
      addServer(
        serverUrl: serverUrl,
        username: username,
        password: password,
      );

  void logout() {
    final session = activeSession;
    if (session == null) return;
    session.playback?.stop();
    session
      ..client = null
      ..playback = null
      ..status = ServerSessionStatus.reauthRequired;
    unawaited(_store?.deleteToken(session.profile));
    notifyListeners();
  }

  String _resolvePlayerPath() {
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final cwd = Directory.current.path;
    final candidates = <String>[
      p.join(exeDir, _packagedPlayerRelPath),
      p.join(exeDir, _playerExe),
      p.join(cwd, _devPlayerRelPath),
      p.join(cwd, '..', _devPlayerRelPath),
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) return p.normalize(candidate);
    }
    return p.normalize(candidates.first);
  }

  static String _normalizeServerUrl(String value) {
    var input = value.trim();
    if (!input.contains('://')) input = 'http://$input';
    final uri = Uri.parse(input);
    if (uri.host.isEmpty) throw const FormatException('Invalid server URL');
    final normalized = uri.replace(
      path: uri.path == '/' ? '' : uri.path.replaceAll(RegExp(r'/+$'), ''),
    );
    return normalized.toString().replaceAll(RegExp(r'/+$'), '');
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }
}

class MultiServerItems {
  const MultiServerItems({
    required this.items,
    this.failedServerIds = const [],
    this.staleServerIds = const [],
  });

  final List<ScopedMediaItem> items;
  final List<String> failedServerIds;
  final List<String> staleServerIds;

  bool get hasPartialFailure => failedServerIds.isNotEmpty;
  bool get hasStaleData => staleServerIds.isNotEmpty;

  MultiServerItems copyWith({List<ScopedMediaItem>? items}) => MultiServerItems(
        items: items ?? this.items,
        failedServerIds: failedServerIds,
        staleServerIds: staleServerIds,
      );
}

List<ScopedMediaItem> sortAggregateItems(Iterable<ScopedMediaItem> items) {
  final sorted = items.toList();
  sorted.sort(
    (a, b) => (b.item.dateCreated ?? DateTime(0))
        .compareTo(a.item.dateCreated ?? DateTime(0)),
  );
  return sorted;
}

class ServerItemsPage {
  const ServerItemsPage({
    required this.serverId,
    this.items = const [],
    this.totalRecordCount = 0,
    this.stale = false,
    this.error,
  });

  final String serverId;
  final List<ScopedMediaItem> items;
  final int totalRecordCount;
  final bool stale;
  final Object? error;

  ServerItemsPage copyWith({bool? stale, Object? error}) => ServerItemsPage(
        serverId: serverId,
        items: items,
        totalRecordCount: totalRecordCount,
        stale: stale ?? this.stale,
        error: error ?? this.error,
      );
}

class _SessionItems {
  const _SessionItems({
    required this.serverId,
    required this.items,
    this.stale = false,
    this.error,
  });

  final String serverId;
  final List<ScopedMediaItem> items;
  final bool stale;
  final Object? error;
}
