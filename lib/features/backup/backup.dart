// Backup and restore: the servers with their sign-ins, the settings, and the keys of the
// online services, in one zip that a password can encrypt. Local records (sync queues,
// danmaku matches, the version picked per item) are not part of it.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';

import '../../core/net/network_profile.dart' show profileStorageKey;
import '../../core/net/business_http.dart';
import '../../core/servers/servers.dart';
import '../../core/storage/pref.dart';
import '../../core/storage/secret.dart';
import '../../core/storage/watch_history.dart' show watchHistoryPrefix;
import '../seerr/seerr_client.dart';

const backupFileName = 'sealplayer-backup.zip';
const _format = 'sealplayer2-backup';
const _entry = 'backup.json';
const _tokenPrefix = 'token.';
const _secretPrefix = 'secret.';

/// The mihomo profile lives in secure storage outside [secretPrefix], and its state-box keys
/// describe this machine's network: another machine's copy would not apply here.
const _mihomoPrefix = 'mihomo.';

/// The WebDAV folder the backup file is kept in.
final prefWebdavUrl = Pref<String>('webdav.url', '');
final prefWebdavUser = Pref<String>('webdav.user', '');
final secretWebdavPassword = Secret('webdav.password');

/// Whether a state-box key is a setting. The rest is this install's identity, the servers
/// (backed up as their own part), local records, and this machine's network state.
///
/// A manual proxy address is a setting only while it carries no sign-in: a password in it
/// belongs to the machine that typed it.
bool isSetting(String key, [Object? value]) =>
    !seerrStoragePrefixes.any(key.startsWith) &&
    !const {'servers', 'currentServer', 'deviceId', 'trakt.queue', 'simkl.queue', 'wetrakr.queue', 'net.ignoreCertificates'}.contains(key) &&
    // Paths and device IDs belong to this installation, including on older imports.
    !const {'screenshotDir', 'player.diskDir', 'video.adapter', 'audio.device', 'subtitleFontsDir', 'sub.fontsDir'}.contains(key) &&
    !key.startsWith('search.history.') &&
    !key.startsWith('library.tab.') &&
    !key.startsWith('watchHistory.') &&
    !key.startsWith('downloads.') &&
    !key.startsWith('offline.') &&
    !key.startsWith('danmaku.match.') &&
    !key.startsWith('version.') &&
    !key.startsWith(_mihomoPrefix) &&
    (key != 'proxy.address' || value == null || value is String && !value.contains('@'));

enum BackupError { passwordNeeded, wrongPassword, invalid, newer }

class BackupException implements Exception {
  const BackupException(this.error);
  final BackupError error;

  @override
  String toString() => 'BackupException(${error.name})';
}

/// Everything a backup holds. [secure] is the content of the credential store.
Map<String, Object?> collectBackup(Box<Object?> state, Map<String, String> secure, {DateTime? now}) {
  final servers = state.get('servers');
  Map<String, String> under(String prefix) => {
        for (final entry in secure.entries)
          if (entry.key.startsWith(prefix))
            entry.key.substring(prefix.length): entry.value,
      };
  return {
    'format': _format,
    'version': 1,
    'createdAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'app': appVersion,
    'servers': servers is String ? jsonDecode(servers) : const <Object?>[],
    'currentServer': state.get('currentServer'),
    'tokens': under(_tokenPrefix),
    'settings': {
      for (final key in state.keys)
        if (key is String && isSetting(key, state.get(key))) key: state.get(key),
    },
    'secrets': under(_secretPrefix),
  };
}

/// The backup file: a zip holding one JSON document, AES-encrypted when [password] is given.
Uint8List encodeBackup(Map<String, Object?> data, {String password = ''}) => ZipEncoder(
      password: password.isEmpty ? null : password,
    ).encodeBytes(Archive()..addFile(ArchiveFile.string(_entry, jsonEncode(data))));

/// Reads a file made by [encodeBackup] and checks that this version can restore it.
/// Throws [BackupException].
Map<String, Object?> decodeBackup(List<int> bytes, {String password = ''}) {
  // Bit 0 of the first entry's flags says the entry is encrypted.
  final encrypted = bytes.length > 7 && bytes[0] == 0x50 && bytes[1] == 0x4b && bytes[6] & 1 == 1;
  if (encrypted && password.isEmpty) throw const BackupException(BackupError.passwordNeeded);
  Object? data;
  try {
    final file = ZipDecoder().decodeBytes(bytes, password: password.isEmpty ? null : password).findFile(_entry);
    data = file == null ? null : jsonDecode(utf8.decode(file.content));
  } on ArchivePasswordException {
    throw const BackupException(BackupError.wrongPassword);
  } on Object {
    throw const BackupException(BackupError.invalid);
  }
  if (data is! Map<String, dynamic> || data['format'] != _format) {
    throw const BackupException(BackupError.invalid);
  }
  final version = data['version'];
  if (version is! int || version < 1) throw const BackupException(BackupError.invalid);
  if (version > 1) throw const BackupException(BackupError.newer);
  final servers = data['servers'];
  if (servers != null && servers is! List) throw const BackupException(BackupError.invalid);
  final currentServer = data['currentServer'];
  if (currentServer != null && currentServer is! String) {
    throw const BackupException(BackupError.invalid);
  }
  for (final key in const ['tokens', 'secrets']) {
    final map = data[key];
    if (map == null) continue;
    if (map is! Map || map.entries.any((e) => e.key is! String || e.value is! String)) {
      throw const BackupException(BackupError.invalid);
    }
  }
  final settings = data['settings'];
  if (settings != null && (settings is! Map || settings.keys.any((k) => k is! String))) {
    throw const BackupException(BackupError.invalid);
  }
  try {
    // A server entry the app cannot read would stop it from starting, so check before writing.
    for (final server in servers as List<dynamic>? ?? const []) {
      if (Server.fromJson(server as Map<String, dynamic>).routes.isEmpty) throw const FormatException();
    }
  } on Object {
    throw const BackupException(BackupError.invalid);
  }
  return data;
}

/// Replaces each part that [data] holds: servers and sign-ins, settings, keys. The app must be
/// restarted afterwards, because everything on screen was read before.
Future<void> restoreBackup(
  Map<String, Object?> data,
  Box<Object?> state,
  FlutterSecureStorage storage, {
  Future<void> Function()? commit,
}) {
  Future<void> restore() => _restore(data, state, storage, commit);
  return data['servers'] is List ? SeerrSessions.restoring(restore) : restore();
}

Future<void> _restore(
  Map<String, Object?> data,
  Box<Object?> state,
  FlutterSecureStorage storage,
  Future<void> Function()? commit,
) async {
  final previousState = state.toMap();
  final secure = Map<String, String>.of(await storage.readAll());
  final changedState = <Object>{};
  Future<void> replaceSecure(String prefix, Object? values) async {
    if (values is! Map) return;
    for (final key in secure.keys.where((key) => key.startsWith(prefix)).toList()) {
      await storage.delete(key: key);
    }
    for (final entry in values.entries) {
      if (entry.value is String) await storage.write(key: '$prefix${entry.key}', value: entry.value as String);
    }
  }

  try {
    final servers = data['servers'];
    if (servers is List) {
      // Imported IDs, addresses and certificate exceptions are not proof of
      // local consent. Even a matching ID must be verified again in Discover.
      for (final key in secure.keys) {
        if (seerrStoragePrefixes.any(key.startsWith)) {
          await storage.delete(key: key);
        }
      }
      if (previousState['servers'] case final String previous) {
        final retained = {for (final server in servers.whereType<Map>()) server['id']};
        final removed = {
          for (final server in (jsonDecode(previous) as List).whereType<Map>())
            if (server['id'] is String && !retained.contains(server['id']))
              watchHistoryPrefix(server['id'] as String),
        };
        if (removed.isNotEmpty) {
          final discarded = previousState.keys.whereType<String>().where((key) =>
              key.startsWith('watchHistory.') && removed.contains(key.substring(0, key.lastIndexOf('.') + 1)));
          changedState.addAll(discarded);
          await state.deleteAll(discarded);
        }
      }
      changedState.addAll(['servers', 'currentServer']);
      await state.put('servers', jsonEncode(servers));
      await state.put('currentServer', data['currentServer'] is String ? data['currentServer'] : '');
      await replaceSecure(_tokenPrefix, data['tokens'] ?? const <String, String>{});
    }
    final settings = data['settings'];
    if (settings is Map) {
      final settingKeys = [
        for (final key in state.keys)
          if (key is String && (isSetting(key) || key == 'video.adapter' || key == 'player.diskDir' || key.startsWith(_mihomoPrefix))) key,
      ];
      changedState.addAll(settingKeys);
      await state.deleteAll(settingKeys);
      for (final entry in settings.entries) {
        final key = entry.key;
        // A backup cannot touch anything but settings, whatever it claims to hold.
        if (key is String && isSetting(key, entry.value)) {
          changedState.add(key);
          await state.put(key, entry.value);
        }
      }
      // A restore usually comes from another machine. Its network profile and the answer that
      // finished the wizard are not this machine's, so the next start asks again.
      await storage.delete(key: profileStorageKey);
    }
    await replaceSecure(_secretPrefix, data['secrets']);
    await state.flush();
    await commit?.call();
  } on Object catch (error, stack) {
    try {
      await state.deleteAll(changedState.where((key) => !previousState.containsKey(key)));
      for (final key in changedState.where(previousState.containsKey)) {
        await state.put(key, previousState[key]);
      }
      await state.flush();
      for (final prefix in [
        _tokenPrefix,
        _secretPrefix,
        if (data['servers'] is List) ...seerrStoragePrefixes,
      ]) {
        final current = await storage.readAll();
        for (final key in current.keys.where((key) => key.startsWith(prefix)).toList()) {
          await storage.delete(key: key);
        }
        for (final entry in secure.entries.where((entry) => entry.key.startsWith(prefix))) {
          await storage.write(key: entry.key, value: entry.value);
        }
      }
      if (secure.containsKey(profileStorageKey)) {
        await storage.write(key: profileStorageKey, value: secure[profileStorageKey]!);
      } else {
        await storage.delete(key: profileStorageKey);
      }
    } on Object catch (rollbackError, rollbackStack) {
      Error.throwWithStackTrace(StateError('backup restore failed ($error); rollback also failed ($rollbackError)'), rollbackStack);
    }
    Error.throwWithStackTrace(error, stack);
  }
  if (data['servers'] is List &&
      secure.keys.any((key) => key.startsWith('seerr.session.'))) {
    try {
      await Future.wait([
        for (final server in decodeSavedServers(previousState['servers']))
          if (server.seerrTarget case final target?)
            SeerrSessions.logoutPrevious(target, secure),
      ]);
    } on Object {
      // A successful restore also replaces damaged local profiles.
    }
  }
}

// --- WebDAV -----------------------------------------------------------------------

class WebdavException implements Exception {
  const WebdavException(this.statusCode, {this.download = false});
  final int? statusCode;

  /// The request asked for the backup file, so 404 means there is no backup yet.
  final bool download;

  @override
  String toString() => 'WebDAV answered $statusCode';
}

/// The backup file inside the WebDAV folder [folderUrl]. Null when that is not an http or
/// https address.
Uri? webdavFile(String folderUrl) {
  final uri = Uri.tryParse(folderUrl.trim());
  if (uri == null || uri.host.isEmpty || uri.authority.contains('@') || uri.hasFragment || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
  return uri.replace(pathSegments: [...uri.pathSegments.where((segment) => segment.isNotEmpty), backupFileName]);
}

Dio _webdav(String user, String password) => businessDio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
      validateStatus: (status) => true,
      headers: {
        if (user.isNotEmpty) 'Authorization': 'Basic ${base64Encode(utf8.encode('$user:$password'))}',
      },
    ));

bool _ok(Response<dynamic> response) => (response.statusCode ?? 0) >= 200 && (response.statusCode ?? 0) < 300;

/// Writes [bytes] to [file], replacing the last backup. Creates the folder when it is missing.
Future<void> webdavUpload(Uri file, String user, String password, Uint8List bytes) async {
  final dio = _webdav(user, password);
  Future<Response<dynamic>> put() => dio.putUri<dynamic>(
        file,
        data: Stream.fromIterable([bytes]),
        options: Options(contentType: 'application/zip', headers: {Headers.contentLengthHeader: bytes.length}),
      );
  try {
    var response = await put();
    if (response.statusCode == 404 || response.statusCode == 409) {
      // The folder is missing. Create it level by level; a level that exists answers 405.
      final folders = file.pathSegments.sublist(0, file.pathSegments.length - 1);
      for (var depth = 1; depth <= folders.length; depth++) {
        await dio.requestUri<dynamic>(
          file.replace(pathSegments: [...folders.take(depth), '']),
          options: Options(method: 'MKCOL'),
        );
      }
      response = await put();
    }
    if (!_ok(response)) throw WebdavException(response.statusCode);
  } finally {
    dio.close(force: true);
  }
}

Future<List<int>> webdavDownload(Uri file, String user, String password) async {
  final dio = _webdav(user, password);
  try {
    final response = await dio.getUri<List<int>>(
      file,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (!_ok(response) || bytes == null) throw WebdavException(response.statusCode, download: true);
    return bytes;
  } finally {
    dio.close(force: true);
  }
}
