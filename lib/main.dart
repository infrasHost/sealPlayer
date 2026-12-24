import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/log/app_log.dart';
import 'core/net/proxy.dart';
import 'core/net/network_boot.dart';
import 'core/net/network_profile.dart';
import 'features/settings/network_setup.dart';
import 'features/settings/update_windows.dart';
import 'features/startup/startup.dart';
import 'core/servers/servers.dart';
import 'core/storage/app_storage.dart';
import 'core/storage/library_prefs.dart';
import 'core/widgets/image_cache.dart';
import 'core/storage/device_id.dart';
import 'core/storage/secret.dart';
import 'core/storage/network_snapshot.dart';
import 'player/playback_session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
  runApp(const Startup(initialize: _initialize));
}

bool isPlaying() {
  final session = PlaybackSession.active;
  return session != null && !session.finished && session.error == null;
}

Future<Widget> _initialize() async {
  final support = (await getApplicationSupportDirectory()).path;
  AppLog.init(support);
  final storage = await openStorage(support);
  final lifetime = prefImageDays.read(storage.state);
  if (lifetime > 0) {
    unawaited(
      imageCacheBytes(
        Directory(imageCacheDir),
        expireDays: lifetime,
      ).then<void>(
        (_) {},
        onError: (Object error) => AppLog.error('Image cleanup', error),
      ),
    );
  }
  decodeSavedServers(storage.state.get('servers'));
  AppLog.info('started, data in $support');
  const store = FlutterSecureStorage();
  final (deviceId, secrets) = await (
    deviceIdFor(storage.state),
    readStartupSecrets(support, store.readAll),
  ).wait;
  final legacy = secrets.remove(profileStorageKey);
  final tokens = tokensFrom(secrets);
  if (kDebugMode) _debugSignIn(storage.state, tokens);
  final snapshot = NetworkSnapshot(Directory('$support/network'));
  final boot = NetworkBoot(
    storage.state,
    () => readStartupProfile(snapshot, storage.state, legacy),
    snapshot.write,
    Directory(support),
    isPlaying: isPlaying,
  );
  Future<void> restart() async {
    try {
      await boot.shutdown();
    } finally {
      runApp(Startup(key: UniqueKey(), initialize: _initialize));
    }
  }

  unawaited(boot.load());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    confirmPortableStartup().ignore();
  });
  return ProviderScope(
    retry: (retryCount, error) => null,
    overrides: [
      deviceIdProvider.overrideWithValue(deviceId),
      initialTokensProvider.overrideWithValue(tokens),
      initialSecretsProvider.overrideWithValue(secrets),
      supportDirProvider.overrideWithValue(support),
      stateBoxProvider.overrideWithValue(storage.state),
      cacheBoxProvider.overrideWithValue(storage.cache),
      restartAppProvider.overrideWithValue(restart),
      networkBootProvider.overrideWith((ref) {
        ref.onDispose(boot.dispose);
        return boot;
      }),
    ],
    child: NetworkGate(boot: boot, child: const SealApp()),
  );
}

Future<String?> readStartupProfile(
  NetworkSnapshot snapshot,
  Box<Object?> state,
  String? legacy,
) async {
  const migratedKey = 'mihomo.legacyMigrated';
  final saved = await snapshot.read();
  if (legacy == null) return saved;
  final migrated = state.get(migratedKey) == true;
  final current = migrated ? saved : saved ?? legacy;
  if (current != null) NetworkProfile.decode(current);
  if (!migrated) {
    if (saved == null) await snapshot.write(legacy);
    await state.put(migratedKey, true);
  }
  try {
    await const FlutterSecureStorage().delete(key: profileStorageKey);
  } on Object catch (error) {
    // The marker prevents replay. Retry cleanup on the next startup.
    AppLog.error('Legacy network settings cleanup', error);
  }
  return current;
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
