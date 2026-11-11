/// Shared proxy resolution for the shell's HTTP clients and the mpv child.
///
/// Dart's `HttpClient` (and therefore Dio) reads `HTTP_PROXY` / `HTTPS_PROXY`
/// from the process environment even when the user never configured a proxy,
/// which made the old "leave blank for a direct connection" hint untrue. The
/// choice is now explicit: [ProxyMode.system] keeps the platform defaults,
/// [ProxyMode.none] forces a direct connection, and [ProxyMode.http] uses the
/// configured address. `docs/protocol.md §5` describes the player payload.
library;

import 'dart:io';

import 'app_preferences.dart';

export 'app_preferences.dart' show ProxyMode;

/// Proxy environment variables inherited by the player child (mpv/libcurl and
/// Qt). Matched case-insensitively because Windows tools set both cases.
const Set<String> _proxyEnvKeys = <String>{
  'http_proxy',
  'https_proxy',
  'all_proxy',
  'no_proxy',
};

/// Keys to set when an explicit HTTP proxy is configured. libcurl reads the
/// lowercase forms; some tooling only looks at the uppercase ones.
const List<String> _proxyEnvSetKeys = <String>[
  'http_proxy',
  'https_proxy',
  'HTTP_PROXY',
  'HTTPS_PROXY',
];

class ProxySettings {
  const ProxySettings({
    this.mode = ProxyMode.system,
    this.address = '',
  });

  final ProxyMode mode;
  final String address;

  /// Callers that only have the pre-tristate `httpProxy` string: a non-empty
  /// address still means "use this proxy", an empty one follows the system.
  factory ProxySettings.fromLegacy(String httpProxy) => ProxySettings(
        mode: httpProxy.trim().isEmpty ? ProxyMode.system : ProxyMode.http,
        address: httpProxy,
      );

  factory ProxySettings.fromPreferences(NetworkPreferences preferences) =>
      ProxySettings(
        mode: preferences.proxyMode,
        address: preferences.httpProxy,
      );

  /// Whether the player child must be started with a scrubbed environment.
  /// In [ProxyMode.system] the child simply inherits the parent as before.
  bool get overridesChildEnvironment => mode != ProxyMode.system;

  /// Value for `HttpClient.findProxy`. `null` means "keep the platform
  /// default" (`HttpClient.findProxyFromEnvironment`). An invalid address
  /// degrades to a direct connection instead of silently using a dead proxy.
  String? get httpClientFindProxy {
    switch (mode) {
      case ProxyMode.system:
        return null;
      case ProxyMode.none:
        return 'DIRECT';
      case ProxyMode.http:
        final uri = Uri.tryParse(address.trim());
        if (uri == null || uri.host.isEmpty) return 'DIRECT';
        return 'PROXY ${uri.host}:${uri.hasPort ? uri.port : 8080}';
    }
  }

  /// Address handed to the player payload. The player turns it into a Qt
  /// `QNetworkProxy` and an mpv `--http-proxy` option; empty for the other two
  /// modes so it never installs a proxy of its own.
  String get playerProxy => mode == ProxyMode.http ? address.trim() : '';

  /// Full environment for `Process.start` when [overridesChildEnvironment] is
  /// true. Always starts from the parent's complete map: passing a partial map
  /// with `includeParentEnvironment: false` would strip `SystemRoot`, `PATH`
  /// etc. and stop the Qt player from loading.
  Map<String, String> childEnvironment([Map<String, String>? parent]) {
    final env = <String, String>{...(parent ?? Platform.environment)};
    env.removeWhere((key, _) => _proxyEnvKeys.contains(key.toLowerCase()));
    final value = address.trim();
    if (mode == ProxyMode.http && value.isNotEmpty) {
      for (final key in _proxyEnvSetKeys) {
        env[key] = value;
      }
    }
    return env;
  }
}

/// Build the `HttpClient` used by every Dio adapter in the app.
///
/// Must be installed for all three modes (including [ProxyMode.system]): the
/// adapter is otherwise free to be reused with a stale `findProxy` override.
HttpClient createProxyAwareHttpClient(
  ProxySettings settings, {
  bool ignoreCertificateErrors = false,
}) {
  final client = HttpClient();
  if (ignoreCertificateErrors) {
    client.badCertificateCallback = (_, __, ___) => true;
  }
  final directive = settings.httpClientFindProxy;
  if (directive != null) {
    client.findProxy = (_) => directive;
  }
  return client;
}
