/// Backup & restore: document round trip, WebDAV config / client, and the
/// AppState side (replacing servers, tokens, settings, reconnecting).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/backup.dart';
import 'package:sealplayer/app/profile_store.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/emby/emby_client.dart';

import 'support/fake_emby.dart';

class _MemoryTokenStore implements TokenStore {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Records every WebDAV request (method, path, body) and serves scripted
/// status codes; unknown paths answer 404.
class _WebDavAdapter implements HttpClientAdapter {
  _WebDavAdapter({this.putStatus = 201});

  final int putStatus;
  // Existing collections answer MKCOL with 405, which the client tolerates.
  static const mkcolStatus = 405;
  final files = <String, String>{};
  final calls = <(String, String, String?)>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    String? body;
    if (requestStream != null) {
      final bytes = await requestStream
          .fold<List<int>>([], (acc, chunk) => acc..addAll(chunk));
      body = utf8.decode(bytes);
    }
    calls.add((options.method, options.uri.toString(), body));
    switch (options.method) {
      case 'MKCOL':
        return ResponseBody.fromString('', mkcolStatus);
      case 'PUT':
        if (putStatus < 300) files[options.uri.path] = body ?? '';
        return ResponseBody.fromString('', putStatus);
      case 'GET':
        final file = files[options.uri.path];
        if (file == null) return ResponseBody.fromString('missing', 404);
        return ResponseBody.fromString(file, 200);
    }
    return ResponseBody.fromString('', 400);
  }

  @override
  void close({bool force = false}) {}
}

WebDavBackupClient _client(WebDavBackupConfig config, _WebDavAdapter adapter) =>
    WebDavBackupClient(config, dio: Dio()..httpClientAdapter = adapter);

ServerProfile _profile(String id, {bool private = false}) => ServerProfile(
      id: id,
      displayName: 'Server $id',
      serverUrl: 'http://$id.test',
      username: 'alice',
      userId: 'user-$id',
      note: 'note',
      enabledLibraryIds: const ['lib1'],
      routes: [ServerRoute(id: 'r1', name: 'LAN', url: 'http://10.0.0.$id')],
      isPrivate: private,
      lastUsedAt: DateTime.utc(2026, 9, 1),
    );

void main() {
  group('AppBackup', () {
    test('round trips servers, tokens and optional preferences', () {
      final backup = AppBackup(
        createdAt: DateTime.utc(2026, 9, 19, 10, 30),
        servers: [
          BackupServer(profile: _profile('a', private: true), token: 'tok-a'),
          BackupServer(profile: _profile('b')),
        ],
        preferences: const AppPreferences(
          backupSettings: true,
          recommendFilter: 'R',
          backupWebDav: WebDavBackupConfig(
            serverAddress: 'https://dav.test',
            username: 'u',
            password: 'p',
          ),
        ),
      );
      final restored = AppBackup.decode(backup.encode());
      expect(restored.createdAt, DateTime.utc(2026, 9, 19, 10, 30));
      expect(restored.servers, hasLength(2));
      final a = restored.servers.first;
      expect(a.token, 'tok-a');
      expect(a.profile.id, 'a');
      expect(a.profile.isPrivate, isTrue);
      expect(a.profile.routes.single.url, 'http://10.0.0.a');
      expect(a.profile.enabledLibraryIds, ['lib1']);
      expect(restored.servers.last.token, isNull);
      expect(restored.preferences?.recommendFilter, 'R');
      expect(restored.preferences?.backupWebDav.password, 'p');

      final withoutSettings = AppBackup.decode(
        AppBackup(createdAt: DateTime.now(), servers: const []).encode(),
      );
      expect(withoutSettings.preferences, isNull);
      expect(withoutSettings.servers, isEmpty);
    });

    test('rejects documents that are not backups', () {
      expect(() => AppBackup.decode('nope'), throwsFormatException);
      expect(() => AppBackup.decode('{"a":1}'), throwsFormatException);
      expect(
        () => AppBackup.decode(
            '{"format":"sealPlayer-backup","version":99,"servers":[]}'),
        throwsFormatException,
      );
    });

    test('file names carry the timestamp', () {
      expect(
        AppBackup.fileNameFor(DateTime(2026, 9, 19, 8, 5, 3)),
        'sealPlayerBackup-20260919-080503.json',
      );
    });
  });

  group('WebDavBackupConfig', () {
    test('validates address and file path', () {
      expect(const WebDavBackupConfig().validate(),
          WebDavConfigError.missingAddress);
      expect(
        const WebDavBackupConfig(serverAddress: 'dav.test').validate(),
        WebDavConfigError.invalidAddress,
      );
      expect(
        const WebDavBackupConfig(serverAddress: 'ftp://dav.test').validate(),
        WebDavConfigError.invalidAddress,
      );
      // Plain HTTP would send the Basic credentials in the clear: it must be
      // rejected with an explicit error instead of being accepted.
      expect(
        const WebDavBackupConfig(serverAddress: 'http://dav.test').validate(),
        WebDavConfigError.insecureScheme,
      );
      expect(
        const WebDavBackupConfig(
                serverAddress: 'HTTP://dav.test/dav', filePath: '/b.json')
            .validate(),
        WebDavConfigError.insecureScheme,
      );
      expect(
        const WebDavBackupConfig(
                serverAddress: 'https://dav.test', filePath: ' ')
            .validate(),
        WebDavConfigError.missingFilePath,
      );
      expect(
        const WebDavBackupConfig(serverAddress: 'https://dav.test').validate(),
        isNull,
      );
    });

    test('joins the server address with the file path', () {
      expect(
        const WebDavBackupConfig(
          serverAddress: 'https://dav.test:8443/remote.php/dav/',
          filePath: '/sealPlayer/backup.json',
        ).fileUri.toString(),
        'https://dav.test:8443/remote.php/dav/sealPlayer/backup.json',
      );
      expect(
        const WebDavBackupConfig(
          serverAddress: 'http://dav.test',
          filePath: 'backup.json',
        ).fileUri.toString(),
        'http://dav.test/backup.json',
      );
    });
  });

  group('WebDavBackupClient', () {
    const config = WebDavBackupConfig(
      serverAddress: 'https://dav.test/dav',
      username: 'alice',
      password: 's3cret',
      filePath: '/sealPlayer/sealPlayerBackup.json',
    );

    test('creates parent collections then PUTs with basic auth', () async {
      final adapter = _WebDavAdapter();
      await _client(config, adapter).upload('{"x":1}');
      expect(adapter.calls.map((c) => '${c.$1} ${c.$2}'), [
        'MKCOL https://dav.test/dav/sealPlayer',
        'PUT https://dav.test/dav/sealPlayer/sealPlayerBackup.json',
      ]);
      expect(adapter.calls.last.$3, '{"x":1}');
      expect(adapter.files['/dav/sealPlayer/sealPlayerBackup.json'], '{"x":1}');

      final dio = Dio()..httpClientAdapter = adapter;
      WebDavBackupClient(config, dio: dio);
      expect(
        dio.options.headers['Authorization'],
        'Basic ${base64Encode(utf8.encode('alice:s3cret'))}',
      );
    });

    test('downloads the file back and surfaces missing / rejected', () async {
      final adapter = _WebDavAdapter();
      final client = _client(config, adapter);
      await expectLater(
        client.download(),
        throwsA(
            isA<WebDavException>().having((e) => e.statusCode, 'status', 404)),
      );
      await client.upload('payload');
      expect(await client.download(), 'payload');

      final rejected = _WebDavAdapter(putStatus: 401);
      await expectLater(
        _client(config, rejected).upload('x'),
        throwsA(
            isA<WebDavException>().having((e) => e.statusCode, 'status', 401)),
      );
    });
  });

  test('real HTTP round trip through a loopback WebDAV server', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final files = <String, String>{};
    final log = <String>[];
    server.listen((request) async {
      log.add('${request.method} ${request.uri.path} '
          '${request.headers.value('authorization')}');
      switch (request.method) {
        case 'MKCOL':
          request.response.statusCode = 405;
        case 'PUT':
          files[request.uri.path] = await utf8.decodeStream(request);
          request.response.statusCode = 201;
        case 'GET':
          final body = files[request.uri.path];
          request.response.statusCode = body == null ? 404 : 200;
          if (body != null) request.response.write(body);
        default:
          request.response.statusCode = 400;
      }
      await request.response.close();
    });
    final client = WebDavBackupClient(WebDavBackupConfig(
      serverAddress: 'http://127.0.0.1:${server.port}/dav',
      username: 'alice',
      password: 'pw',
      filePath: '/sealPlayer/b.json',
    ));
    await client.upload('{"ok":true}');
    expect(await client.download(), '{"ok":true}');
    final auth = 'Basic ${base64Encode(utf8.encode('alice:pw'))}';
    expect(log, [
      'MKCOL /dav/sealPlayer $auth',
      'PUT /dav/sealPlayer/b.json $auth',
      'GET /dav/sealPlayer/b.json $auth',
    ]);
  });

  group('AppState backup & restore', () {
    late Directory directory;
    late Box<dynamic> stateBox;
    late Box<dynamic> cacheBox;
    late _MemoryTokenStore tokens;
    late ProfileStore store;

    setUp(() async {
      directory =
          await Directory.systemTemp.createTemp('sealplayer_backup_test_');
      Hive.init(directory.path);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      stateBox = await Hive.openBox<dynamic>('state_$suffix');
      cacheBox = await Hive.openBox<dynamic>('cache_$suffix');
      tokens = _MemoryTokenStore();
      store = ProfileStore.forTesting(
        state: stateBox,
        cache: cacheBox,
        tokenStore: tokens,
      );
    });

    tearDown(() async {
      await stateBox.close();
      await cacheBox.close();
      await directory.delete(recursive: true);
    });

    AppState makeState(List<ServerProfile> profiles,
        {AppPreferences preferences =
            const AppPreferences(dataCacheEnabled: false)}) {
      final adapter = StubHttpAdapter((_) => emptyItems());
      final state = AppState.test(
        store: store,
        preferences: preferences,
        sessions: [
          for (final profile in profiles)
            ServerSession(
              profile: profile,
              status: ServerSessionStatus.online,
              client: stubClient(adapter, server: profile.serverUrl),
            ),
        ],
      );
      state.routeProbe = (_) async => true;
      state.credentialsCheck = (_) async {};
      return state;
    }

    test('createBackup carries tokens and settings only when enabled',
        () async {
      final old = _profile('old');
      tokens.values[old.tokenKey] = 'tok-old';
      final state = makeState([old]);
      final plain = await state.createBackup();
      expect(plain.servers.single.token, 'tok-old');
      expect(plain.preferences, isNull);

      await state
          .updatePreferences(state.preferences.copyWith(backupSettings: true));
      final full = await state.createBackup();
      expect(full.preferences?.backupSettings, isTrue);
    });

    test('restoreBackup replaces servers, tokens and settings', () async {
      final old = _profile('old');
      tokens.values[old.tokenKey] = 'tok-old';
      await store.putCache('old|home', {'x': 1});
      final state = makeState([old]);

      await state.restoreBackup(AppBackup(
        createdAt: DateTime.now(),
        servers: [
          BackupServer(profile: _profile('a'), token: 'tok-a'),
          BackupServer(profile: _profile('b')),
        ],
        preferences: const AppPreferences(
          dataCacheEnabled: false,
          recommendFilter: 'Horror',
        ),
      ));

      expect(state.sessions.map((s) => s.profile.id), ['a', 'b']);
      expect(state.activeServerId, 'a');
      expect(tokens.values, {_profile('a').tokenKey: 'tok-a'});
      expect(
          store.readCache('old|home', maxAge: const Duration(days: 1)), isNull);
      expect((await store.loadProfiles()).map((p) => p.id), ['a', 'b']);
      expect(store.activeProfileId, 'a');
      expect(store.loadPreferences().recommendFilter, 'Horror');
      expect(state.preferences.recommendFilter, 'Horror');
      // The server with a token reconnected; the one without needs a login.
      expect(state.sessionFor('a')!.status, ServerSessionStatus.online);
      expect(state.sessionFor('b')!.status, ServerSessionStatus.reauthRequired);
    });

    test('a token the server rejects leaves the session needing login',
        () async {
      final state = makeState([])
        ..credentialsCheck =
            (_) async => throw EmbyApiException('nope', statusCode: 401);
      await state.restoreBackup(AppBackup(
        createdAt: DateTime.now(),
        servers: [BackupServer(profile: _profile('a'), token: 'stale')],
      ));
      expect(state.sessionFor('a')!.status, ServerSessionStatus.reauthRequired);
      expect(state.sessionFor('a')!.client, isNull);
    });

    test('local file and WebDAV round trips go through AppState', () async {
      final a = _profile('a');
      tokens.values[a.tokenKey] = 'tok-a';
      final state = makeState(
        [a],
        preferences: const AppPreferences(
          dataCacheEnabled: false,
          backupWebDav: WebDavBackupConfig(serverAddress: 'https://dav.test'),
        ),
      );
      final adapter = _WebDavAdapter();
      state.webDavClientFactory = (config, _) => _client(config, adapter);

      final path = '${directory.path}${Platform.pathSeparator}backup.json';
      await state.backupToFile(path);
      expect(
          AppBackup.decode(await File(path).readAsString())
              .servers
              .single
              .token,
          'tok-a');
      await state.backupToWebDav();
      expect(adapter.files.keys, ['/sealPlayer/sealPlayerBackup.json']);

      // Restore from each source onto an emptied state.
      final fresh = makeState([]);
      await fresh.restoreFromFile(path);
      expect(fresh.sessions.single.profile.id, 'a');

      final viaDav = makeState(
        [],
        preferences: const AppPreferences(
          dataCacheEnabled: false,
          backupWebDav: WebDavBackupConfig(serverAddress: 'https://dav.test'),
        ),
      )..webDavClientFactory = (config, _) => _client(config, adapter);
      await viaDav.restoreFromWebDav();
      expect(viaDav.sessions.single.profile.id, 'a');
      expect(viaDav.sessions.single.status, ServerSessionStatus.online);

      await expectLater(
        fresh.restoreFromFile('${directory.path}/missing.json'),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
