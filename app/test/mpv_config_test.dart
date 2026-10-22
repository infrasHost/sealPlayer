import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/mpv_config.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sealplayer-mpv-conf');
    MpvConfigFile.directoryOverride = directory;
  });

  tearDown(() async {
    MpvConfigFile.directoryOverride = null;
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('the config file starts out empty', () async {
    expect(await MpvConfigFile.read(), '');
    expect(await MpvConfigFile.pathIfExists(), '');
  });

  test('writing the config makes it available to the player', () async {
    await MpvConfigFile.write('volume-max=130\n');

    expect(await MpvConfigFile.read(), 'volume-max=130\n');
    final path = await MpvConfigFile.pathIfExists();
    expect(path, isNotEmpty);
    expect(File(path).existsSync(), isTrue);
    expect(path.endsWith('mpv.conf'), isTrue);
  });

  test('an empty config file is not handed to the player', () async {
    await MpvConfigFile.write('');
    expect(await MpvConfigFile.pathIfExists(), '');
  });

  test('the content survives a round trip', () async {
    const content = '# comment\nhwdec=auto-safe\n\nvolume=90\n';
    await MpvConfigFile.write(content);
    expect(await MpvConfigFile.read(), content);
  });
}
