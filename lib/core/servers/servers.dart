// Saved Emby servers, their routes, and the client for the current one.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show appBuildName;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/seerr/seerr_client.dart';
import '../../features/servers/server_address.dart';
import '../emby/emby_auth.dart';
import '../emby/emby_client.dart';
import '../emby/models/authentication_result.dart';
import '../net/network_boot.dart';
import '../net/network_profile.dart';
import '../storage/app_storage.dart';
import '../storage/pref.dart';
import '../storage/watch_history.dart';

const appVersion = appBuildName ?? '0.0.0';

/// One base URL of a server (LAN address, reverse proxy, relay...).
class ServerRoute {
  const ServerRoute({
    required this.name,
    required this.url,
    this.ignoreCertificateErrors = false,
  });
  final String name;
  final String url;
  final bool ignoreCertificateErrors;

  Map<String, Object?> toJson() => {
    'name': name,
    'url': url,
    if (ignoreCertificateErrors) 'ignoreCertificateErrors': true,
  };
  factory ServerRoute.fromJson(Map<String, dynamic> json) => ServerRoute(
    name: json['name'] as String? ?? '',
    url: json['url'] as String? ?? '',
    ignoreCertificateErrors: json['ignoreCertificateErrors'] == true,
  );
}

/// A signed-in account on one Emby server. The access token lives in secure storage.
class Server {
  const Server({
    required this.id,
    this.nativeId,
    required this.name,
    required this.username,
    required this.userId,
    required this.routes,
    this.alias = '',
    this.note = '',
    this.isPrivate = false,
    this.strmDirect = false,
    this.disableImagePreload = false,
    this.productName = '',
    this.primaryImageTag,
    this.route = 0,
    this.proxyPrivate = false,
    this.routeOverride = NetworkRoute.inherit,
    this.seerrUrl = '',
    this.seerrIgnoreCertificateErrors = false,
  });

  final String id;

  /// Emby's own server ID. Older accounts can obtain it from System/Info/Public.
  final String? nativeId;
  final String name;
  final String alias;
  final String note;
  final bool isPrivate;
  final bool strmDirect;
  final bool disableImagePreload;
  final String productName;
  final String? primaryImageTag;
  String get displayName => alias.isEmpty ? name : alias;
  final String username;
  final String userId;

  /// Never empty. The user picks one; it stays in use until they pick another.
  final List<ServerRoute> routes;
  final int route;
  final NetworkRoute routeOverride;

  /// Send this server through the current upstream. Loopback stays direct.
  final bool proxyPrivate;
  final String seerrUrl;
  final bool seerrIgnoreCertificateErrors;

  SeerrTarget? get seerrTarget {
    if (seerrUrl.isEmpty) return null;
    final base = parseSeerrAddress(seerrUrl);
    if (base == null) return null;
    return (
      id: id,
      username: username,
      userId: userId,
      base: base,
      trust: seerrIgnoreCertificateErrors && base.scheme == 'https',
      route: routeOverride,
      proxyPrivate: proxyPrivate,
    );
  }

  ServerRoute get currentRoute => routes[route.clamp(0, routes.length - 1)];
  String get url => currentRoute.url;
  bool get ignoreCertificateErrors => currentRoute.ignoreCertificateErrors;

  bool matchesCurrentLogin(String address, String user) =>
      username == user && _routeKey(url) == _routeKey(address);

  Server copyWith({
    String? name,
    String? alias,
    String? note,
    bool? isPrivate,
    bool? strmDirect,
    bool? disableImagePreload,
    List<ServerRoute>? routes,
    int? route,
    bool? proxyPrivate,
    NetworkRoute? routeOverride,
    String? seerrUrl,
    bool? seerrIgnoreCertificateErrors,
  }) => Server(
    id: id,
    nativeId: nativeId,
    name: name ?? this.name,
    alias: alias ?? this.alias,
    note: note ?? this.note,
    isPrivate: isPrivate ?? this.isPrivate,
    strmDirect: strmDirect ?? this.strmDirect,
    disableImagePreload: disableImagePreload ?? this.disableImagePreload,
    productName: productName,
    primaryImageTag: primaryImageTag,
    username: username,
    userId: userId,
    routes: routes ?? this.routes,
    route: route ?? this.route,
    proxyPrivate: proxyPrivate ?? this.proxyPrivate,
    routeOverride: routeOverride ?? this.routeOverride,
    seerrUrl: seerrUrl ?? this.seerrUrl,
    seerrIgnoreCertificateErrors:
        seerrIgnoreCertificateErrors ??
        ((seerrUrl == null || seerrUrl == this.seerrUrl) &&
            this.seerrIgnoreCertificateErrors),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'nativeId': ?nativeId,
    'name': name,
    if (alias.isNotEmpty) 'alias': alias,
    if (note.isNotEmpty) 'note': note,
    if (isPrivate) 'isPrivate': true,
    if (strmDirect) 'strmDirect': true,
    if (disableImagePreload) 'disableImagePreload': true,
    if (productName.isNotEmpty) 'productName': productName,
    if (primaryImageTag != null) 'primaryImageTag': primaryImageTag,
    'username': username,
    'userId': userId,
    'routes': [for (final r in routes) r.toJson()],
    'route': route,
    'proxyPrivate': proxyPrivate,
    'routeOverride': routeOverride.name,
    if (seerrUrl.isNotEmpty) 'seerrUrl': seerrUrl,
    if (seerrUrl.isNotEmpty && seerrIgnoreCertificateErrors)
      'seerrIgnoreCertificateErrors': true,
  };

  factory Server.fromJson(Map<String, dynamic> json) {
    final routes = [
      for (final entry in json['routes'] as List<dynamic>)
        ServerRoute.fromJson(entry as Map<String, dynamic>),
    ];
    final route = json['route'] as int? ?? 0;
    final seerr = parseSeerrAddress(json['seerrUrl'] as String? ?? '');
    if (json['ignoreCertificateErrors'] == true &&
        route >= 0 &&
        route < routes.length &&
        Uri.tryParse(routes[route].url)?.scheme == 'https') {
      routes[route] = ServerRoute(
        name: routes[route].name,
        url: routes[route].url,
        ignoreCertificateErrors: true,
      );
    }
    return Server(
      id: json['id'] as String,
      nativeId: json['nativeId'] as String?,
      name: json['name'] as String? ?? '',
      alias: json['alias'] as String? ?? '',
      note: json['note'] as String? ?? '',
      isPrivate: json['isPrivate'] == true,
      strmDirect: json['strmDirect'] == true,
      disableImagePreload: json['disableImagePreload'] == true,
      productName: json['productName'] as String? ?? '',
      primaryImageTag: json['primaryImageTag'] as String?,
      username: json['username'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      routes: routes,
      route: routes.isEmpty ? 0 : route.clamp(0, routes.length - 1),
      proxyPrivate: json['proxyPrivate'] == true,
      seerrUrl: seerr?.toString() ?? '',
      seerrIgnoreCertificateErrors:
          seerr?.scheme == 'https' &&
          json['seerrIgnoreCertificateErrors'] == true,
      routeOverride: NetworkRoute.values.byName(
        json['routeOverride'] as String? ?? NetworkRoute.inherit.name,
      ),
    );
  }
}

class ServerEditConflict implements Exception {
  const ServerEditConflict();
}

/// An old profile has neither a usable token nor a cached password.
class RoutePasswordRequired implements Exception {
  const RoutePasswordRequired();
}

/// [url] with a trailing slash dropped and a lower-case scheme and host, so a
/// typed address matches a saved route.
String _routeKey(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return url.trim();
  return uri
      .replace(
        scheme: uri.scheme.toLowerCase(),
        host: uri.host.toLowerCase(),
        path: uri.path.replaceFirst(RegExp(r'/+$'), ''),
      )
      .toString();
}

/// Stable id of this machine, sent to Emby as DeviceId. Overridden in `main`.
final deviceIdProvider = Provider<String>((ref) => throw UnimplementedError());

/// Tokens read from secure storage at startup, keyed by server id. Overridden in `main`.
final initialTokensProvider = Provider<Map<String, String>>((ref) => const {});

String _tokenKey(String serverId) => 'token.$serverId';

/// Picks the tokens out of everything in secure storage; used once at startup.
Map<String, String> tokensFrom(Map<String, String> secureEntries) => {
  for (final entry in secureEntries.entries)
    if (entry.key.startsWith('token.')) entry.key.substring(6): entry.value,
};

final tokensProvider = NotifierProvider<TokensNotifier, Map<String, String>>(
  TokensNotifier.new,
);

class TokensNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => ref.watch(initialTokensProvider);

  Future<void> put(String serverId, String token) async {
    await ref
        .read(secureStorageProvider)
        .write(key: _tokenKey(serverId), value: token);
    state = {...state, serverId: token};
  }

  Future<void> remove(String serverId) async {
    state = {...state}..remove(serverId);
    await ref.read(secureStorageProvider).delete(key: _tokenKey(serverId));
  }
}

final serversProvider = NotifierProvider<ServersNotifier, List<Server>>(
  ServersNotifier.new,
);

final seerrSessionsProvider = Provider<SeerrSessions>((ref) {
  final sessions = SeerrSessions(ref.watch(secureStorageProvider));
  ref.onDispose(sessions.close);
  return sessions;
});

List<Server> decodeSavedServers(Object? raw) {
  if (raw == null) return const [];
  if (raw is! String) throw const FormatException('server list');
  final servers = <Server>[];
  for (final entry in jsonDecode(raw) as List<dynamic>) {
    final server = Server.fromJson(entry as Map<String, dynamic>);
    if (server.routes.isEmpty || server.url.trim().isEmpty) {
      throw const FormatException('server route');
    }
    servers.add(server);
  }
  return servers;
}

class ServersNotifier extends Notifier<List<Server>> {
  @override
  List<Server> build() =>
      decodeSavedServers(ref.watch(stateBoxProvider).get('servers'));

  Future<void> _save(List<Server> servers) async {
    final current = ref.container.read(currentServerProvider)?.id;
    final box = ref.read(stateBoxProvider);
    bool usesSystem(Server server) =>
        server.routeOverride == NetworkRoute.system;
    final systemChanged = state.any(usesSystem) != servers.any(usesSystem);
    final pending = box.put('servers', jsonEncode(servers));
    state = servers;
    try {
      await pending;
    } on Object {
      if (ref.mounted && identical(state, servers)) ref.invalidateSelf();
      rethrow;
    }
    if (!ref.mounted) return;
    if (systemChanged) ref.read(networkBootProvider)?.serverRoutesChanged();
    if (!identical(state, servers)) return;
    final selected = ref.container.read(currentServerProvider)?.id;
    if (current != null && current != selected) {
      ref.read(prefCurrentServer.provider.notifier).set(selected ?? '');
    }
  }

  /// Adds [server], or replaces the one with the same id.
  Future<void> put(Server server) async {
    final index = state.indexWhere((item) => item.id == server.id);
    final servers = [...state];
    final previous = index < 0 ? null : servers[index].seerrTarget;
    final next = server.seerrTarget;
    if (index < 0) {
      servers.add(server);
    } else {
      servers[index] = server;
    }
    await Future.wait([
      if (previous != next)
        ref.read(seerrSessionsProvider).change(server.id, previous, next),
      _save(servers),
    ]);
  }

  void reorderVisible(int from, int to) {
    if (from == to || ref.read(serverSortProvider) != ServerSort.manual) return;
    final ordered = [...ref.container.read(visibleServersProvider)];
    if (from < 0 || from >= ordered.length || to < 0 || to >= ordered.length) {
      return;
    }
    final current = ref.container.read(currentServerProvider);
    if (current != null) {
      ref.read(prefCurrentServer.provider.notifier).set(current.id);
    }
    ordered.insert(to, ordered.removeAt(from));
    final show = ref.read(showPrivateServersProvider);
    var index = 0;
    _save([
      for (final item in state)
        if (item.isPrivate && !show) item else ordered[index++],
    ]);
  }

  Future<void> _forget(String id) async {
    await Future.wait([
      ref.read(tokensProvider.notifier).remove(id),
      ref.read(watchHistoryProvider.notifier).clearAccount(id),
    ]);
  }

  Future<void> remove(String id) async {
    final before = state.where((s) => s.id == id).firstOrNull;
    await Future.wait([
      ref
          .read(seerrSessionsProvider)
          .change(id, before?.seerrTarget, null, forgetAccount: true),
      _save([
        for (final s in state)
          if (s.id != id) s,
      ]),
    ]);
    if (!state.any((server) => server.id == id)) await _forget(id);
  }

  Server? matchingLogin(String url, String username) {
    final key = _routeKey(url);
    return state
        .where(
          (server) =>
              server.username.toLowerCase() == username.toLowerCase() &&
              server.routes.any((route) => _routeKey(route.url) == key),
        )
        .firstOrNull;
  }

  Future<void> _refreshSystemRoute(NetworkRoute route) async {
    final boot = ref.read(networkBootProvider);
    if (boot != null && boot.profile?.serverMode(route) == NetworkMode.system) {
      await boot.refreshSystem(forServer: true);
    }
  }

  Future<AuthenticationResult> _authenticate(
    EmbyClient client,
    String username,
    String password,
  ) async {
    final auth = await client.authenticateByName(username, password);
    if (auth.accessToken.isEmpty || auth.user.id.isEmpty) {
      throw EmbyApiException('Incomplete sign-in response', statusCode: 401);
    }
    return auth;
  }

  void _checkAccount(Server server, String? token) {
    if (!ref.mounted ||
        !identical(
          ref.container.read(savedAccountProvider(server.id)),
          server,
        ) ||
        ref.read(tokensProvider)[server.id] != token) {
      throw const ServerEditConflict();
    }
  }

  EmbyClient _routeClient(Server server, ServerRoute route, {String? token}) {
    final blank = ref.read(_blankCredentialsProvider);
    return EmbyClient(
      serverUrl: route.url,
      credentials: token == null
          ? blank
          : blank.copyWith(userId: server.userId, token: token),
      ignoreCertificateErrors: route.ignoreCertificateErrors,
      proxyPrivate: server.proxyPrivate,
      routeOverride: server.routeOverride,
      // A redirect could otherwise answer the public check for a different
      // destination from the one that will receive the credentials.
      followRedirects: false,
    );
  }

  /// Reachability is not proof of identity. Latency probes never sign in.
  Future<int> probeRoute(Server server, ServerRoute route) async {
    await _refreshSystemRoute(server.routeOverride);
    final client = _routeClient(server, route);
    try {
      final watch = Stopwatch()..start();
      await client.getPublicSystemInfo();
      return watch.elapsedMilliseconds;
    } finally {
      client.close();
    }
  }

  /// Edits one slot of the original account, never the selected slot by
  /// implication. Null password means not supplied, '' is a real password.
  Future<Server> saveRoute(
    Server server,
    ServerRoute route, {
    int? routeIndex,
    ServerRoute? originalRoute,
    String? password,
    bool testOnly = false,
  }) async {
    final token = ref.read(tokensProvider)[server.id];
    _checkAccount(server, token);
    final routes = [...server.routes];
    final address = parseServerAddress(route.url);
    if (address == null ||
        (routeIndex == null) != (originalRoute == null) ||
        routeIndex != null &&
            (routeIndex < 0 ||
                routeIndex >= routes.length ||
                !identical(routes[routeIndex], originalRoute))) {
      throw const ServerEditConflict();
    }
    final url = address.toString();
    for (final (index, saved) in routes.indexed) {
      if (index != routeIndex && _routeKey(saved.url) == url) {
        throw const ServerEditConflict();
      }
    }
    final endpoint = ServerRoute(
      name: route.name.trim(),
      url: url,
      ignoreCertificateErrors:
          address.scheme == 'https' && route.ignoreCertificateErrors,
    );
    final trusted =
        originalRoute != null &&
        _routeKey(originalRoute.url) == url &&
        originalRoute.ignoreCertificateErrors ==
            endpoint.ignoreCertificateErrors;
    if (routeIndex == null) {
      routes.add(endpoint);
    } else {
      routes[routeIndex] = endpoint;
    }
    final updated = server.copyWith(routes: routes);
    if (testOnly || !trusted) {
      await _refreshSystemRoute(server.routeOverride);
      _checkAccount(server, token);
      await _verifyRoute(
        server,
        endpoint,
        token,
        password,
        trusted: trusted,
        testOnly: testOnly,
      );
    }
    if (!testOnly) {
      if (!ref.mounted || !state.contains(server)) {
        throw const ServerEditConflict();
      }
      await put(updated);
    }
    return updated;
  }

  Future<void> _verifyRoute(
    Server server,
    ServerRoute route,
    String? token,
    String? password, {
    required bool trusted,
    required bool testOnly,
    Server? snapshot,
  }) async {
    final original = snapshot ?? server;
    void checkServerId(String? id) {
      if (id == null ||
          id.isEmpty ||
          '$id:${server.userId}' != server.id ||
          server.nativeId != null && server.nativeId != id) {
        throw const ServerEditConflict();
      }
    }

    final client = _routeClient(server, route);
    try {
      if (!trusted) {
        final info = await client.getPublicSystemInfo();
        final id = info['Id'] ?? info['ServerId'];
        checkServerId(id is String ? id : null);
        _checkAccount(original, token);
      }
      if (token != null && token.isNotEmpty) {
        final authenticated = _routeClient(server, route, token: token);
        try {
          final user = await authenticated.validateCredentials();
          if (user.id != server.userId) throw const ServerEditConflict();
          if (user.serverId != null) checkServerId(user.serverId);
          _checkAccount(original, token);
          return;
        } on EmbyApiException catch (error) {
          if (trusted || error.statusCode != 401 && error.statusCode != 403) {
            rethrow;
          }
        } finally {
          authenticated.close();
        }
      }
      _checkAccount(original, token);
      final sessions = ref.read(seerrSessionsProvider);
      final secret = password ?? await sessions.embyPassword(server.id);
      _checkAccount(original, token);
      if (secret == null) {
        if (!trusted && snapshot == null) throw const RoutePasswordRequired();
        throw EmbyApiException('Missing or expired token', statusCode: 401);
      }
      final auth = await _authenticate(client, server.username, secret);
      if (auth.user.id != server.userId) throw const ServerEditConflict();
      if (auth.serverId != null) checkServerId(auth.serverId);
      if (auth.user.serverId != null) checkServerId(auth.user.serverId);
      _checkAccount(original, token);
      if (testOnly) return;
      await ref.read(tokensProvider.notifier).put(server.id, auth.accessToken);
      _checkAccount(original, auth.accessToken);
      if (password != null) {
        await sessions.saveEmbyPassword(server.id, password);
      }
    } finally {
      client.close();
    }
  }

  Future<void> reauthenticate(Server server, String password) async {
    final id = server.id;
    final oldToken = ref.read(tokensProvider)[id];
    _checkAccount(server, oldToken);
    await _refreshSystemRoute(server.routeOverride);
    _checkAccount(server, oldToken);
    final client = EmbyClient(
      serverUrl: server.url,
      credentials: ref.read(_blankCredentialsProvider),
      ignoreCertificateErrors: server.ignoreCertificateErrors,
      proxyPrivate: server.proxyPrivate,
      routeOverride: server.routeOverride,
    );
    try {
      final auth = await _authenticate(client, server.username, password);
      final serverId =
          auth.serverId ??
          (await client.getPublicSystemInfo())['Id'] as String? ??
          client.serverUrl;
      if (auth.user.id != server.userId || '$serverId:${auth.user.id}' != id) {
        throw const ServerEditConflict();
      }
      _checkAccount(server, oldToken);
      await ref.read(tokensProvider.notifier).put(id, auth.accessToken);
      if (ref.mounted && auth.accessToken == oldToken) {
        ref.container.invalidate(accountClientProvider(id));
      }
      await syncSeerr(server, password);
    } finally {
      client.close();
    }
  }

  Future<void> syncSeerr(
    Server server,
    String password, {
    bool confirmed = false,
  }) async {
    if (!ref.mounted || !state.contains(server)) return;
    final sessions = ref.read(seerrSessionsProvider);
    await sessions.saveEmbyPassword(server.id, password);
    final target = server.seerrTarget;
    if (target == null || !ref.mounted || !state.contains(server)) return;
    await sessions.signedIn(target, password, confirmed: confirmed);
  }

  /// Saving notes and network settings must work when the old exit is down.
  /// Only an explicitly edited companion address may receive a cached password.
  Future<void> saveSettings(Server original, Server updated) async {
    final token = ref.read(tokensProvider)[original.id];
    _checkAccount(original, token);
    if (updated.id != original.id ||
        !original.matchesCurrentLogin(updated.url, updated.username)) {
      throw const ServerEditConflict();
    }
    if (updated.routeOverride != original.routeOverride) {
      await _refreshSystemRoute(updated.routeOverride);
      _checkAccount(original, token);
    }
    if (updated.ignoreCertificateErrors && !original.ignoreCertificateErrors) {
      await _verifyRoute(
        updated,
        updated.currentRoute,
        token,
        null,
        trusted: false,
        testOnly: true,
        snapshot: original,
      );
      _checkAccount(original, token);
    }
    await put(updated);
    final target = updated.seerrTarget;
    if (target == null ||
        !ref.mounted ||
        !state.contains(updated) ||
        original.seerrUrl == updated.seerrUrl) {
      return;
    }
    final sessions = ref.read(seerrSessionsProvider);
    final password = await sessions.embyPassword(updated.id);
    if (password != null && ref.mounted && state.contains(updated)) {
      await sessions.signedIn(target, password, confirmed: true);
    }
  }

  /// Signs in and saves the server. Signing in again to the same server and user
  /// replaces the saved entry but keeps its extra routes.
  Future<Server> login(
    String url,
    String username,
    String password, {
    bool ignoreCertificateErrors = false,
    bool testOnly = false,
    bool makeCurrent = true,
    Server? editing,
    String? alias,
    String? note,
    bool? isPrivate,
    bool? proxyPrivate,
    NetworkRoute? routeOverride,
  }) => loginConfigured(
    url,
    username,
    password,
    ignoreCertificateErrors: ignoreCertificateErrors,
    testOnly: testOnly,
    makeCurrent: makeCurrent,
    editing: editing,
    alias: alias,
    note: note,
    isPrivate: isPrivate,
    proxyPrivate: proxyPrivate,
    routeOverride: routeOverride,
  );

  Future<Server> loginConfigured(
    String url,
    String username,
    String password, {
    bool ignoreCertificateErrors = false,
    bool testOnly = false,
    bool makeCurrent = true,
    Server? editing,
    String? alias,
    String? note,
    bool? isPrivate,
    bool? proxyPrivate,
    NetworkRoute? routeOverride,
    String? seerrUrl,
    bool seerrIgnoreCertificateErrors = false,
    bool seerrConfirmed = false,
  }) async {
    final snapshot = state;
    final seerr = parseSeerrAddress(seerrUrl ?? '');
    if (seerr == null && seerrUrl != null && seerrUrl.trim().isNotEmpty) {
      throw const SeerrException();
    }
    final target = _routeKey(url);
    if (editing != null) {
      for (final (index, endpoint) in editing.routes.indexed) {
        if (index != editing.route && _routeKey(endpoint.url) == target) {
          throw const ServerEditConflict();
        }
      }
    }
    final known = matchingLogin(url, username);
    final route =
        routeOverride ??
        editing?.routeOverride ??
        known?.routeOverride ??
        NetworkRoute.inherit;
    await _refreshSystemRoute(route);
    if (testOnly &&
        editing != null &&
        password.isEmpty &&
        editing.matchesCurrentLogin(url, username)) {
      final token = ref.read(tokensProvider)[editing.id];
      _checkAccount(editing, token);
      await _verifyRoute(
        editing.copyWith(routeOverride: route, proxyPrivate: proxyPrivate),
        ServerRoute(
          name: editing.currentRoute.name,
          url: url,
          ignoreCertificateErrors: ignoreCertificateErrors,
        ),
        token,
        null,
        trusted: !ignoreCertificateErrors || editing.ignoreCertificateErrors,
        testOnly: true,
        snapshot: editing,
      );
      return editing;
    }
    final client = EmbyClient(
      serverUrl: url,
      credentials: ref.read(_blankCredentialsProvider),
      ignoreCertificateErrors: ignoreCertificateErrors,
      proxyPrivate:
          proxyPrivate ?? editing?.proxyPrivate ?? known?.proxyPrivate ?? false,
      routeOverride: route,
    );
    try {
      final auth = await _authenticate(client, username, password);
      final info = await client.getPublicSystemInfo();
      final serverId =
          auth.serverId ?? info['Id'] as String? ?? client.serverUrl;
      final id = '$serverId:${auth.user.id}';
      final existing = state.where((s) => s.id == id).firstOrNull;
      if (!identical(snapshot.where((s) => s.id == id).firstOrNull, existing)) {
        throw const ServerEditConflict();
      }
      if (editing != null &&
          !identical(
            state.where((s) => s.id == editing.id).firstOrNull,
            editing,
          )) {
        throw const ServerEditConflict();
      }
      if (editing != null && id != editing.id && existing != null) {
        throw const ServerEditConflict();
      }
      final routes = [...?existing?.routes];
      final duplicate = routes.indexWhere(
        (item) => _routeKey(item.url) == target,
      );
      final replacing = editing != null && existing != null;
      final index = replacing
          ? existing.route
          : duplicate < 0
          ? routes.length
          : duplicate;
      final endpoint = ServerRoute(
        name: index < routes.length ? routes[index].name : '',
        url: client.serverUrl,
        ignoreCertificateErrors:
            ignoreCertificateErrors &&
            Uri.parse(client.serverUrl).scheme == 'https',
      );
      if (index == routes.length) {
        routes.add(endpoint);
      } else {
        routes[index] = endpoint;
      }
      final server = Server(
        id: id,
        nativeId: auth.serverId ?? info['Id'] as String? ?? auth.user.serverId,
        name: info['ServerName'] as String? ?? Uri.parse(client.serverUrl).host,
        alias: alias?.trim() ?? existing?.alias ?? '',
        note: note?.trim() ?? existing?.note ?? '',
        isPrivate: isPrivate ?? existing?.isPrivate ?? false,
        strmDirect: existing?.strmDirect ?? false,
        disableImagePreload: existing?.disableImagePreload ?? false,
        primaryImageTag: auth.user.primaryImageTag,
        productName:
            info['ProductName'] as String? ?? existing?.productName ?? '',
        username: auth.user.name,
        userId: auth.user.id,
        seerrUrl: seerrUrl == null
            ? existing?.seerrUrl ?? ''
            : seerr?.toString() ?? '',
        seerrIgnoreCertificateErrors: seerrUrl == null
            ? existing?.seerrIgnoreCertificateErrors ?? false
            : seerr?.scheme == 'https' && seerrIgnoreCertificateErrors,
        routes: routes,
        route: index,
        proxyPrivate:
            proxyPrivate ??
            existing?.proxyPrivate ??
            known?.proxyPrivate ??
            false,
        routeOverride:
            routeOverride ?? existing?.routeOverride ?? client.routeOverride,
      );
      if (testOnly) return server;
      await ref.read(tokensProvider.notifier).put(id, auth.accessToken);
      if (!ref.mounted ||
          !identical(state.where((s) => s.id == id).firstOrNull, existing) ||
          editing != null && !state.contains(editing)) {
        throw const ServerEditConflict();
      }
      if (editing != null && editing.id != id) {
        // Save the verified replacement before removing the previous local token.
        final defaultId = ref.container.read(currentServerProvider)?.id;
        final wasCurrent = defaultId == editing.id;
        final sessions = ref.read(seerrSessionsProvider);
        await Future.wait([
          sessions.change(
            editing.id,
            editing.seerrTarget,
            null,
            forgetAccount: true,
          ),
          if (server.seerrTarget case final target?)
            sessions.change(id, null, target),
          _save([
            for (final item in state) item.id == editing.id ? server : item,
          ]),
        ]);
        if (wasCurrent &&
            (!server.isPrivate || ref.read(showPrivateServersProvider))) {
          ref.read(prefCurrentServer.provider.notifier).set(id);
        }
        if (!state.any((item) => item.id == editing.id)) {
          await _forget(editing.id);
        }
        await syncSeerr(server, password, confirmed: seerrUrl != null);
        return server;
      }
      if (!makeCurrent) {
        final currentId = ref.container.read(currentServerProvider)?.id;
        if (currentId != null) {
          ref.read(prefCurrentServer.provider.notifier).set(currentId);
        }
      }
      await put(server);
      if (seerrUrl != null || existing == known) {
        await syncSeerr(
          server,
          password,
          confirmed:
              seerrConfirmed ||
              (seerrUrl != null && existing?.seerrUrl != server.seerrUrl),
        );
      } else if (state.contains(server)) {
        await ref.read(seerrSessionsProvider).saveEmbyPassword(id, password);
      }
      if (makeCurrent &&
          (!server.isPrivate || ref.read(showPrivateServersProvider))) {
        ref.read(prefCurrentServer.provider.notifier).set(id);
      }
      return server;
    } finally {
      client.close();
    }
  }
}

final _blankCredentialsProvider = Provider(
  (ref) => EmbyCredentials(
    deviceId: ref.watch(deviceIdProvider),
    version: appVersion,
  ),
);

final prefCurrentServer = Pref<String>('currentServer', '');

enum ServerSort { manual, recent, nameAsc, nameDesc }

final prefHideWatchDate = Pref<bool>('serverPicker.hideWatchDate', false);
final showPrivateServersProvider = NotifierProvider<PrivateVisibility, bool>(
  PrivateVisibility.new,
);
final serverSortProvider = NotifierProvider<ServerSorting, ServerSort>(
  ServerSorting.new,
);

class PrivateVisibility extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool visible) {
    final current = ref.container.read(currentServerProvider);
    if (visible && current != null) {
      ref.read(prefCurrentServer.provider.notifier).set(current.id);
    }
    state = visible;
    if (current != null && !visible && current.isPrivate) {
      final next = ref.container.read(currentServerProvider);
      ref.read(prefCurrentServer.provider.notifier).set(next?.id ?? '');
    }
  }
}

class ServerSorting extends Notifier<ServerSort> {
  static const _key = 'serverPicker.sort';

  @override
  ServerSort build() {
    final box = ref.watch(stateBoxProvider);
    final value = box.get(_key);
    final legacy = box.get('serverPicker.nameDescending');
    return ServerSort.values.where((mode) => mode.name == value).firstOrNull ??
        (legacy is bool
            ? (legacy ? ServerSort.nameDesc : ServerSort.nameAsc)
            : ServerSort.manual);
  }

  void set(ServerSort mode) {
    ref.read(stateBoxProvider).put(_key, mode.name);
    state = mode;
  }
}

final _availableServersProvider = Provider<List<Server>>((ref) {
  final show = ref.watch(showPrivateServersProvider);
  final servers = ref.watch(serversProvider);
  return show ? servers : servers.where((item) => !item.isPrivate).toList();
});

final visibleServersProvider = Provider<List<Server>>((ref) {
  final available = ref.watch(_availableServersProvider);
  final sort = ref.watch(serverSortProvider);
  if (sort == ServerSort.manual) return available;
  final servers = [...available];
  final dates = {
    if (sort == ServerSort.recent)
      for (final server in servers)
        server.id:
            ref.watch(lastWatchedProvider(server.id))?.millisecondsSinceEpoch ??
            0,
  };
  final order = {
    for (final (index, server) in servers.indexed) server.id: index,
  };
  servers.sort((left, right) {
    final comparison = sort == ServerSort.recent
        ? dates[right.id]!.compareTo(dates[left.id]!)
        : left.displayName.toLowerCase().compareTo(
            right.displayName.toLowerCase(),
          );
    if (comparison == 0) return order[left.id]!.compareTo(order[right.id]!);
    return sort == ServerSort.nameDesc ? -comparison : comparison;
  });
  return servers;
});

final currentServerProvider = Provider<Server?>((ref) {
  final servers = ref.watch(_availableServersProvider);
  final id = ref.watch(prefCurrentServer.provider);
  return servers.where((s) => s.id == id).firstOrNull ?? servers.firstOrNull;
});

/// Exact login identity; unlike the default selector this never falls back.
final savedAccountProvider = Provider.family<Server?, String>(
  (ref, id) => ref.watch(
    _availableServersProvider.select(
      (all) => all.where((s) => s.id == id).firstOrNull,
    ),
  ),
);

final accountClientProvider = Provider.autoDispose.family<EmbyClient?, String>((
  ref,
  id,
) {
  final server = ref.watch(savedAccountProvider(id));
  if (server == null) return null;
  final token =
      ref.watch(tokensProvider.select((tokens) => tokens[server.id])) ?? '';
  final client = EmbyClient(
    serverUrl: server.url,
    ignoreCertificateErrors: server.ignoreCertificateErrors,
    proxyPrivate: server.proxyPrivate,
    routeOverride: server.routeOverride,
    credentials: ref
        .watch(_blankCredentialsProvider)
        .copyWith(userId: server.userId, token: token),
  );
  ref.onDispose(client.close);
  return client;
});

/// Default on shell pages; an account route overrides this with its exact client.
final embyProvider = Provider<EmbyClient?>((ref) {
  final server = ref.watch(currentServerProvider);
  return server == null ? null : ref.watch(accountClientProvider(server.id));
}, dependencies: [currentServerProvider]);

/// Fallback device id for platforms where the hardware id cannot be read.
String randomDeviceId() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}
