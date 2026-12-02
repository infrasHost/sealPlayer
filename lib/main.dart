import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_udid/flutter_udid.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/log/app_log.dart';
import 'core/net/proxy.dart';
import 'core/net/network_boot.dart';
import 'core/net/network_profile.dart';
import 'features/settings/network_setup.dart';
import 'core/servers/servers.dart';
import 'core/storage/app_storage.dart';
import 'core/storage/secret.dart';
import 'core/storage/network_snapshot.dart';
import 'player/playback_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = (await getApplicationSupportDirectory()).path;
  AppLog.init(support);
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    AppLog.error('flutter error', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.error('uncaught error', error, stack);
    return true;
  };
  publishCore(null);
  HttpOverrides.global = SealHttpOverrides();
  final storage = await openStorage(support);
  AppLog.info('started, data in $support');
  final deviceId = await _deviceId(storage.state);
  var generation = 0;
  NetworkBoot? owner;
  // Runs again after a restore: a scope with a new key drops every provider and page, and the
  // new one reads the restored data.
  Future<void> start() async {
    await owner?.shutdown();
    const store = FlutterSecureStorage();
    final snapshot = NetworkSnapshot(Directory('$support/network'));
    final boot = NetworkBoot(
      storage.state,
      () async {
        final saved = await snapshot.read();
        if (saved != null) return saved;
        final legacy = await store.read(key: profileStorageKey);
        if (legacy != null) {
          NetworkProfile.decode(legacy);
          await snapshot.write(legacy);
          await store.delete(key: profileStorageKey);
        }
        return legacy;
      },
      snapshot.write,
      Directory(support),
      isPlaying: () => PlaybackSession.active?.finished == false,
    );
    owner = boot;
    final secrets = Map.of(await store.readAll())..remove(profileStorageKey);
    final tokens = tokensFrom(secrets);
    if (kDebugMode) _debugSignIn(storage.state, tokens);
    runApp(
      ProviderScope(
        key: ValueKey(generation++),
        // Pages show their own error with a retry button; silent retries would hide it.
        retry: (retryCount, error) => null,
        overrides: [
          deviceIdProvider.overrideWithValue(deviceId),
          initialTokensProvider.overrideWithValue(tokens),
          initialSecretsProvider.overrideWithValue(secrets),
          supportDirProvider.overrideWithValue(support),
          stateBoxProvider.overrideWithValue(storage.state),
          cacheBoxProvider.overrideWithValue(storage.cache),
          restartAppProvider.overrideWithValue(start),
          networkBootProvider.overrideWithValue(boot),
        ],
        child: NetworkGate(boot: boot, child: const SealApp()),
      ),
    );
    unawaited(boot.load());
  }

  await start();
}

/// The machine's hardware id, so a reinstall is the same device to the server.
Future<String> _deviceId(Box<Object?> state) async {
  try {
    return await FlutterUdid.consistentUdid;
  } on Object catch (error, stack) {
    AppLog.error(
      'hardware id unavailable, using a stored random id',
      error,
      stack,
    );
    final stored = state.get('deviceId');
    if (stored is String) return stored;
    final id = randomDeviceId();
    await state.put('deviceId', id);
    return id;
  }
}

/// Debug builds only: `SEAL_DEBUG_SERVER=url|userId|token` signs in for this run, so manual
/// checks need no typed password. The token is kept in memory, not in secure storage.
void _debugSignIn(Box<Object?> state, Map<String, String> tokens) {
  final parts = Platform.environment['SEAL_DEBUG_SERVER']?.split('|');
  if (parts == null || parts.length != 3) return;
  const id = 'debug';
  tokens[id] = parts[2];
  final saved = state.get('servers');
  state.put(
    'servers',
    jsonEncode([
      // Servers the developer signed in to by hand stay.
      if (saved is String)
        for (final server in jsonDecode(saved) as List<dynamic>)
          if ((server as Map<String, dynamic>)['id'] != id) server,
      Server(
        id: id,
        name: 'Debug',
        username: 'debug',
        userId: parts[1],
        routes: [ServerRoute(name: '', url: parts[0])],
      ).toJson(),
    ]),
  );
  state.put('currentServer', id);
}
