// The one disk cache for server artwork, in a folder of our own under %TEMP%:
// uninstall can remove exactly that folder, and Windows temp cleanup can too.
import 'dart:io' as io;

import 'package:file/file.dart' as fi;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;

final imageCacheDir = p.join(io.Directory.systemTemp.path, 'SealPlayerImages');

/// Every reference to this folder at runtime (clear cache, uninstaller) goes through here.
final imageCacheManager = CacheManager(
  Config(
    'libCachedImageData',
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
