// Throwaway UI-evidence entry for Windows home-page screenshots.
// Runs the real SealApp against in-memory Hive, a loopback fake Emby and the real
// loopback network core (direct mode). Adds no app behaviour.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as p;

import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/secret.dart';
import 'package:sealplayer2/features/settings/network_setup.dart';

import 'fake_emby.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // This native test fixture must never write to the installed app's vault.
  // ignore: invalid_use_of_visible_for_testing_member
  FlutterSecureStorage.setMockInitialValues({});
  final support = await Directory.systemTemp.createTemp('seal-ui1-');
  final fake = await FakeEmby.start();
  final server = Server(
    id: 'ui1:user-1',
    name: 'Seal Test Server',
    username: 'ui1',
    userId: 'user-1',
    routes: [ServerRoute(name: 'Loopback fixture', url: fake.baseUrl)],
  );

  // In-memory boxes: the empty byte list opens Hive's memory backend.
  Hive.init(p.join(support.path, 'hive'));
  final state = await Hive.openBox<Object?>(
    'state',
    bytes: Uint8List(0),
  );
  final cache = await Hive.openBox<Object?>(
    'cache',
    bytes: Uint8List(0),
  );
  final saved = [server];
  if (const bool.fromEnvironment('UI2_ACCOUNTS')) {
    final second = await FakeEmby.start();
    saved.add(Server(id: 'archive:user-1', name: 'Archive', username: 'viewer', userId: 'user-1',
      routes: [ServerRoute(name: 'Archive fixture', url: second.baseUrl)]));
  }
  await state.put('servers', jsonEncode([for (final account in saved) account.toJson()]));
  await state.put('currentServer', server.id);
  await state.put('locale', Platform.environment['SEAL_FIXTURE_LOCALE'] == 'zh' ? 'zh' : 'en');
  await state.put('screenshotDir', r'C:\Fixture\Screenshots');
  final setup = Platform.environment['SEAL_FIXTURE_SETUP'] == '1';
  if (setup) {
    await state.putAll({'proxy.mode': 'manual', 'proxy.address': '127.0.0.1:9'});
  }

  publishCore(null);
  HttpOverrides.global = SealHttpOverrides();
  final boot = NetworkBoot(
    state,
    () async => setup ? null : NetworkProfile(NetworkMode.direct).encode(),
    (_) async {},
    support,
    isPlaying: () => false,
  );

  runApp(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        deviceIdProvider.overrideWithValue('ui1-device'),
        initialTokensProvider.overrideWithValue({for (final account in saved) account.id: 'fixture-${account.id}'}),
        initialSecretsProvider.overrideWithValue(const {}),
        supportDirProvider.overrideWithValue(support.path),
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        restartAppProvider.overrideWithValue(() async {}),
        networkBootProvider.overrideWithValue(boot),
      ],
      child: NetworkGate(boot: boot, child: const SealApp()),
    ),
  );
  unawaited(boot.load());

  var frames = 0;
  void tick() {
    frames++;
    stdout.writeln('[ui1] frame $frames');
    if (frames < 6) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tick());
    }
  }

  WidgetsBinding.instance.addPostFrameCallback((_) => tick());
}
