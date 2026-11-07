/// Global application state for multi-server profiles and preferences.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;

import '../emby/emby_auth.dart';
import '../emby/emby_client.dart';
import '../emby/models/base_item.dart';
import '../player/external_player.dart';
import '../player/player_launcher.dart';
import '../player/playback_service.dart';
import '../trakt/trakt_service.dart';
import 'app_logs.dart';
import 'app_preferences.dart';
import 'backup.dart';
import 'subtitle_fonts.dart';
import 'desktop_window.dart';
import 'device_id.dart';
import 'image_cache.dart';
import 'mpv_config.dart';
import 'playback_cache.dart';
import 'profile_store.dart';
import 'server_history.dart';
import 'build_info.dart';
import 'server_profile.dart';
import 'update_checker.dart';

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
    ProfileStore? store,
  }) {
    final state = AppState()
      .._preferences = preferences
      .._store = store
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

  /// Newer release found by the last update check (null: none / unchecked).
  UpdateInfo? _availableUpdate;
  bool _updateCheckBusy = false;
  bool _updateChecked = false;
  bool _updateNoticeShown = false;

  /// Overridable for tests: builds the checker for the current proxy setting.
  @visibleForTesting
  UpdateChecker Function(String httpProxy) updateCheckerFactory =
      (proxy) => UpdateChecker(httpProxy: proxy);

  /// Overridable for tests: WebDAV client for the backup target, honouring
  /// the app's proxy / certificate policy.
  @visibleForTesting
  WebDavBackupClient Function(
    WebDavBackupConfig config,
    NetworkPreferences network,
  ) webDavClientFactory = (config, network) => WebDavBackupClient(
        config,
        httpProxy: network.httpProxy,
        ignoreCertificateErrors: network.ignoreCertificateErrors,
      );

  /// Overridable for tests: token check used when (re)connecting a session.
  @visibleForTesting
  Future<void> Function(EmbyClient client) credentialsCheck =
      (client) => client.validateCredentials();

  /// Trakt account sync (reference: 支持Trakt同步 / addTraktHistory).
  TraktService? _trakt;

  /// The Trakt sync service; null until the app finished initializing.
  TraktService? get trakt => _trakt;

  /// Whether a Trakt account is signed in.
  TraktStatus get traktStatus => _trakt?.status ?? const TraktStatus();

  /// Tell the UI that the Trakt login state changed.
  void refreshTraktStatus() => notifyListeners();

  // ---------------------------------------------------------------------------
  // Backup & restore (reference: 备份与还原)

  /// Every server with its access token, plus the local settings when
  /// [AppPreferences.backupSettings] is on.
  Future<AppBackup> createBackup() async => AppBackup(
        createdAt: DateTime.now(),
        servers: [
          for (final session in _sessions)
            BackupServer(
              profile: session.profile,
              token: await _store?.readToken(session.profile),
            ),
        ],
        preferences: _preferences.backupSettings ? _preferences : null,
      );

  /// Replaces every configured server with the backup's (reference:
  /// 还原将覆盖当前已存在的服务器) and applies its settings when present, then
  /// reconnects. Tokens that the server no longer accepts leave that session
  /// in [ServerSessionStatus.reauthRequired].
  Future<void> restoreBackup(AppBackup backup) async {
    _setBusy(true);
    try {
      for (final session in _sessions) {
        session.playback?.stop();
        await _store?.deleteToken(session.profile);
        await _store?.clearDataCache(serverId: session.profile.id);
      }
      _sessions.clear();
      for (final server in backup.servers) {
        if (server.profile.serverUrl.isEmpty) continue;
        _sessions.add(ServerSession(profile: server.profile));
        final token = server.token;
        if (token != null && token.isNotEmpty) {
          await _store?.writeToken(server.profile, token);
        }
      }
      _activeServerId = _sessions.isEmpty ? null : _sessions.first.profile.id;
      await _persistProfiles();
      await _store?.setActiveProfileId(_activeServerId);
      final preferences = backup.preferences;
      if (preferences != null) await updatePreferences(preferences);
      await Future.wait(_sessions.map(_restoreSession));
    } finally {
      _setBusy(false);
    }
  }

  /// Writes a backup to [path] (reference: 备份到本地).
  Future<void> backupToFile(String path) async {
    final backup = await createBackup();
    await File(path).writeAsString(backup.encode(), flush: true);
  }

  /// Restores from the backup file at [path] (reference: 从本地还原).
  /// Throws [FormatException] for files that are not backups.
  Future<void> restoreFromFile(String path) async =>
      restoreBackup(AppBackup.decode(await File(path).readAsString()));

  /// Uploads a backup to the configured WebDAV path, overwriting any file
  /// there (reference: 备份到WebDAV).
  Future<void> backupToWebDav() async {
    final backup = await createBackup();
    await webDavClientFactory(_preferences.backupWebDav, _preferences.network)
        .upload(backup.encode());
  }

  /// Downloads the configured WebDAV file and restores it (reference:
  /// 从WebDAV还原).
  Future<void> restoreFromWebDav() async {
    final client =
        webDavClientFactory(_preferences.backupWebDav, _preferences.network);
    await restoreBackup(AppBackup.decode(await client.download()));
  }

  UpdateInfo? get availableUpdate => _availableUpdate;
  bool get updateCheckBusy => _updateCheckBusy;

  /// True once a check has completed (success or failure) this session.
  bool get updateChecked => _updateChecked;

  /// The startup notice is shown at most once per launch.
  bool takeUpdateNotice() {
    if (_availableUpdate == null || _updateNoticeShown) return false;
    _updateNoticeShown = true;
    return true;
  }

  /// Compare the running build against the latest GitHub release. Returns the
  /// newer release, or null when up to date / offline.
  Future<UpdateInfo?> checkForUpdates() async {
    if (_updateCheckBusy) return _availableUpdate;
    _updateCheckBusy = true;
    notifyListeners();
    try {
      final build = await AppBuildInfo.load();
      final checker = updateCheckerFactory(_preferences.network.httpProxy);
      _availableUpdate = await checker.checkForUpdate(build.version);
      return _availableUpdate;
    } finally {
      _updateCheckBusy = false;
      _updateChecked = true;
      notifyListeners();
    }
  }

  bool get initialized => _initialized;
  bool get busy => _busy;
  String? get lastError => _lastError;
  AppPreferences get preferences => _preferences;
  List<ServerSession> get sessions => List.unmodifiable(_sessions);

  /// Sessions the UI lists: private ones drop out while hidden.
  List<ServerSession> get visibleSessions => _sessions
      .where((session) =>
          _preferences.showPrivateServers || !session.profile.isPrivate)
      .toList();
  bool get hasHiddenServers =>
      !_preferences.showPrivateServers &&
      _sessions.any((session) => session.profile.isPrivate);
  bool get hasPrivateServers =>
      _sessions.any((session) => session.profile.isPrivate);

  /// Browsable *and* visible — what aggregate views and search fan out to.
  List<ServerSession> get availableSessions =>
      visibleSessions.where((session) => session.canBrowse).toList();
  bool get hasProfiles => _sessions.isNotEmpty;

  /// Applies the order chosen in the sidebar's reorder dialog. Every profile
  /// gets an explicit index so a restart keeps the user's order instead of
  /// falling back to "most recently used first".
  Future<void> reorderServers(List<String> orderedIds) async {
    if (orderedIds.length != _sessions.length) return;
    final byId = <String, ServerSession>{
      for (final session in _sessions) session.profile.id: session,
    };
    final ordered = <ServerSession>[];
    for (final id in orderedIds) {
      final session = byId.remove(id);
      if (session == null) return;
      ordered.add(session);
    }
    if (byId.isNotEmpty) return;
    _sessions
      ..clear()
      ..addAll(ordered);
    _assignServerOrder();
    await _persistProfiles();
    notifyListeners();
  }

  void _assignServerOrder() {
    for (var i = 0; i < _sessions.length; i++) {
      final session = _sessions[i];
      session.profile = session.profile.copyWith(sortOrder: i);
    }
  }

  /// Flip the private-server switch; leaving a hidden active server moves the
  /// selection to the first visible one.
  Future<void> setShowPrivateServers(bool show) async {
    await updatePreferences(_preferences.copyWith(showPrivateServers: show));
    final active = activeSession;
    if (!show && active != null && active.profile.isPrivate) {
      final visible = visibleSessions;
      if (visible.isNotEmpty) await switchServer(visible.first.profile.id);
    }
  }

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
    // Every startup block is isolated: a corrupt store, a missing platform
    // path, a broken Trakt token or one bad session must not prevent runApp().
    try {
      _store = await ProfileStore.open();
    } catch (error, stack) {
      debugPrint('profile store open failed: $error\n$stack');
    }
    try {
      _preferences = _store?.loadPreferences() ?? const AppPreferences();
    } catch (error, stack) {
      debugPrint('load preferences failed: $error\n$stack');
      _preferences = const AppPreferences();
    }
    try {
      _deviceId = await loadOrCreateDeviceId();
    } catch (error, stack) {
      debugPrint('device id failed: $error\n$stack');
      // Stable fallback so every client / payload still has a non-empty salt.
      _deviceId = 'sealplayer-fallback-device';
    }
    try {
      final store = _store;
      if (store != null) {
        final trakt = TraktService(
          storage: _ProfileTraktStorage(store),
          preferences: () => _preferences.trakt,
          network: () => _preferences.network,
        );
        await trakt.load();
        _trakt = trakt;
      }
    } catch (error, stack) {
      debugPrint('trakt load failed: $error\n$stack');
      _trakt = null; // treated as signed out
    }
    try {
      final profiles = _store == null
          ? <ServerProfile>[]
          : await _store!.loadProfiles();
      _sessions
        ..clear()
        ..addAll(profiles.map((profile) => ServerSession(profile: profile)));
      _activeServerId = _store?.activeProfileId;
      if (_activeServerId == null && _sessions.isNotEmpty) {
        _activeServerId = _sessions.first.profile.id;
      }
    } catch (error, stack) {
      debugPrint('load profiles failed: $error\n$stack');
      _sessions.clear();
    }
    await Future.wait(_sessions.map((session) async {
      try {
        await _restoreSession(session);
      } catch (error, stack) {
        debugPrint('session restore failed: $error\n$stack');
        session.status = ServerSessionStatus.reauthRequired;
      }
    }));
    _initialized = true;
    notifyListeners();
    if (_preferences.checkUpdatesOnStartup) {
      unawaited(checkForUpdates().catchError((Object error) {
        debugPrint('update check failed: $error');
        return _availableUpdate;
      }));
    }
  }

  /// How long a single route may take to answer during startup probing.
  static const routeProbeTimeout = Duration(seconds: 4);

  /// Overridable for tests: reachability probe for one base URL.
  @visibleForTesting
  Future<bool> Function(EmbyClient client) routeProbe =
      (client) => client.getPublicSystemInfo().then((_) => true);

  /// Main route first, then the extras in order: the first that answers
  /// `/System/Info/Public` within [routeProbeTimeout] wins; when none does,
  /// the main route is kept so cached screens still work.
  @visibleForTesting
  Future<ServerRoute> selectRoute(ServerProfile profile) async {
    if (profile.routes.isEmpty) return profile.allRoutes.first;
    for (final route in profile.allRoutes) {
      if (route.url.trim().isEmpty) continue;
      final probe = _makeClient(
        route.url,
        EmbyCredentials(deviceId: _deviceId!),
      );
      try {
        if (await routeProbe(probe).timeout(routeProbeTimeout)) return route;
      } catch (_) {
        // Unreachable: try the next one.
      }
    }
    return profile.allRoutes.first;
  }

  Future<void> _restoreSession(ServerSession session) async {
    final token = await _store?.readToken(session.profile);
    if (token == null || token.isEmpty || session.profile.userId.isEmpty) {
      session.status = ServerSessionStatus.reauthRequired;
      return;
    }
    session.status = ServerSessionStatus.connecting;
    final route = await selectRoute(session.profile);
    final client = _makeClient(
      route.url,
      EmbyCredentials(
        deviceId: _deviceId!,
        userId: session.profile.userId,
        token: token,
      ),
    );
    session
      ..activeRouteId = route.id
      ..client = client
      ..playback = _makePlayback(client, serverId: session.profile.id);
    try {
      await credentialsCheck(client);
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

  PlaybackService _makePlayback(EmbyClient client, {String? serverId}) =>
      PlaybackService(
        client: client,
        serverRoutes: serverId == null
            ? null
            : () => [
                  for (final route in sessionFor(serverId)?.profile.allRoutes ??
                      const <ServerRoute>[])
                    route.toJson(),
                ],
        activeRouteId: serverId == null
            ? null
            : () => sessionFor(serverId)?.activeRouteId ?? ServerRoute.mainId,
        launcher: PlayerLauncher(executablePath: _resolvePlayerPath()),
        preferences: () => _preferences.player,
        networkPreferences: () => _preferences.network,
        externalPreferences: () => _preferences.externalPlayers,
        externalLauncher: ExternalPlayerLauncher(
          loadReporterScript: () =>
              rootBundle.loadString(ExternalPlayerLauncher.reporterAsset),
        ),
        language: () => switch (_preferences.localeMode) {
          AppLocaleMode.zh => 'zh_CN',
          AppLocaleMode.en => 'en_US',
          AppLocaleMode.system => Platform.localeName,
        },
        accentColor: () =>
            '#${_preferences.accentValue.toRadixString(16).padLeft(8, '0').toUpperCase()}',
        logDirectory: () async => (await AppLogs.playerDirectory()).path,
        fontsDirectory: () async => (await SubtitleFonts.directory()).path,
        mpvConfigPath: () => MpvConfigFile.pathIfExists(),
        cacheDirectory: () => PlaybackCache.path(),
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
      )
        ..onReportError = (error) {
          debugPrint('report error: $error');
        }
        ..onRouteChanged = (routeId, _) {
          // Follow the player so browsing keeps using the route that works.
          if (serverId != null) unawaited(switchRoute(serverId, routeId));
        }
        ..onSettingsChanged = (settings) {
          unawaited(updatePreferences(_preferences.copyWith(
            player: _preferences.player.mergePlayerJson(settings),
          )));
        }
        ..onWindowChanged = (geometry) {
          unawaited(updatePreferences(_preferences.copyWith(
            player: _preferences.player.copyWith(windowGeometry: geometry),
          )));
        }
        ..onPlaybackFinished = (info) => _syncWatchedToTrakt(info, client);

  /// Whether a finished playback counts as watched (reference:
  /// traktWatchedThreshold).
  @visibleForTesting
  static bool countsAsWatched(double fraction, int thresholdPercent) =>
      fraction >= thresholdPercent / 100.0;

  /// Mirror a finished playback into the Trakt history (reference:
  /// addTraktHistory). Items that were not watched far enough are ignored.
  Future<void> _syncWatchedToTrakt(
    PlaybackFinishInfo info,
    EmbyClient client,
  ) async {
    final trakt = _trakt;
    if (trakt == null) return;
    final preferences = _preferences.trakt;
    if (!preferences.enabled) return;
    if (!countsAsWatched(
      info.watchedFraction,
      preferences.watchedThreshold,
    )) {
      return;
    }
    var item = info.item;
    if (item == null) {
      // The player switched to the item on its own, so only the id is known.
      try {
        item = await client.getItem(info.itemId);
      } catch (error) {
        debugPrint('trakt: item lookup failed: $error');
        return;
      }
    }
    try {
      await trakt.pushWatched(item);
    } catch (error) {
      debugPrint('trakt: sync failed: $error');
    }
  }

  ServerSession? sessionFor(String serverId) {    for (final session in _sessions) {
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
      final normalizedUrl = normalizeServerUrl(serverUrl);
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
      // New servers go first. When a manual order exists, give it the slot
      // before the current first entry and renumber the rest.
      final hasManualOrder =
          _sessions.any((existing) => existing.profile.sortOrder != null);
      final profile = ServerProfile(
        id: generateProfileId(),
        displayName: resolvedName,
        serverUrl: normalizedUrl,
        username: auth.user.name.isNotEmpty ? auth.user.name : username.trim(),
        userId: auth.user.id,
        note: note.trim(),
        lastUsedAt: DateTime.now(),
        sortOrder: hasManualOrder ? -1 : null,
      );
      await _store!.writeToken(profile, auth.accessToken);
      final session = ServerSession(
        profile: profile,
        status: ServerSessionStatus.online,
        client: client,
        playback: _makePlayback(client, serverId: profile.id),
      );
      _sessions.insert(0, session);
      if (hasManualOrder) _assignServerOrder();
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
        ..playback = _makePlayback(client, serverId: serverId)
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
    if (profile.routeById(session.activeRouteId) == null) {
      // The route in use was removed: fall back to the main URL.
      await switchRoute(profile.id, ServerRoute.mainId);
    }
    await _persistProfiles();
    notifyListeners();
  }

  /// Point [serverId]'s client at [routeId] (main route when unknown). Used
  /// by the server menu and when the player switched routes itself.
  Future<void> switchRoute(String serverId, String routeId) async {
    final session = sessionFor(serverId);
    if (session == null) return;
    final route =
        session.profile.routeById(routeId) ?? session.profile.allRoutes.first;
    if (route.id == session.activeRouteId && session.client != null) return;
    session.activeRouteId = route.id;
    final token = await _store?.readToken(session.profile);
    if (token == null || token.isEmpty || session.profile.userId.isEmpty) {
      notifyListeners();
      return;
    }
    final client = _makeClient(
      route.url,
      EmbyCredentials(
        deviceId: _deviceId!,
        userId: session.profile.userId,
        token: token,
      ),
    );
    session.client = client;
    // Keep the running playback (and its reporter / event subscription) and
    // just retarget it; only create a service when none exists yet.
    final playback = session.playback;
    if (playback != null) {
      playback.updateClient(client);
    } else {
      session.playback = _makePlayback(client, serverId: serverId);
    }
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
          session.activeRoute.url,
          EmbyCredentials(
            deviceId: _deviceId!,
            userId: session.profile.userId,
            token: token,
          ),
        );
        session.client = client;
        final playback = session.playback;
        if (playback != null) {
          playback.updateClient(client);
        } else {
          session.playback =
              _makePlayback(client, serverId: session.profile.id);
        }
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

  Future<MultiServerItems> loadFavorites({
    FavoriteCategory category = FavoriteCategory.all,
  }) =>
      _loadAcrossServers(
        cacheNamespace: category == FavoriteCategory.all
            ? 'favorites'
            : 'favorites|${category.name}',
        loader: (client) => switch (category) {
          FavoriteCategory.all => client.getFavorites(limit: 100),
          FavoriteCategory.people => client.getFavoritePersons(limit: 100),
          FavoriteCategory.channels => client.getFavoriteChannels(limit: 100),
          _ => client.getFavorites(
              limit: 100,
              includeItemTypes: [category.itemType!],
            ),
        },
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
    bool refreshInBackground = true,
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
      refreshInBackground: refreshInBackground,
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
    bool refreshInBackground = true,
  }) async {
    final cacheKey = '${session.profile.id}|$cacheNamespace';
    final maxAge = Duration(days: _preferences.dataCacheDays);
    if (_preferences.dataCacheEnabled) {
      final fresh = _store!.readCache(cacheKey, maxAge: maxAge);
      if (fresh != null) {
        final items = _decodeCachedItems(session.profile.id, fresh.value);
        // Random picks (daily recommendations) keep the cached set for the
        // day instead of being reshuffled behind the user's back.
        if (refreshInBackground) {
          unawaited(_refreshCache(cacheKey, session, loader));
        }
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

  /// `host[:port][/path]` → `http://host[:port][/path]` without a trailing
  /// slash; throws [FormatException] when there is no host.
  static String normalizeServerUrl(String value) {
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

/// Sections of the favourites page (reference: 收藏的电影 / 剧集 / 集数 / 合集 /
/// 演职人员 / 频道 / 视频).
enum FavoriteCategory {
  all(null),
  movies('Movie'),
  series('Series'),
  episodes('Episode'),
  collections('BoxSet'),
  people(null),
  channels(null),
  videos('Video');

  const FavoriteCategory(this.itemType);

  /// Emby `IncludeItemTypes` value for item-based categories.
  final String? itemType;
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

/// Keeps the Trakt OAuth tokens in the secure store instead of the plain
/// preferences (reference: 支持Trakt同步).
class _ProfileTraktStorage implements TraktTokenStorage {
  const _ProfileTraktStorage(this._store);

  final ProfileStore _store;

  static const key = 'sealplayer.trakt.tokens';

  @override
  Future<String?> read() => _store.readSecret(key);

  @override
  Future<void> write(String value) => _store.writeSecret(key, value);

  @override
  Future<void> delete() => _store.deleteSecret(key);
}
