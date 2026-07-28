import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/player/startup_payload.dart';

void main() {
  test('startup payload serializes structured playbackOptions', () {
    final payload = StartupPayload(
      playerConfig: const PlayerConfig(
        embyServerUrl: 'https://media.example',
        embyUserId: 'user',
        accessToken: 'token',
        deviceId: 'device',
      ),
      playbackData: PlaybackData(
        itemId: 'item',
        mediaSourceId: 'source',
        mediaSources: [MediaSourceInfo(id: 'source')],
      ),
      playbackOptions: const {
        'hardwareDecode': 'auto-safe',
        'cacheMegabytes': 150,
        'initialSubtitleStreamIndex': 4,
        'initialSecondarySubtitleStreamIndex': 5,
        'autoSkipIntro': true,
        'introStartSeconds': 60.0,
        'introEndSeconds': 120.0,
      },
    );

    final json = payload.toJson();
    expect(json['playbackOptions'], isA<Map<String, dynamic>>());
    final options = json['playbackOptions'] as Map<String, dynamic>;
    expect(options['hardwareDecode'], 'auto-safe');
    expect(options['initialSubtitleStreamIndex'], 4);
    expect(options['initialSecondarySubtitleStreamIndex'], 5);
    expect(options['introEndSeconds'], 120.0);
  });
}
