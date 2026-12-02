import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/net/panel_assets.dart';

Uint8List _bundle(Archive archive) =>
    GZipEncoder().encodeBytes(TarEncoder().encodeBytes(archive));

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('panel_assets'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<PanelAssets> load(Archive archive) {
    final bytes = _bundle(archive);
    final file = File('${dir.path}/ui.tgz')..writeAsBytesSync(bytes);
    return PanelAssets.load(file, sha256: sha256.convert(bytes).toString());
  }

  test('maps safe regular files to absolute paths', () async {
    final assets = await load(
      Archive()
        ..addFile(ArchiveFile.string('./index.html', 'html'))
        ..addFile(ArchiveFile.string('./_nuxt/a.js', 'js'))
        ..addFile(ArchiveFile.directory('./_nuxt/'))
        ..addFile(ArchiveFile.symlink('./link.html', 'index.html'))
        ..addFile(ArchiveFile.string('./a/../evil.txt', 'evil')),
    );

    expect(assets.get('/index.html'), utf8Bytes('html'));
    expect(assets.get('/_nuxt/a.js'), utf8Bytes('js'));
    expect(assets.get('/_nuxt/a.js?v=1'), utf8Bytes('js'));
    expect(assets.get('_nuxt/a.js'), utf8Bytes('js'));
    expect(assets.get('/link.html'), isNull);
    expect(assets.get('/evil.txt'), isNull);
    expect(assets.get('/missing'), isNull);
  });

  test('rejects a wrong hash', () async {
    final bytes = _bundle(
      Archive()..addFile(ArchiveFile.string('./index.html', 'x')),
    );
    final file = File('${dir.path}/ui.tgz')..writeAsBytesSync(bytes);
    expect(PanelAssets.load(file), throwsFormatException);
  });
}

Uint8List utf8Bytes(String value) => Uint8List.fromList(value.codeUnits);
