// The one disk cache for server artwork, in a folder of our own under %TEMP%:
// uninstall can remove exactly that folder, and Windows temp cleanup can too.
import 'dart:io' as io;

import 'package:file/file.dart' as fi;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/io_client.dart';
import 'package:path/path.dart' as p;

import '../net/proxy.dart';

// Internal cache request metadata. Removed before any HTTP request is sent.
const imageTlsOrigin = 'seal-image-tls-origin';

class _ImageService extends HttpFileService {
  @override
  Future<FileServiceResponse> get(String url, {Map<String, String>? headers}) async {
    final requestHeaders = {...?headers};
    final origin = Uri.tryParse(requestHeaders.remove(imageTlsOrigin) ?? '');
    if (origin == null || !matchesTlsEndpoint(origin, Uri.parse(url))) {
      return super.get(url, headers: requestHeaders);
    }
    final client = serverHttpClient(origin);
    try {
      return await HttpFileService(httpClient: IOClient(client)).get(url, headers: requestHeaders);
    } finally {
      client.close(force: false); // Let the cache finish consuming this response.
    }
  }
}

final imageCacheDir = p.join(io.Directory.systemTemp.path, 'SealPlayerImages');

/// Every reference to this folder at runtime (clear cache, uninstaller) goes through here.
final imageCacheManager = CacheManager(
  Config(
    'libCachedImageData',
    fileService: _ImageService(),
    fileSystem: _OneDirFileSystem(),
    repo: JsonCacheInfoRepository.withFile(_local.file(p.join(imageCacheDir, 'index.json'))),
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
