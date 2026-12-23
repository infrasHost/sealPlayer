// Which proxy a request goes through. One rule serves every Dart HTTP client (through
// [SealHttpOverrides]) and mpv (through [mpvProxy]), so the two cannot disagree.
import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/pref.dart';
import 'core_http.dart';
import 'network_profile.dart';

export 'tls_endpoint.dart' show matchesTlsEndpoint, sameHttpOrigin, serverHttpClient;

/// 'direct', 'system' (the proxy set in Windows) or 'manual' ([prefProxyAddress]).
final prefProxyMode = Pref<String>('proxy.mode', 'system');
final prefProxyAddress = Pref<String>('proxy.address', '');

/// Whether traffic to the user's Emby servers (API, images, video) uses the proxy.
final prefProxyEmby = Pref<bool>('proxy.emby', true);

/// Whether everything else (Trakt, subtitle sites, dandanplay, WebDAV) uses the proxy.
final prefProxyOthers = Pref<bool>('proxy.others', true);

typedef ProxyConfig = ({String mode, String address, bool emby, bool others});

/// Hosts of the Emby servers this run has talked to. Every `EmbyClient` adds its own, so a
/// server counts as Emby from the sign-in request on.
final embyHosts = <String>{};

bool isEmbyHost(String host) => embyHosts.contains(host.toLowerCase());

/// The settings in force. Kept current by [networkSettingsProvider].
ProxyConfig activeProxy = (mode: 'direct', address: '', emby: true, others: true);

/// Copies the network settings to where the HTTP clients and mpv read them. The app's root
/// widget watches this.
final networkSettingsProvider = Provider<void>((ref) {
  activeProxy = (
    mode: ref.watch(prefProxyMode.provider),
    address: ref.watch(prefProxyAddress.provider),
    emby: ref.watch(prefProxyEmby.provider),
    others: ref.watch(prefProxyOthers.provider),
  );
});

/// `host:port`, with `user:password@` in front when given, from what the user typed.
/// Null when it is not a usable HTTP proxy address.
String? parseProxyAddress(String text) {
  var value = text.trim();
  if (value.isEmpty) return null;
  if (!value.contains('://')) value = 'http://$value';
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty || uri.scheme != 'http') return null;
  return '${uri.userInfo.isEmpty ? '' : '${uri.userInfo}@'}${uri.host}:${uri.port}';
}

/// The proxy Windows would use for [url], or null for a direct connection.
///
/// [server] is either one `host:port` for everything or a list such as
/// `http=host:port;https=host:port;socks=host:port`. [bypass] lists hosts that connect
/// directly, with `*` wildcards; `<local>` means names without a dot.
String? systemProxyFor(Uri url, String server, String bypass) {
  final host = url.host.toLowerCase();
  for (final rule in bypass.toLowerCase().split(';').map((r) => r.trim()).where((r) => r.isNotEmpty)) {
    final matches = rule == '<local>'
        ? !host.contains('.')
        : RegExp('^${RegExp.escape(rule).replaceAll(r'\*', '.*')}\$').hasMatch(host);
    if (matches) return null;
  }
  String? chosen;
  for (final entry in server.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty)) {
    final equals = entry.indexOf('=');
    if (equals < 0) {
      chosen ??= entry;
    } else if (entry.substring(0, equals).toLowerCase() == url.scheme) {
      chosen = entry.substring(equals + 1);
    }
  }
  // A SOCKS-only setting leaves nothing usable: mpv and Dart speak HTTP proxy only.
  return chosen == null ? null : parseProxyAddress(chosen);
}

/// `host:port` of the proxy for [url], or null to connect directly.
String? proxyFor(
  Uri url,
  ProxyConfig config, {
  bool? emby,
  ({String server, String bypass})? Function() system = systemProxy,
}) {
  if (!((emby ?? isEmbyHost(url.host)) ? config.emby : config.others)) return null;
  // This machine is never behind the proxy: a proxy on another machine would look for the
  // address on itself.
  if (url.host == 'localhost' || (InternetAddress.tryParse(url.host)?.isLoopback ?? false)) return null;
  switch (config.mode) {
    case 'manual':
      return parseProxyAddress(config.address);
    case 'system':
      final found = system();
      return found == null ? null : systemProxyFor(url, found.server, found.bypass);
    default:
      return null;
  }
}

/// The value of mpv's `http-proxy` for [url]; empty for a direct connection.
// ponytail: with an empty value ffmpeg still honours an `http_proxy` environment variable,
// so "direct" is not direct for video on a machine that sets one. Clear the variable for the
// process at startup if that turns out to matter.
String mpvProxy(String url) {
  if (managedNetwork) {
    final endpoint = _coreEndpoint;
    if (endpoint == null) throw StateError('Network is not ready');
    return 'http://$endpoint';
  }
  final uri = Uri.tryParse(url);
  final proxy = uri == null ? null : proxyFor(uri, activeProxy);
  return proxy == null ? '' : 'http://$proxy';
}

/// Routes every `HttpClient` of the app (dio, the image cache) through [proxyFor], and applies
/// the certificate setting. Installed once in `main`.
bool managedNetwork = false;
String? _coreEndpoint;
bool get coreReady => _coreEndpoint != null;
String get currentCoreAuthority => _coreEndpoint ?? (throw StateError('Network is not ready'));
final _coreChanges = StreamController<void>.broadcast(sync: true);
Stream<void> get coreChanges => _coreChanges.stream;
// Hot selection changes keep the same listening port. Consumers can check
// their own server override against the profile that was just applied.
final _routeChanges = StreamController<NetworkProfile>.broadcast(sync: true);
Stream<NetworkProfile> get routeChanges => _routeChanges.stream;
void publishRouteChange(NetworkProfile profile) => _routeChanges.add(profile);

void publishCore(String? authority) {
  managedNetwork = true;
  if (_coreEndpoint == authority) return;
  _coreEndpoint = authority;
  _coreChanges.add(null);
}

class SealHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    final authority = currentCoreAuthority;
    return routeCoreHttp(client, () {
      if (currentCoreAuthority != authority) throw StateError('Network changed');
      return authority;
    }, context);
  }
}

// --- The proxy set in Windows ---------------------------------------------------------

final class _IeProxyConfig extends Struct {
  @Int32()
  external int autoDetect;
  external Pointer<Utf16> autoConfigUrl;
  external Pointer<Utf16> proxy;
  external Pointer<Utf16> proxyBypass;
}

({String server, String bypass})? _cached;
DateTime _cachedAt = DateTime(0);

/// The manual proxy from Windows' settings, or null for an unsupported policy. Programs such
/// as Clash toggle this while the app runs, so it is read again after two seconds.
// ponytail: automatic configuration scripts (PAC) and auto-detect are not followed; that
// needs WinHttpGetProxyForUrl per request.
({String server, String bypass})? systemProxy({bool refresh = false}) {
  if (!Platform.isWindows) return null;
  final now = DateTime.now();
  if (!refresh && now.difference(_cachedAt) < const Duration(seconds: 2)) return _cached;
  _cachedAt = now;
  final read = DynamicLibrary.open('winhttp.dll').lookupFunction<Int32 Function(Pointer<_IeProxyConfig>),
      int Function(Pointer<_IeProxyConfig>)>('WinHttpGetIEProxyConfigForCurrentUser');
  final free = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<Pointer<Void> Function(Pointer<Void>), Pointer<Void> Function(Pointer<Void>)>('GlobalFree');
  final config = calloc<_IeProxyConfig>();
  try {
    if (read(config) == 0) return _cached = null;
    final found = config.ref;
    // A PAC or WPAD lookup can override the static fallback per destination.
    // Do not present that fallback to the core as the effective Windows policy.
    _cached = found.autoDetect != 0 ||
            (found.autoConfigUrl != nullptr && found.autoConfigUrl.toDartString().isNotEmpty)
        ? null
        : (
            server: found.proxy == nullptr ? '' : found.proxy.toDartString(),
            bypass: found.proxyBypass == nullptr ? '' : found.proxyBypass.toDartString(),
          );
    for (final text in [found.autoConfigUrl, found.proxy, found.proxyBypass]) {
      if (text != nullptr) free(text.cast());
    }
    return _cached;
  } finally {
    calloc.free(config);
  }
}
