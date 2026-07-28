import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';

void main() {
  group('AppPreferences', () {
    test('defaults match the approved desktop plan', () {
      const preferences = AppPreferences();
      expect(preferences.localeMode, AppLocaleMode.system);
      expect(preferences.dataCacheDays, 30);
      expect(preferences.player.hardwareDecode, HardwareDecodeMode.autoSafe);
      expect(preferences.player.cacheMegabytes, 150);
      expect(preferences.player.cacheSeconds, 30);
      expect(preferences.player.seekForwardSeconds, 10);
      expect(preferences.player.seekBackwardSeconds, 10);
      expect(preferences.player.holdSpeed, 2.0);
      expect(preferences.network.httpProxy, isEmpty);
      expect(preferences.network.ignoreCertificateErrors, isFalse);
    });

    test('round trips all structured settings', () {
      const original = AppPreferences(
        localeMode: AppLocaleMode.en,
        compactUi: true,
        closeToTray: true,
        dataCacheDays: 45,
        player: PlayerPreferences(
          rendererPreset: RendererPreset.quality,
          secondarySubtitles: true,
          preferredSecondarySubtitleLanguage: 'en',
          skipIntro: true,
          extraMpvOptions: 'deband=yes',
        ),
        network: NetworkPreferences(
          httpProxy: 'http://127.0.0.1:7890',
          ignoreCertificateErrors: true,
        ),
      );
      final decoded = AppPreferences.fromJson(original.toJson());
      expect(decoded.toJson(), original.toJson());
    });
  });

  group('safe custom mpv parameters', () {
    test('accepts ordinary key=value options', () {
      expect(
        parseSafeMpvOptions('volume-max=130\naudio-delay=0.15'),
        {
          'volume-max': '130',
          'audio-delay': '0.15',
        },
      );
    });

    test('blocks rendering, authentication, script and protocol overrides', () {
      final parsed = parseSafeMpvOptions('''
vo=gpu-next
gpu-api=vulkan
scripts=evil.lua
http-header-fields=X-Emby-Token: stolen
input-ipc-server=pipe
log-file=token.log
scale=spline36
http-proxy=http://attacker.test:8080
tls-verify=no
cache-secs=9999
volume-max=130
''');
      expect(parsed, {'volume-max': '130'});
    });
  });
}
