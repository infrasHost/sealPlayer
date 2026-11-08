import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_logs.dart';

void main() {
  group('AppLogs.redactSecrets', () {
    test('replaces secret query values and truncates stable identifiers', () {
      const line = 'https://emby.test/Videos/abc/stream.mkv?Static=true'
          '&api_key=TOKEN123&MediaSourceId=src&DeviceId=abcdefgh'
          '&PlaySessionId=ps-98765';
      final redacted = AppLogs.redactSecrets(line);

      expect(redacted, contains('api_key=***'));
      expect(redacted, isNot(contains('TOKEN123')));
      expect(redacted, contains('DeviceId=abcd...'));
      expect(redacted, contains('PlaySessionId=ps-9...'));
      // The non-secret shape must survive: it is what identifies the media.
      expect(redacted, contains('stream.mkv'));
      expect(redacted, contains('MediaSourceId=src'));
      expect(redacted, contains('Static=true'));
    });

    test('redacts headers case-insensitively and bearer tokens', () {
      const line = 'X-Emby-Token: SUPERSECRET '
          'Authorization: Bearer abcdef123456';
      final redacted = AppLogs.redactSecrets(line);

      expect(redacted, isNot(contains('SUPERSECRET')));
      expect(redacted, isNot(contains('abcdef123456')));
      expect(redacted, contains('***'));
    });

    test('handles access_token variants and absent values', () {
      final redacted = AppLogs.redactSecrets(
        'a?ACCESS_TOKEN=abc&access-token=def&accesstoken=ghi&api-key=jkl',
      );
      expect(redacted, isNot(contains('abc')));
      expect(redacted, isNot(contains('def')));
      expect(redacted, isNot(contains('ghi')));
      expect(redacted, isNot(contains('jkl')));
      expect(redacted, contains('***'));
    });

    test('is idempotent so double redaction stays readable', () {
      const line = '?api_key=SECRET&DeviceId=abcdefgh';
      final once = AppLogs.redactSecrets(line);
      expect(AppLogs.redactSecrets(once), once);
    });

    test('leaves ordinary diagnostics untouched', () {
      const line = '[stderr] mpv[warn] Failed to recognize file format';
      expect(AppLogs.redactSecrets(line), line);
    });

    test('keeps the non-secret Tag while redacting the api_key', () {
      const line =
          'https://h/Videos/1/stream.mp4?Static=true&Tag=abc123&api_key=SECRET';
      final redacted = AppLogs.redactSecrets(line);
      expect(redacted, isNot(contains('SECRET')));
      expect(redacted, contains('api_key=***'));
      expect(redacted, contains('Tag=abc123'));
      expect(redacted, contains('Static=true'));
    });
  });

  group('AppLogs diagnostic log naming', () {
    test('uses the launch timestamp shape and a diagnostic prefix', () {
      final name = AppLogs.diagnosticLogName(DateTime(2026, 11, 8, 14, 32, 5));
      expect(name, 'diagnostic_26-11-08_14-32-05.log');
    });
  });
}
