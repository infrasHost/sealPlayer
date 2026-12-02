import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;

/// The fixed metacubexd bundle (tool/mihomo-phase1.lock.json).
const _expectedSha256 =
    'c99b71a5bf48898d14ed7fdb71866938abe66cb4b7950e18e3162557a1b40c53';

/// Verified, immutable response bodies for the bundled panel.
///
/// The bundle is hashed and unpacked once; lookups never touch the disk.
class PanelAssets {
  PanelAssets._(this._files);

  static const _maxFiles = 4096;
  static const _maxFileBytes = 16 << 20;
  static const _maxTotalBytes = 64 << 20;

  final Map<String, Uint8List> _files;

  /// Reads [tgz], verifies [sha256], then loads every safe regular file.
  ///
  /// Links, directories and unsafe paths are skipped. Throws
  /// [FormatException] when the hash or the size limits are wrong, and
  /// [ArchiveException] when the bundle cannot be decoded.
  static Future<PanelAssets> load(
    File tgz, {
    String sha256 = _expectedSha256,
  }) async {
    if (await tgz.length() > 16 << 20) {
      throw const FormatException('Panel archive size exceeded');
    }
    final bytes = await tgz.readAsBytes();
    if (crypto.sha256.convert(bytes).toString() != sha256) {
      throw const FormatException('Panel asset SHA256 mismatch');
    }
    final archive = TarDecoder().decodeBytes(
      GZipDecoder().decodeBytes(bytes),
      verify: true,
    );
    if (archive.files.length > _maxFiles) {
      throw const FormatException('Panel asset file count exceeded');
    }
    final files = <String, Uint8List>{};
    var total = 0;
    for (final file in archive.files) {
      if (!file.isFile || file.isSymbolicLink) continue;
      final path = _normalize(file.name);
      if (path == null || files.containsKey(path)) continue;
      if (file.size > _maxFileBytes) continue;
      final content = file.content;
      if (content.length > _maxFileBytes) continue;
      total += content.length;
      if (total > _maxTotalBytes) {
        throw const FormatException('Panel asset size exceeded');
      }
      files[path] = content.asUnmodifiableView();
    }
    return PanelAssets._(UnmodifiableMapView(files));
  }

  /// Body for an absolute request [path], or null when absent.
  ///
  /// Query and fragment are ignored; `./` prefixes are tolerated.
  Uint8List? get(String absolutePath) {
    final path = _normalize(absolutePath);
    return path == null ? null : _files[path];
  }

  /// Canonical `/`-prefixed path, or null when unsafe.
  static String? _normalize(String raw) {
    var name = raw;
    final suffix = name.indexOf(RegExp(r'[?#]'));
    if (suffix >= 0) name = name.substring(0, suffix);
    if (name.contains(r'\') || name.contains(':')) return null;
    while (name.startsWith('./')) {
      name = name.substring(2);
    }
    if (!name.startsWith('/')) name = '/$name';
    final parts = <String>[];
    for (final part in name.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') return null;
      parts.add(part);
    }
    return parts.isEmpty ? null : '/${parts.join('/')}';
  }
}
