/// Dev tool: emit an encrypted startup-payload envelope so we can verify the
/// C++ player decrypts what the Dart shell produces (cross-language interop).
///
/// Usage:
///   dart run tool/make_test_payload.dart <outFile> <deviceId> [directStreamUrl]
///       [videoRange] [mpvLogDir] [mpvConfigPath]
///
/// The stream URL inside is intentionally bogus; the player will decrypt and
/// validate the payload (what we're testing) before failing to open the stream.
///
/// [videoRange] sets the video stream's dynamic range ("SDR" / "HDR10" /
/// "DV") so the player's rendering policy can be exercised; [mpvLogDir]
/// switches the per-launch mpv debug log on; [mpvConfigPath] points at a
/// user mpv.conf that the player injects as a whole file.
library;

import 'dart:io';

import 'package:sealplayer/crypto/payload_cipher.dart';
import 'package:sealplayer/emby/models/enums.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/emby/models/media_stream.dart';
import 'package:sealplayer/player/startup_payload.dart';

void main(List<String> args) {
  final outFile = args.isNotEmpty ? args[0] : 'test_payload.bin';
  final deviceId = args.length > 1 ? args[1] : 'dev-test-0001';
  // Optional: a direct-stream URL (e.g. a clip served by `python -m
  // http.server`) so the player has something to play during smoke tests.
  final directStreamUrl = args.length > 2 ? args[2] : null;
  // Optional: the video stream's dynamic range (SDR / HDR10 / DV).
  final videoRange = args.length > 3 ? args[3] : null;
  // Optional: directory for the per-launch mpv debug log.
  final mpvLogDir = args.length > 4 ? args[4] : null;
  // Optional: path of a user mpv.conf to inject as a whole file.
  final mpvConfigPath = args.length > 5 ? args[5] : null;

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
          directStreamUrl: directStreamUrl,
          mediaStreams: [
            MediaStream(
              index: 0,
              type: MediaStreamType.video,
              codec: 'hevc',
              width: 1920,
              height: 1080,
              videoRange: videoRange,
              videoType: videoRange == 'DV' ? 'DolbyVision' : videoRange,
              profile: videoRange == 'DV' ? 'dvhe.05.06' : 'Main 10',
            ),
          ],
        ),
      ],
    ),
    playbackOptions: {
      if (mpvLogDir != null) ...{
        'mpvLogEnabled': true,
        'logDir': mpvLogDir,
      },
      if (mpvConfigPath != null) 'mpvConfig': mpvConfigPath,
    },
  );

  final envelope =
      PayloadCipher().encryptToEnvelope(payload.toJsonString(), deviceId);
  File(outFile).writeAsBytesSync(envelope);
  stdout.writeln(
      'wrote ${envelope.length} bytes to $outFile (deviceId=$deviceId)');
}
