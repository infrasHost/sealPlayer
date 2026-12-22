import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

const _files = ['GeoIP.dat', 'GeoSite.dat'];
const _repository = 'MetaCubeX/meta-rules-dat/releases';
const _maxBytes = 64 << 20;
const _invalid = FormatException('geo');
final _digest = RegExp(r'^[0-9a-f]{64}$');

// Kept in sync with tool/mihomo-phase1.lock.json by network_geo_test.
const bundledGeo = {
  'GeoIP.dat':
      'ccffaf79d3d76e0474ebdf5c9abc33cd6912f68a22898abddf32c8c063f0eeef',
  'GeoSite.dat':
      '6734dce0c57972222548ed53ecb2b7bbec0d65041a55ac57e743afe8798031a0',
};

Future<bool> _matches(File file, String hash, {String? copyTo}) async {
  try {
    final size = await file.length();
    if (size <= 0 || size > _maxBytes) return false;
    final check = copyTo == null ? file : await file.copy(copyTo);
    if ((await sha256.bind(check.openRead()).first).toString() == hash) {
      return true;
    }
    if (copyTo != null) await check.delete();
    return false;
  } on FileSystemException {
    return false;
  }
}

Future<void> prepareGeo(
  Directory parent,
  Directory home, {
  required bool ip,
  required bool site,
  required Directory bundle,
  Map<String, String>? hashes,
}) async {
  if (!ip && !site) return;
  final geo = NetworkGeo(parent);
  final selected = hashes ?? await geo._hashes();
  try {
    for (final name in [if (ip) _files.first, if (site) _files.last]) {
      final hash = selected[name];
      final destination = path.join(home.path, name);
      // Only the per-process working directory is written. The user's manifest
      // and content-addressed downloads survive damaged or missing siblings.
      if (hash != null && _digest.hasMatch(hash)) {
        final source = geo._file(hash);
        if (await _matches(source, hash, copyTo: destination)) continue;
      }
      // A manual update must validate the actual candidate before publication.
      if (hashes != null) throw _invalid;
      final source = File(path.join(bundle.path, name));
      if (!await _matches(source, bundledGeo[name]!, copyTo: destination)) {
        throw _invalid;
      }
    }
  } on FileSystemException {
    throw _invalid;
  }
}

class NetworkGeo {
  NetworkGeo(Directory parent)
    : _cache = Directory(path.join(parent.path, 'geo'));
  final Directory _cache;
  File get _manifest => File(path.join(_cache.path, 'current.json'));
  File _file(String hash) => File(path.join(_cache.path, '$hash.dat'));

  Future<Map<String, String>> _hashes() async {
    try {
      if (await _manifest.length() > 512) return {};
      final data = jsonDecode(await _manifest.readAsString());
      if (data is! Map) return {};
      return {
        for (final name in _files)
          if (data[name] case final String hash when _digest.hasMatch(hash))
            name: hash,
      };
    } on FileSystemException {
      return {};
    } on FormatException {
      return {};
    }
  }

  Future<DateTime?> updated() async {
    final hashes = await _hashes();
    if (hashes.length != _files.length) return null;
    try {
      for (final hash in hashes.values) {
        if (!await _matches(_file(hash), hash)) return null;
      }
      return await _manifest.lastModified();
    } on FileSystemException {
      return null;
    }
  }

  Future<void> update(
    HttpClient client, {
    Future<void> Function(Map<String, String> hashes, void Function() publish)?
    validate,
  }) async {
    final previous = await _hashes();
    final next = <String, String>{};
    var published = false;
    await _cache.create(recursive: true);
    final stage = await _cache.createTemp('update-');
    try {
      final release = jsonDecode(
        utf8.decode(
          await _get(
            client,
            Uri.https('api.github.com', '/repos/$_repository/tags/latest'),
            1 << 20,
          ),
        ),
      );
      if (release is! Map || release['assets'] is! List) throw _invalid;
      for (final name in _files) {
        final asset = (release['assets'] as List)
            .whereType<Map>()
            .where((item) => item['name'] == name.toLowerCase())
            .firstOrNull;
        final digest = asset?['digest'], size = asset?['size'];
        if (digest is! String ||
            !digest.startsWith('sha256:') ||
            size is! int ||
            size <= 0 ||
            size > _maxBytes) {
          throw _invalid;
        }
        final hash = digest.substring(7);
        if (!_digest.hasMatch(hash)) throw _invalid;
        final data = await _get(
          client,
          Uri.https(
            'github.com',
            '/$_repository/download/latest/${name.toLowerCase()}',
          ),
          size,
        );
        if (data.length != size ||
            data.first != 10 ||
            sha256.convert(data).toString() != hash) {
          throw _invalid;
        }
        await File(path.join(stage.path, name)).writeAsBytes(data, flush: true);
        next[name] = hash;
      }
      final manifest = await File(
        path.join(stage.path, 'current.json'),
      ).writeAsString(jsonEncode(next), flush: true);
      for (final entry in next.entries) {
        await File(
          path.join(stage.path, entry.key),
        ).rename(_file(entry.value).path);
      }
      void publish() {
        manifest.renameSync(_manifest.path);
        published = true;
      }

      if (validate == null) {
        publish();
      } else {
        await validate(Map.unmodifiable(next), publish);
        if (!published) throw StateError('Geo update not published');
      }
    } finally {
      await stage.delete(recursive: true).catchError((_) => stage);
      final retained = published ? next : previous;
      final discarded = published ? previous : next;
      for (final hash in discarded.values) {
        if (retained.containsValue(hash)) continue;
        final stale = _file(hash);
        await stale.delete().catchError((_) => stale);
      }
    }
  }

  Future<Uint8List> _get(HttpClient client, Uri url, int limit) async {
    for (var hop = 0; hop < 4; hop++) {
      if (url.scheme != 'https' ||
          url.port != 443 ||
          url.userInfo.isNotEmpty ||
          !const {
            'api.github.com',
            'github.com',
            'release-assets.githubusercontent.com',
            'objects.githubusercontent.com',
          }.contains(url.host)) {
        throw _invalid;
      }
      final request = await client
          .getUrl(url)
          .timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.listen(null).cancel();
        if (location == null) throw _invalid;
        url = url.resolve(location);
        continue;
      }
      if (response.statusCode != 200 || response.contentLength > limit) {
        await response.listen(null).cancel();
        throw _invalid;
      }
      final data = BytesBuilder(copy: false);
      final timer = Stopwatch()..start();
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        if (data.length + chunk.length > limit ||
            timer.elapsed.inSeconds > 120) {
          throw _invalid;
        }
        data.add(chunk);
      }
      return data.takeBytes();
    }
    throw _invalid;
  }
}
