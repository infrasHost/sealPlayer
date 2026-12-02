// Host rehearsal for the guest kit: run explicitly with flutter test tool/phase6_fixture_test.dart.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/emby_auth.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/device_profile.dart';
import 'package:sealplayer2/core/emby/models/playback_info.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/player/media_relay.dart';

void main() {
  test(
    'guest fixture handles production login, library, playback info and seek bytes via mihomo',
    () async {
      const dir = 'build/phase6-kit-input';
      final fixture = await Process.start(
        File('$dir/offline-fixture.exe').absolute.path,
        [],
      );
      addTearDown(() async {
        fixture.kill();
        await fixture.exitCode;
      });
      expect(
        await fixture.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first
            .timeout(const Duration(seconds: 15)),
        startsWith('READY '),
      );
      final tmp = await Directory.systemTemp.createTemp('phase6-fixture-');
      addTearDown(() => tmp.delete(recursive: true));
      final core = await CoreProcess.start(
        const NetworkProfile(NetworkMode.direct),
        tmp,
        null,
        executable: File('third_party/mihomo/mihomo.exe').absolute,
      );
      addTearDown(core.stop);
      publishCore(core.authority);
      addTearDown(() => publishCore(null));
      const url = 'http://127.0.0.1:18467';
      final client = EmbyClient(
        serverUrl: url,
        credentials: const EmbyCredentials(
          deviceId: 'fixture',
          version: '2.2.0',
        ),
      );
      addTearDown(client.close);
      await expectLater(
        client.validateCredentials(),
        throwsA(isA<EmbyApiException>()),
      );
      final login = await client.authenticateByName('Offline', '');
      expect((await client.validateCredentials()).id, login.user.id);
      expect(
        (await client.getPublicSystemInfo())['ServerName'],
        'Offline fixture',
      );
      final view = (await client.getUserViews()).single;
      final latest = (await client.getLatestItems(parentId: view.id)).single;
      expect(
        (await client.getItems(parentId: view.id)).items.single.id,
        latest.id,
      );
      final movie = await client.getItem(latest.id);
      final info = await client.getPlaybackInfo(
        movie.id,
        PlaybackInfoRequest(
          userId: login.user.id,
          deviceProfile: DeviceProfile.libmpvDefault(),
        ),
      );
      final source = info.mediaSources.single;
      final relay = await MediaRelay.bind(
        core.authority,
        Uri.parse(url),
        client.credentials,
        allowBadCert: false,
      );
      addTearDown(relay.close);
      await relay.prepare(
        client.buildStreamUrl(
          movie.id,
          source,
          forceStatic: true,
          playSessionId: info.playSessionId,
        ),
      );
      final http = HttpClient()..findProxy = (_) => 'DIRECT';
      addTearDown(() => http.close(force: true));
      final data = await File('$dir/clip.mp4').readAsBytes();
      final start = data.length ~/ 2, end = start + 511;
      final request = await http.getUrl(Uri.parse(relay.root));
      request.headers.set('Range', 'bytes=$start-$end');
      final response = await request.close();
      expect(response.statusCode, 206);
      expect(
        response.headers.value('content-range'),
        'bytes $start-$end/${data.length}',
      );
      expect(
        await response.expand((b) => b).toList(),
        data.sublist(start, end + 1),
      );
    },
  );
}
