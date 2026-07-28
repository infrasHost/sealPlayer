/// Dev tool: emit an encrypted startup-payload envelope so we can verify the
/// C++ player decrypts what the Dart shell produces (cross-language interop).
///
/// Usage:
///   dart run tool/make_test_payload.dart <outFile> <deviceId>
///
/// The stream URL inside is intentionally bogus; the player will decrypt and
/// validate the payload (what we're testing) before failing to open the stream.
library;

import 'dart:io';

import 'package:sealplayer/crypto/payload_cipher.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/player/startup_payload.dart';

void main(List<String> args) {
  final outFile = args.isNotEmpty ? args[0] : 'test_payload.bin';
  final deviceId = args.length > 1 ? args[1] : 'dev-test-0001';

  final payload = StartupPayload(
    playerConfig: PlayerConfig(
      embyServerUrl: 'http://127.0.0.1:8096',
      embyUserId: 'user-guid-0001',
      accessToken: 'test-token-abc',
      deviceId: deviceId,
    ),
    playbackData: PlaybackData(
      itemId: 'item-guid-0001',
      mediaSourceId: 'src-0001',
      playSessionId: 'sess-0001',
      startPositionTicks: 0,
      mediaSources: [
        MediaSourceInfo(
          id: 'src-0001',
          container: 'mkv',
          supportsDirectPlay: true,
          supportsDirectStream: true,
        ),
      ],
    ),
  );

  final envelope =
      PayloadCipher().encryptToEnvelope(payload.toJsonString(), deviceId);
  File(outFile).writeAsBytesSync(envelope);
  stdout.writeln('wrote ${envelope.length} bytes to $outFile (deviceId=$deviceId)');
}
