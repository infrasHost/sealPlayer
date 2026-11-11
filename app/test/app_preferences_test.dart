import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/backup.dart';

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
      expect(preferences.network.proxyMode, ProxyMode.system);
      expect(preferences.network.ignoreCertificateErrors, isFalse);
      // The full mpv debug log stays opt-in: the always-on diagnostic log is
      // separate and must not silently start collecting access tokens.
      expect(preferences.player.mpvLogEnabled, isFalse);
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
          introSkipMode: IntroSkipMode.autoSkip,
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

    test('legacy externalPlayers data is ignored and never written back', () {
      // fromJson is a whitelist read with no schema version, so a preference
      // file saved by an older build is accepted without throwing and the
      // removed key is dropped on the next full save (toJson).
      final decoded = AppPreferences.fromJson({
        'externalPlayers': {
          'mpvEnabled': true,
          'mpvPath': r'D:\mpv\mpv.exe',
          'mpvUseSystemProxy': true,
        },
      });
      expect(decoded.toJson().containsKey('externalPlayers'), isFalse);
    });

    test('rendering policy round trips and reaches the player options', () {
      const player = PlayerPreferences(
        displayPriority: DisplayPriority.dolbyVision,
        hdrPassthrough: HdrPassthrough.on,
        doviSoftwareDecode: false,
      );
      final decoded = PlayerPreferences.fromJson(player.toJson());
      expect(decoded.displayPriority, DisplayPriority.dolbyVision);
      expect(decoded.hdrPassthrough, HdrPassthrough.on);
      expect(decoded.doviSoftwareDecode, isFalse);

      final options = player.toPlayerJson();
      expect(options['displayPriority'], 'dovi');
      expect(options['hdrPassthrough'], 'on');
      expect(options['doviSoftwareDecode'], isFalse);

      // Defaults: the player adapts to the display and keeps the Dolby Vision
      // colour fix switched on.
      const defaults = PlayerPreferences();
      expect(defaults.displayPriority, DisplayPriority.auto);
      expect(defaults.hdrPassthrough, HdrPassthrough.auto);
      expect(defaults.doviSoftwareDecode, isTrue);
      expect(defaults.toPlayerJson()['displayPriority'], 'auto');
      expect(defaults.toPlayerJson()['hdrPassthrough'], 'auto');
      expect(defaults.toPlayerJson()['doviSoftwareDecode'], isTrue);
    });

    test('legacy skipIntro boolean maps onto introSkipMode', () {
      expect(
        PlayerPreferences.fromJson({'skipIntro': true}).introSkipMode,
        IntroSkipMode.autoSkip,
      );
      expect(
        PlayerPreferences.fromJson({'skipIntro': false}).introSkipMode,
        IntroSkipMode.showButton,
      );
      expect(
        PlayerPreferences.fromJson({'introSkipMode': 'off'}).introSkipMode,
        IntroSkipMode.off,
      );
      final options =
          const PlayerPreferences(introSkipMode: IntroSkipMode.autoSkip)
              .toPlayerJson();
      expect(options['introSkipMode'], 'autoSkip');
      expect(options['skipIntro'], isTrue);
    });

    test('subtitle style round trips and merges player-reported changes', () {
      const style = SubtitleStyle(
        font: 'Microsoft YaHei',
        position: 90,
        shadowOffset: 2,
        scale: 1.2,
        bold: true,
        assOverride: 'yes',
        color: '#FFFFFF00',
        secondaryPosition: 5,
        secondaryAssOverride: 'strip',
      );
      const player = PlayerPreferences(subtitleStyle: style);
      final decoded = PlayerPreferences.fromJson(player.toJson());
      expect(decoded.subtitleStyle.toJson(), style.toJson());

      final options = player.toPlayerJson();
      expect(options['onlineSubtitles'],
          {'openSubtitlesApiKey': '', 'assrtToken': ''});
      expect(options['subtitleFont'], 'Microsoft YaHei');
      expect(options['subtitlePosition'], 90);
      expect(options['subtitleScale'], 1.2);
      expect(options['subtitleAssOverride'], 'yes');
      expect(options['secondarySubtitleAssOverride'], 'strip');

      // Player reports a subset of keys; unknown / invalid ones are ignored.
      final merged = player.mergePlayerJson({
        'subtitleFontSize': 55,
        'subtitleBold': false,
        'subtitleAssOverride': 'bogus',
        'subtitlePosition': 120,
        'hardwareDecode': 'no',
      });
      expect(merged.subtitleFontSize, 55);
      expect(merged.subtitleStyle.bold, isFalse);
      expect(merged.subtitleStyle.assOverride, 'yes');
      expect(merged.subtitleStyle.position, 120);
      expect(merged.subtitleStyle.font, 'Microsoft YaHei');
      expect(merged.hardwareDecode, HardwareDecodeMode.autoSafe);
    });
  });

  group('safe custom mpv parameters', () {
    test('accepts ordinary key=value options', () {
      expect(
        parseSafeMpvOptions('saturation=1.1\naudio-delay=0.15'),
        {
          'saturation': '1.1',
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
saturation=1.1
''');
      expect(parsed, {'saturation': '1.1'});
    });

    test('blocks every key produced by the structured settings', () {
      const structured = <String>[
        'keep-open',
        'sub-fonts-dir',
        'target-prim',
        'target-trc',
        'volume',
        'volume-max',
        'sub-auto',
        'secondary-sub-delay',
        'sub-delay',
      ];
      final source = [
        for (final key in structured) '$key=hijacked',
        'audio-delay=0.15',
      ].join('\n');
      expect(parseSafeMpvOptions(source), {'audio-delay': '0.15'});
    });

    test('blocks the structured network resilience options', () {
      expect(
        parseSafeMpvOptions(
          'network-timeout=1\nstream-lavf-o=reconnect=0\n'
          'demuxer-lavf-o=reconnect=0\n'
          'user-agent=evil\nstream-buffer-size=1KiB\naudio-delay=0.15',
        ),
        {'audio-delay': '0.15'},
      );
    });
  });

  group('recommendFilter', () {
    test('parses one entry per line, case-insensitively', () {
      expect(
        recommendFilterEntries(' R \r\nHorror\n\n  \nTV-MA'),
        ['r', 'horror', 'tv-ma'],
      );
      expect(recommendFilterEntries(''), isEmpty);
    });

    test('matches official rating or any genre', () {
      final entries = recommendFilterEntries('R\nHorror');
      expect(
        matchesRecommendFilter(entries, officialRating: 'r'),
        isTrue,
      );
      expect(
        matchesRecommendFilter(
          entries,
          officialRating: 'PG',
          genres: const ['Drama', 'horror '],
        ),
        isTrue,
      );
      expect(
        matchesRecommendFilter(
          entries,
          officialRating: 'PG',
          genres: const ['Drama'],
        ),
        isFalse,
      );
      expect(matchesRecommendFilter(const [], officialRating: 'R'), isFalse);
    });

    test('round trips through JSON', () {
      const original = AppPreferences(recommendFilter: 'R\nHorror');
      final restored = AppPreferences.fromJson(original.toJson());
      expect(restored.recommendFilter, 'R\nHorror');
    });
  });

  group('backup', () {
    test('round trips the WebDAV config and the settings switch', () {
      const original = AppPreferences(
        backupSettings: true,
        backupWebDav: WebDavBackupConfig(
          serverAddress: 'https://dav.test/dav',
          username: 'u',
          password: 'p',
          filePath: '/x/y.json',
        ),
      );
      final restored = AppPreferences.fromJson(original.toJson());
      expect(restored.backupSettings, isTrue);
      expect(restored.backupWebDav.serverAddress, 'https://dav.test/dav');
      expect(restored.backupWebDav.username, 'u');
      expect(restored.backupWebDav.password, 'p');
      expect(restored.backupWebDav.filePath, '/x/y.json');
      // Missing keys fall back to the defaults.
      final defaults = AppPreferences.fromJson(const {});
      expect(defaults.backupSettings, isFalse);
      expect(defaults.backupWebDav.isConfigured, isFalse);
      expect(
          defaults.backupWebDav.filePath, WebDavBackupConfig.defaultFilePath);
    });
  });

  group('onlineSubtitles', () {
    test('credentials round trip and travel in playbackOptions', () {
      const player = PlayerPreferences(
        openSubtitlesApiKey: ' key-1 ',
        assrtToken: 'tok',
      );
      final decoded = PlayerPreferences.fromJson(player.toJson());
      expect(decoded.openSubtitlesApiKey, ' key-1 ');
      expect(decoded.assrtToken, 'tok');
      expect(player.toPlayerJson()['onlineSubtitles'], {
        'openSubtitlesApiKey': ' key-1 ',
        'assrtToken': 'tok',
      });
      // settings-changed never carries the credentials back; they stay.
      expect(player.mergePlayerJson({'volume': 80}).assrtToken, 'tok');
      expect(PlayerPreferences.fromJson(const {}).openSubtitlesApiKey, '');
    });
  });
}
