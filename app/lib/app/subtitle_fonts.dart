import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// User-imported subtitle fonts. Files live in `<app support>/fonts`; the
/// player receives the folder as mpv `sub-fonts-dir` and registers the files
/// with Qt so they show up in its font picker.
class SubtitleFonts {
  SubtitleFonts._();

  static const extensions = ['ttf', 'otf', 'ttc'];

  static Future<Directory> directory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'fonts'));
    await directory.create(recursive: true);
    return directory;
  }

  /// Imported font files, sorted by file name.
  static Future<List<File>> list() async {
    final dir = await directory();
    final files = await dir
        .list()
        .where((e) => e is File && isFontFile(e.path))
        .cast<File>()
        .toList();
    files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    return files;
  }

  static bool isFontFile(String path) => extensions
      .contains(p.extension(path).replaceFirst('.', '').toLowerCase());

  /// Copies [paths] into the fonts folder; returns the files that were added
  /// (non-font paths are skipped, same-named files are replaced).
  static Future<List<File>> import(Iterable<String> paths) async {
    final dir = await directory();
    final added = <File>[];
    for (final path in paths) {
      if (!isFontFile(path)) continue;
      final target = File(p.join(dir.path, p.basename(path)));
      await File(path).copy(target.path);
      added.add(target);
    }
    return added;
  }

  static Future<void> remove(File file) async {
    if (await file.exists()) await file.delete();
  }
}
