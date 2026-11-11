/// Trakt account sync (reference: 支持Trakt同步 / 将标记为已观看状态同步至
/// Trakt).
///
/// The service owns the OAuth device-code login, keeps the issued tokens in
/// the secure storage and pushes watched states into the account's history.
library;

import 'dart:convert';

import '../app/app_preferences.dart';
import '../app/proxy_config.dart';
import '../emby/models/base_item.dart';
import 'trakt_client.dart';

/// Storage for the Trakt OAuth tokens.
///
/// The tokens are secrets, so they live in the OS keychain rather than in the
/// plain preferences.
abstract interface class TraktTokenStorage {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// Login state of the Trakt account.
class TraktStatus {
  const TraktStatus({
    this.connected = false,
    this.username = '',
    this.reauthRequired = false,
  });

  final bool connected;
  final String username;

  /// True when a token refresh failed: the account is signed out locally and
  /// the user has to sign in again. Lets the UI tell "never signed in" apart
  /// from "session expired".
  final bool reauthRequired;

  TraktStatus copyWith({
    bool? connected,
    String? username,
    bool? reauthRequired,
  }) =>
      TraktStatus(
        connected: connected ?? this.connected,
        username: username ?? this.username,
        reauthRequired: reauthRequired ?? this.reauthRequired,
      );
}

/// Thrown when a watched item cannot be mapped onto a Trakt id.
class TraktMappingException implements Exception {
  TraktMappingException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Drives the Trakt login and the watched-state push.
class TraktService {
  TraktService({
    required this.storage,
    required this.preferences,
    NetworkPreferences Function()? network,
    TraktClient Function(TraktPreferences preferences, NetworkPreferences network)?
        clientFactory,
  })  : _network = network ?? (() => const NetworkPreferences()),
        _clientFactory = clientFactory ??
            ((prefs, net) => TraktClient(
                  proxy: ProxySettings.fromPreferences(net),
                  ignoreCertificateErrors: net.ignoreCertificateErrors,
                ));

  final TraktTokenStorage storage;

  /// Read lazily so credential changes apply without a restart.
  final TraktPreferences Function() preferences;
  final NetworkPreferences Function() _network;
  final TraktClient Function(TraktPreferences, NetworkPreferences) _clientFactory;

  TraktTokens? _tokens;
  String _username = '';
  TraktDeviceCode? _pending;
  bool _reauthRequired = false;

  /// Whether an account is signed in.
  TraktStatus get status => TraktStatus(
        connected: _tokens != null,
        username: _username,
        reauthRequired: _reauthRequired,
      );

  /// Restore the tokens saved by a previous run. Expired tokens are refreshed
  /// right away so the first push does not silently fail.
  Future<void> load() async {
    final raw = await storage.read();
    if (raw == null || raw.isEmpty) return;
    try {
      _tokens = TraktTokens.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      _tokens = null;
      await storage.delete();
      return;
    }
    if (_tokens?.expired ?? false) {
      final prefs = preferences();
      await _refreshTokens(
        _clientFactory(prefs, _network()),
        prefs.clientId.trim(),
      );
    }
  }

  /// Step 1 of the login: ask Trakt for a code the user confirms in a browser.
  Future<TraktDeviceCode> beginSignIn() async {
    final prefs = preferences();
    if (prefs.clientId.trim().isEmpty) {
      throw TraktException('trakt client id is missing');
    }
    final code = await _clientFactory(prefs, _network()).requestDeviceCode(
          clientId: prefs.clientId.trim(),
        );
    _pending = code;
    return code;
  }

  /// Step 2 of the login: poll once for the token.
  ///
  /// On success the tokens are persisted and the account name is fetched.
  Future<TraktPollResult> pollSignIn() async {
    final pending = _pending;
    if (pending == null) return TraktPollResult.expired;
    final prefs = preferences();
    final client = _clientFactory(prefs, _network());
    final poll = await client.pollForToken(
      clientId: prefs.clientId.trim(),
      deviceCode: pending.deviceCode,
    );
    if (poll.result != TraktPollResult.granted) return poll.result;

    final tokens = poll.tokens!;
    _tokens = tokens;
    _reauthRequired = false;
    await storage.write(jsonEncode(tokens.toJson()));
    _pending = null;
    try {
      final user = await client.getUser(
        clientId: prefs.clientId.trim(),
        tokens: tokens,
      );
      _username = user.username;
    } catch (_) {
      // The account name is decoration; the login itself succeeded.
      _username = '';
    }
    return TraktPollResult.granted;
  }

  /// Forget the pending device code (the user cancelled the login).
  void cancelSignIn() => _pending = null;

  /// Sign out: revoke the token and drop it from the secure storage.
  Future<void> signOut() async {
    final tokens = _tokens;
    final prefs = preferences();
    if (tokens != null && prefs.clientId.trim().isNotEmpty) {
      try {
        await _clientFactory(prefs, _network()).revoke(
              clientId: prefs.clientId.trim(),
              tokens: tokens,
            );
      } catch (_) {
        // A failed revoke must not keep the user signed in locally.
      }
    }
    _tokens = null;
    _username = '';
    _pending = null;
    _reauthRequired = false;
    await storage.delete();
  }

  /// Refresh the stored tokens, persist the new ones and keep the status in
  /// sync. Returns null when there is nothing to refresh or the refresh
  /// failed (in which case the account is signed out locally and flagged as
  /// requiring a new sign-in).
  Future<TraktTokens?> _refreshTokens(
    TraktClient client,
    String clientId,
  ) async {
    final current = _tokens;
    if (current == null) return null;
    if (current.refreshToken.isEmpty) {
      await _markReauthRequired();
      return null;
    }
    try {
      final fresh = await client.refreshTokens(
        clientId: clientId,
        refreshToken: current.refreshToken,
      );
      _tokens = fresh;
      _reauthRequired = false;
      await storage.write(jsonEncode(fresh.toJson()));
      return fresh;
    } catch (_) {
      await _markReauthRequired();
      return null;
    }
  }

  /// Drop the tokens and surface "needs re-auth" through [status].
  Future<void> _markReauthRequired() async {
    _tokens = null;
    _username = '';
    _pending = null;
    _reauthRequired = true;
    await storage.delete();
  }

  /// Returns non-expired tokens, refreshing them first when necessary.
  Future<TraktTokens?> _freshTokens(
    TraktClient client,
    String clientId,
  ) async {
    final current = _tokens;
    if (current == null) return null;
    if (!current.expired) return current;
    return _refreshTokens(client, clientId);
  }

  /// Mark an item as watched in the account's history.
  ///
  /// Returns false when the item cannot be mapped onto a Trakt id or the push
  /// was not possible (not signed in, sync disabled, network error).
  Future<bool> pushWatched(BaseItem item, {DateTime? watchedAt}) async {
    final prefs = preferences();
    if (!prefs.enabled) return false;
    final entry = buildHistoryEntry(item, watchedAt: watchedAt);
    if (entry == null) return false;
    final client = _clientFactory(prefs, _network());
    final clientId = prefs.clientId.trim();

    // Refresh proactively when the stored access token has expired, otherwise
    // Trakt answers 401 forever and the sync silently stops working.
    final initial = await _freshTokens(client, clientId);
    if (initial == null) return false;

    Future<bool> send(TraktTokens active) async {
      final result = await client.addHistory(
        clientId: clientId,
        tokens: active,
        entry: entry,
      );
      // Trakt answers with 2xx even when it could not resolve the id.
      return result.ok;
    }

    try {
      return await send(initial);
    } on TraktException catch (error) {
      if (error.statusCode != 401) return false;
      // The token may have been revoked server-side: refresh once and retry.
      final refreshed = await _refreshTokens(client, clientId);
      if (refreshed == null) return false;
      try {
        return await send(refreshed);
      } on TraktException {
        return false;
      }
    }
  }

  /// Map an Emby item onto a `sync/history` entry.
  ///
  /// Returns null when the item has no usable external id.
  static TraktHistoryEntry? buildHistoryEntry(
    BaseItem item, {
    DateTime? watchedAt,
  }) {
    final ids = traktIds(item.providerIds);
    if (ids.isEmpty) return null;
    switch (item.type) {
      case 'Movie':
        return TraktHistoryEntry(
          kind: 'movies',
          ids: ids,
          watchedAt: watchedAt,
        );
      case 'Series':
        return TraktHistoryEntry(
          kind: 'shows',
          ids: ids,
          watchedAt: watchedAt,
        );
      case 'Episode':
        // Trakt matches episodes by their own ids; the show id and the
        // season / episode number are not needed.
        return TraktHistoryEntry(
          kind: 'episodes',
          ids: ids,
          watchedAt: watchedAt,
        );
      default:
        return null;
    }
  }

  /// Translate Emby's `ProviderIds` into Trakt's id keys.
  static Map<String, String> traktIds(Map<String, String> providerIds) {
    const mapping = {
      'imdb': 'Imdb',
      'tmdb': 'Tmdb',
      'tvdb': 'Tvdb',
      'trakt': 'Trakt',
    };
    final result = <String, String>{};
    for (final entry in mapping.entries) {
      for (final source in _providerKeyVariants(entry.value)) {
        final value = providerIds[source];
        if (value != null && value.trim().isNotEmpty) {
          result[entry.key] = value.trim();
          break;
        }
      }
    }
    return result;
  }

  /// Emby servers spell the same provider differently.
  static List<String> _providerKeyVariants(String key) => switch (key) {
        'Imdb' => const ['Imdb', 'IMDB', 'imdb'],
        'Tmdb' => const ['Tmdb', 'TMDB', 'TheMovieDb', 'themoviedb'],
        'Tvdb' => const ['Tvdb', 'TVDB', 'tvdb'],
        'Trakt' => const ['Trakt', 'trakt'],
        _ => [key],
      };
}
