import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/crypto/payload_cipher.dart';

void main() {
  final cipher = PayloadCipher();
  const deviceId = 'device-abc-123';

  group('PayloadCipher round-trip', () {
    test('encrypt then decrypt recovers the plaintext', () {
      const plaintext =
          '{"playerConfig":{"embyServerUrl":"http://x:8096","embyUserId":"u",'
          '"accessToken":"tok","deviceId":"device-abc-123"},'
          '"playbackData":{"ItemId":"i","MediaSourceId":"m","PlaySessionId":"p",'
          '"StartPositionTicks":0,"MediaSources":[]}}';
      final envelope = cipher.encryptToEnvelope(plaintext, deviceId);
      final recovered = cipher.decryptFromEnvelope(envelope, deviceId);
      expect(recovered, plaintext);
    });

    test('envelope has the documented shape', () {
      final envelope = cipher.encryptToEnvelope('{"a":1}', deviceId);
      final env = jsonDecode(utf8.decode(envelope)) as Map<String, dynamic>;
      expect(env['version'], 1);
      expect(env['algorithm'], 'AES-256-CBC');
      expect(base64.decode(env['iv'] as String).length, 16);
      expect((env['data'] as String).isNotEmpty, isTrue);
    });

    test('different IVs make different ciphertexts for same plaintext', () {
      final a = cipher.encryptToEnvelope('{"a":1}', deviceId);
      final b = cipher.encryptToEnvelope('{"a":1}', deviceId);
      expect(utf8.decode(a), isNot(utf8.decode(b)));
    });

    test('wrong deviceId fails to decrypt (bad padding)', () {
      final envelope = cipher.encryptToEnvelope('{"a":1}', deviceId);
      expect(
        () => cipher.decryptFromEnvelope(envelope, 'wrong-device'),
        throwsA(isA<PayloadCryptoException>()),
      );
    });
  });

  group('PayloadCipher validation', () {
    test('rejects wrong version', () {
      final env = jsonEncode({
        'version': 2,
        'algorithm': 'AES-256-CBC',
        'iv': base64.encode(Uint8List(16)),
        'data': base64.encode(Uint8List(16)),
      });
      expect(
        () => cipher.decryptFromEnvelope(
            Uint8List.fromList(utf8.encode(env)), deviceId),
        throwsA(isA<PayloadCryptoException>()),
      );
    });

    test('rejects wrong algorithm', () {
      final env = jsonEncode({
        'version': 1,
        'algorithm': 'AES-128-CBC',
        'iv': base64.encode(Uint8List(16)),
        'data': base64.encode(Uint8List(16)),
      });
      expect(
        () => cipher.decryptFromEnvelope(
            Uint8List.fromList(utf8.encode(env)), deviceId),
        throwsA(isA<PayloadCryptoException>()),
      );
    });

    test('rejects invalid IV length', () {
      final env = jsonEncode({
        'version': 1,
        'algorithm': 'AES-256-CBC',
        'iv': base64.encode(Uint8List(12)),
        'data': base64.encode(Uint8List(16)),
      });
      expect(
        () => cipher.decryptFromEnvelope(
            Uint8List.fromList(utf8.encode(env)), deviceId),
        throwsA(isA<PayloadCryptoException>()),
      );
    });

    test('rejects missing iv/data fields', () {
      final env = jsonEncode({'version': 1, 'algorithm': 'AES-256-CBC'});
      expect(
        () => cipher.decryptFromEnvelope(
            Uint8List.fromList(utf8.encode(env)), deviceId),
        throwsA(isA<PayloadCryptoException>()),
      );
    });

    test('rejects non-JSON envelope', () {
      expect(
        () => cipher.decryptFromEnvelope(
            Uint8List.fromList(utf8.encode('not json')), deviceId),
        throwsA(isA<PayloadCryptoException>()),
      );
    });
  });
}
