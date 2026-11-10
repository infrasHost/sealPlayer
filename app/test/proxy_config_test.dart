import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/app/proxy_config.dart';

void main() {
  group('ProxySettings', () {
    test('system keeps the platform default and does not touch the child', () {
      const settings = ProxySettings();
      expect(settings.httpClientFindProxy, isNull);
      expect(settings.playerProxy, isEmpty);
      expect(settings.overridesChildEnvironment, isFalse);
    });

    test('none forces DIRECT and scrubs every proxy variable', () {
      const settings = ProxySettings(mode: ProxyMode.none);
      expect(settings.httpClientFindProxy, 'DIRECT');
      expect(settings.playerProxy, isEmpty);
      expect(settings.overridesChildEnvironment, isTrue);

      final env = settings.childEnvironment({
        'Path': 'C:/Windows',
        'SystemRoot': 'C:/Windows',
        'HTTP_PROXY': 'http://127.0.0.1:47074',
        'http_proxy': 'http://127.0.0.1:47074',
        'ALL_PROXY': 'socks5://127.0.0.1:1',
        'NO_PROXY': 'localhost',
      });
      expect(env['Path'], 'C:/Windows');
      expect(env['SystemRoot'], 'C:/Windows');
      expect(env.keys.where((k) => k.toLowerCase().contains('proxy')), isEmpty);
    });

    test('http uses host:port and pins both cases for mpv/libcurl', () {
      const settings = ProxySettings(
        mode: ProxyMode.http,
        address: 'http://10.0.0.1:3128',
      );
      expect(settings.httpClientFindProxy, 'PROXY 10.0.0.1:3128');
      expect(settings.playerProxy, 'http://10.0.0.1:3128');
      expect(settings.overridesChildEnvironment, isTrue);

      final env = settings.childEnvironment({
        'Path': 'C:/Windows',
        'http_proxy': 'http://127.0.0.1:47074',
      });
      expect(env['http_proxy'], 'http://10.0.0.1:3128');
      expect(env['https_proxy'], 'http://10.0.0.1:3128');
      expect(env['HTTP_PROXY'], 'http://10.0.0.1:3128');
      expect(env['HTTPS_PROXY'], 'http://10.0.0.1:3128');
    });

    test('a host without a port keeps the historical 8080 fallback', () {
      const settings = ProxySettings(
        mode: ProxyMode.http,
        address: 'http://proxy.internal',
      );
      expect(settings.httpClientFindProxy, 'PROXY proxy.internal:8080');
    });

    test('an invalid address degrades to DIRECT instead of a dead proxy', () {
      const settings = ProxySettings(mode: ProxyMode.http, address: 'not a url');
      expect(settings.httpClientFindProxy, 'DIRECT');
    });

    test('fromLegacy preserves the old "address means proxy" behaviour', () {
      expect(ProxySettings.fromLegacy('').mode, ProxyMode.system);
      expect(
        ProxySettings.fromLegacy('http://127.0.0.1:7890').mode,
        ProxyMode.http,
      );
      expect(
        ProxySettings.fromLegacy('http://127.0.0.1:7890').httpClientFindProxy,
        'PROXY 127.0.0.1:7890',
      );
    });

    test('fromPreferences carries both the mode and the address', () {
      final settings = ProxySettings.fromPreferences(
        const NetworkPreferences(
          proxyMode: ProxyMode.http,
          httpProxy: 'http://10.1.2.3:8080',
        ),
      );
      expect(settings.mode, ProxyMode.http);
      expect(settings.playerProxy, 'http://10.1.2.3:8080');
    });
  });

  group('NetworkPreferences proxyMode', () {
    test('new installs follow the system by default', () {
      expect(const NetworkPreferences().proxyMode, ProxyMode.system);
      expect(
        NetworkPreferences.fromJson(const NetworkPreferences().toJson())
            .proxyMode,
        ProxyMode.system,
      );
    });

    test('mode and address round trip', () {
      const original = NetworkPreferences(
        proxyMode: ProxyMode.none,
        httpProxy: 'http://10.0.0.1:3128',
      );
      expect(NetworkPreferences.fromJson(original.toJson()).toJson(),
          original.toJson());
    });

    test('legacy json with an address migrates to HTTP proxy', () {
      final decoded = NetworkPreferences.fromJson(const {
        'httpProxy': 'http://127.0.0.1:7890',
        'http2Enabled': true,
      });
      expect(decoded.proxyMode, ProxyMode.http);
      expect(decoded.httpProxy, 'http://127.0.0.1:7890');
    });

    test('legacy json without an address migrates to follow-system', () {
      final decoded = NetworkPreferences.fromJson(const {'httpProxy': ''});
      expect(decoded.proxyMode, ProxyMode.system);
    });

    test('unknown mode string falls back to follow-system', () {
      final decoded =
          NetworkPreferences.fromJson(const {'proxyMode': 'bogus'});
      expect(decoded.proxyMode, ProxyMode.system);
    });
  });
}
