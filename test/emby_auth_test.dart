import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/emby_auth.dart';

void main() {
  group('EmbyCredentials.authorizationHeader', () {
    test('pre-auth header has empty UserId and Token', () {
      const creds = EmbyCredentials(deviceId: 'dev-123', version: '1.0.0');
      expect(
        creds.authorizationHeader,
        'Emby UserId="", Client="Seal Player", Device="Windows", '
        'DeviceId="dev-123", Version="1.0.0", Token=""',
      );
      expect(creds.isAuthenticated, isFalse);
    });

    test('post-auth header carries userId and token', () {
      const base = EmbyCredentials(deviceId: 'dev-123', version: '1.0.0');
      final authed = base.copyWith(userId: 'user-abc', token: 'tok-xyz');
      expect(
        authed.authorizationHeader,
        'Emby UserId="user-abc", Client="Seal Player", Device="Windows", '
        'DeviceId="dev-123", Version="1.0.0", Token="tok-xyz"',
      );
      expect(authed.isAuthenticated, isTrue);
    });

    test('copyWith preserves device fields', () {
      const base = EmbyCredentials(
        deviceId: 'd',
        client: 'c',
        device: 'v',
        version: '9',
      );
      final next = base.copyWith(token: 't');
      expect(next.deviceId, 'd');
      expect(next.client, 'c');
      expect(next.device, 'v');
      expect(next.version, '9');
      expect(next.token, 't');
    });
  });
}
