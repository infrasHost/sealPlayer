// The one disk cache for server artwork, in a folder of our own under %TEMP%:
// uninstall can remove exactly that folder, and Windows temp cleanup can too.
import 'dart:io' as io;

import 'package:file/file.dart' as fi;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../net/business_http.dart';
import '../net/network_profile.dart';
import '../net/tls_endpoint.dart';

// Local metadata passed through the cache API, never included on the wire.
const imageServerOrigin = 'seal-image-origin';
const imageCacheOnly = 'seal-image-cache-only';
const imageAllowBadCert = 'seal-image-tls';
const imageProxyPrivate = 'seal-image-private';
const imageRouteOverride = 'seal-image-route';

class EmbyImageService extends FileService {
  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final uri = Uri.parse(url);
    final origin = switch (headers?[imageServerOrigin]) {
      final String value => Uri.tryParse(value),
      null => null,
    };
    final own = origin != null && sameHttpOrigin(origin, uri);
    if (own && headers?[imageCacheOnly] == '1') {
      return HttpGetResponse(
        http.StreamedResponse(const Stream.empty(), io.HttpStatus.unauthorized),
        uri,
      );
    }
    final dio = businessDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
      ),
      server: origin,
      proxyPrivate: headers?[imageProxyPrivate] == '1',
      routeOverride: NetworkRoute.values.byName(
        headers?[imageRouteOverride] ?? NetworkRoute.inherit.name,
      ),
      allowBadCert: headers?[imageAllowBadCert] == '1',
    );
    try {
      final response = await dio.getUri<ResponseBody>(
        uri,
        options: Options(
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
          headers: {
            for (final e in (headers ?? <String, String>{}).entries)
              if (e.key.toLowerCase() == 'if-none-match' ||
                  own &&
                      {
                        'x-emby-token',
                        'x-emby-authorization',
                      }.contains(e.key.toLowerCase()))
                e.key: e.value,
          },
        ),
      );
      final body = response.data!;
      Stream<List<int>> content() async* {
        try {
          yield* body.stream;
        } finally {
          dio.close(force: true);
        }
      }

      final hasBody = body.statusCode == 200 || body.statusCode == 202;
      if (!hasBody) {
        // Cache manager does not consume 304/error bodies. Cancel immediately.
        await body.stream.listen(null).cancel();
        dio.close(force: true);
      }
      return HttpGetResponse(
        http.StreamedResponse(
          hasBody ? content() : const Stream.empty(),
          body.statusCode,
          contentLength: body.contentLength < 0 ? null : body.contentLength,
          headers: {
            for (final e in body.headers.entries) e.key: e.value.join(', '),
          },
        ),
        uri,
      );
    } on Object {
      dio.close(force: true);
      rethrow;
    }
  }
}

final imageCacheDir = p.join(io.Directory.systemTemp.path, 'SealPlayerImages');

final imageCacheManagerProvider = Provider<BaseCacheManager>(
  (ref) => imageCacheManager,
);

/// Every reference to this folder at runtime (clear cache, uninstaller) goes through here.
final imageCacheManager = CacheManager(
  Config(
    'libCachedImageData',
    // Age is managed by the user's retention policy below.
    stalePeriod: const Duration(days: 36500),
    fileService: EmbyImageService(),
    fileSystem: _OneDirFileSystem(),
    repo: JsonCacheInfoRepository.withFile(
      _local.file(p.join(imageCacheDir, 'index.json')),
    ),
  ),
);

final _local = LocalFileSystem();

/// Keeps all files in [imageCacheDir], and recreates it when something else removed it.
class _OneDirFileSystem implements FileSystem {
  @override
  Future<fi.File> createFile(String name) async {
    await _local.directory(imageCacheDir).create(recursive: true);
    return _local.file(p.join(imageCacheDir, name));
  }
}

/// Only count artwork, excluding the manager's JSON catalogue. Missing files
/// are automatically removed from the catalogue on the next lookup.
Future<int> imageCacheBytes(
  io.Directory directory, {
  int expireDays = 0,
  bool clear = false,
}) async {
  if (!await directory.exists()) return 0;
  final cutoff = DateTime.now().subtract(
    Duration(days: expireDays.clamp(0, 90)),
  );
  var bytes = 0;
  await for (final file in directory.list(followLinks: false)) {
    if (file is! io.File || p.basename(file.path).startsWith('index.json')) {
      continue;
    }
    final stat = await file.stat();
    if (stat.type != io.FileSystemEntityType.file) continue;
    if (clear || expireDays > 0 && !stat.modified.isAfter(cutoff)) {
      try {
        await file.delete();
      } on io.PathNotFoundException {
        // Also evicted by the cache manager.
      }
    } else {
      bytes += stat.size;
    }
  }
  return bytes;
}
