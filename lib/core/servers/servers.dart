// Saved Emby servers, their routes, and the client for the current one.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../emby/emby_auth.dart';
import '../emby/emby_client.dart';
import '../net/network_boot.dart';
import '../net/network_profile.dart';
import '../storage/app_storage.dart';
import '../storage/pref.dart';

const appVersion = '2.3.2';

/// One base URL of a server (LAN address, reverse proxy, relay...).
class ServerRoute {
  const ServerRoute({required this.name, required this.url});
  final String name;
  final String url;

  Map<String, Object?> toJson() => {'name': name, 'url': url};
  factory ServerRoute.fromJson(Map<String, dynamic> json) => ServerRoute(
    name: json['name'] as String? ?? '',
    url: json['url'] as String? ?? '',
  );
}

/// A signed-in account on one Emby server. The access token lives in secure storage.
class Server {
  const Server({
    required this.id,
    required this.name,
    required this.username,
    required this.userId,
    required this.routes,
    this.alias = '',
    this.route = 0,
    this.ignoreCertificateErrors = false,
    this.proxyPrivate = false,
    this.routeOverride = NetworkRoute.inherit,
  });

  final String id;
  final String name;
  final String alias;
  String get displayName => alias.isEmpty ? name : alias;
  final String username;
  final String userId;

  /// Never empty. The user picks one; it stays in use until they pick another.
  final List<ServerRoute> routes;
  final int route;
  final bool ignoreCertificateErrors;
  final NetworkRoute routeOverride;

  /// Send this server through the current upstream. Loopback stays direct.
  final bool proxyPrivate;

  String get url => routes[route.clamp(0, routes.length - 1)].url;

  Server copyWith({
    String? name,
    String? alias,
    List<ServerRoute>? routes,
    int? route,
    bool? ignoreCertificateErrors,
    bool? proxyPrivate,
    NetworkRoute? routeOverride,
  }) => Server(
    id: id,
    name: name ?? this.name,
    alias: alias ?? this.alias,
    username: username,
    userId: userId,
    routes: routes ?? this.routes,
    route: route ?? this.route,
    ignoreCertificateErrors:
        ignoreCertificateErrors ?? this.ignoreCertificateErrors,
    proxyPrivate: proxyPrivate ?? this.proxyPrivate,
    routeOverride: routeOverride ?? this.routeOverride,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (alias.isNotEmpty) 'alias': alias,
    'username': username,
    'userId': userId,
    'routes': [for (final r in routes) r.toJson()],
    'route': route,
    'ignoreCertificateErrors': ignoreCertificateErrors,
    'proxyPrivate': proxyPrivate,
    'routeOverride': routeOverride.name,
  };

  factory Server.fromJson(Map<String, dynamic> json) => Server(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    alias: json['alias'] as String? ?? '',
    username: json['username'] as String? ?? '',
    userId: json['userId'] as String? ?? '',
    routes: [
      for (final r in json['routes'] as List<dynamic>)
        ServerRoute.fromJson(r as Map<String, dynamic>),
    ],
    route: json['route'] as int? ?? 0,
    ignoreCertificateErrors: json['ignoreCertificateErrors'] == true,
    proxyPrivate: json['proxyPrivate'] == true,
    routeOverride: NetworkRoute.values.byName(
      json['routeOverride'] as String? ?? NetworkRoute.inherit.name,
    ),
  );
}

class ServerEditConflict implements Exception {
  const ServerEditConflict();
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

class ServersNotifier extends Notifier<List<Server>> {
  @override
  List<Server> build() {
    final raw = ref.watch(stateBoxProvider).get('servers');
    if (raw is! String) return const [];
    return [
      for (final s in jsonDecode(raw) as List<dynamic>)
        Server.fromJson(s as Map<String, dynamic>),
    ];
  }

  void _save(List<Server> servers) {
    state = servers;
    ref
        .read(stateBoxProvider)
        .put('servers', jsonEncode([for (final s in servers) s.toJson()]));
  }

  /// Adds [server], or replaces the one with the same id.
  void put(Server server) => _save(
    [
      for (final s in state)
        if (s.id != server.id) s,
      server,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );

  Future<void> remove(String id) async {
    _save([
      for (final s in state)
        if (s.id != id) s,
    ]);
    await ref.read(tokensProvider.notifier).remove(id);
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

  /// Signs in and saves the server. Signing in again to the same server and user
  /// replaces the saved entry but keeps its extra routes.
  Future<Server> login(
    String url,
    String username,
    String password, {
    bool ignoreCertificateErrors = false,
    bool makeCurrent = true,
    Server? editing,
    String? alias,
    String? additionalRouteName,
    bool? proxyPrivate,
    NetworkRoute? routeOverride,
  }) async {
    // A known route and account already decided how this server goes out, so
    // use that before there is an entry to look at. Only the hint is used; the
    // saved token is not sent.
    final known = matchingLogin(url, username);
    final route = routeOverride ?? editing?.routeOverride ?? known?.routeOverride ?? NetworkRoute.inherit;
    final boot = ref.read(networkBootProvider);
    if (boot != null && boot.profile?.serverMode(route) == NetworkMode.system) {
      await boot.refreshSystem(forServer: true);
    }
    final client = EmbyClient(
      serverUrl: url,
      credentials: ref.read(_blankCredentialsProvider),
      ignoreCertificateErrors: ignoreCertificateErrors,
      proxyPrivate: proxyPrivate ?? editing?.proxyPrivate ?? known?.proxyPrivate ?? false,
      routeOverride: route,
    );
    try {
      final auth = await client.authenticateByName(username, password);
      final info = await client.getPublicSystemInfo();
      final serverId =
          auth.serverId ?? info['Id'] as String? ?? client.serverUrl;
      final id = '$serverId:${auth.user.id}';
      final existing = state.where((s) => s.id == id).firstOrNull;
      if (editing != null && !identical(state.where((s) => s.id == editing.id).firstOrNull, editing)) {
        throw const ServerEditConflict();
      }
      if (editing != null && id != editing.id && (existing != null || additionalRouteName != null)) {
        throw const ServerEditConflict();
      }
      final routes = [
        ...?existing?.routes.where((r) => r.url != client.serverUrl),
        ServerRoute(name: additionalRouteName ?? existing?.routes.where((r) => r.url == client.serverUrl).firstOrNull?.name ?? '', url: client.serverUrl),
      ];
      final server = Server(
        id: id,
        name: info['ServerName'] as String? ?? Uri.parse(client.serverUrl).host,
        alias: alias?.trim() ?? existing?.alias ?? '',
        username: auth.user.name,
        userId: auth.user.id,
        routes: routes,
        route: additionalRouteName == null ? routes.length - 1 : routes.indexWhere((r) => r.url == editing!.url),
        ignoreCertificateErrors: editing != null && additionalRouteName == null
            ? ignoreCertificateErrors
            : ignoreCertificateErrors || (existing?.ignoreCertificateErrors ?? false),
        proxyPrivate: proxyPrivate ?? existing?.proxyPrivate ?? known?.proxyPrivate ?? false,
        routeOverride: routeOverride ?? existing?.routeOverride ?? client.routeOverride,
      );
      await ref.read(tokensProvider.notifier).put(id, auth.accessToken);
      if (editing != null && editing.id != id) {
        // Save the verified replacement before removing the previous local token.
        final preferred = ref.read(prefCurrentServer.provider);
        final defaultId = state.any((s) => s.id == preferred) ? preferred : state.firstOrNull?.id;
        final wasCurrent = defaultId == editing.id;
        _save([for (final s in state) if (s.id != editing.id) s, server]
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())));
        ref.read(prefCurrentServer.provider.notifier).set(wasCurrent ? id : defaultId ?? id);
        await ref.read(tokensProvider.notifier).remove(editing.id);
        return server;
      }
      if (!makeCurrent && state.isNotEmpty) {
        final currentId = ref.read(prefCurrentServer.provider);
        if (!state.any((s) => s.id == currentId)) {
          ref.read(prefCurrentServer.provider.notifier).set(state.first.id);
        }
      }
      put(server);
      if (makeCurrent) ref.read(prefCurrentServer.provider.notifier).set(id);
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

/// The server every page browses. Null only before the first sign-in.
final currentServerProvider = Provider<Server?>((ref) {
  final servers = ref.watch(serversProvider);
  final id = ref.watch(prefCurrentServer.provider);
  return servers.where((s) => s.id == id).firstOrNull ?? servers.firstOrNull;
});

/// Exact login identity; unlike the default selector this never falls back.
final savedAccountProvider = Provider.family<Server?, String>((ref, id) =>
    ref.watch(serversProvider.select((all) => all.where((s) => s.id == id).firstOrNull)));

final accountClientProvider = Provider.autoDispose.family<EmbyClient?, String>((ref, id) {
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
