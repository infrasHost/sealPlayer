/// AES-256-CBC encryption of the startup payload written by the shell and read
/// by the player process. Symmetric with the C++ side (`payload_cipher.cpp`).
///
/// Contract (see docs/protocol.md §2):
///   - Key   = HKDF-SHA256(masterKey, salt=deviceId, info="sealPlayer-payload-v1"), 32 bytes.
///   - IV    = random 16 bytes per encryption.
///   - Cipher= AES-256-CBC with PKCS7 padding.
///   - File  = UTF-8 JSON {version:1, algorithm:"AES-256-CBC", iv:<b64>, data:<b64>}.
///
/// SECURITY NOTE: [kMasterKey] is a shared secret hardcoded in both processes.
/// Its only purpose is to keep the Emby accessToken / api_key from sitting on
/// disk in plaintext between shell and player. It is NOT resistant to someone
/// reverse-engineering the binaries; harden later if that threat matters.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Wire constants — must match the C++ reader exactly.
const int kPayloadVersion = 1;
const String kPayloadAlgorithm = 'AES-256-CBC';
const String kHkdfInfo = 'sealPlayer-payload-v1';

/// Shared 32-byte master key. Keep byte-identical with the C++ side.
///
/// Generated once for the project. Replace with your own before shipping and
/// keep the two sides in sync.
final Uint8List kMasterKey = Uint8List.fromList(const <int>[
  0x8f, 0x2a, 0xd4, 0x1c, 0x63, 0x9b, 0x77, 0xe0, //
  0x11, 0xa5, 0x4e, 0xbc, 0x30, 0xf8, 0x69, 0x2d,
  0x5c, 0x87, 0x0b, 0xe3, 0x49, 0xd1, 0xaa, 0x76,
  0x18, 0x3f, 0xc4, 0x92, 0x6e, 0x05, 0xb7, 0x51,
]);

/// Thrown when a payload cannot be produced or parsed.
class PayloadCryptoException implements Exception {
  PayloadCryptoException(this.message);
  final String message;
  @override
  String toString() => 'PayloadCryptoException: $message';
}

/// Encrypts/decrypts the startup payload JSON.
class PayloadCipher {
  PayloadCipher({Uint8List? masterKey, Random? random})
      : _masterKey = masterKey ?? kMasterKey,
        _random = random ?? Random.secure();

  final Uint8List _masterKey;
  final Random _random;

  /// Derive the 32-byte AES key for a given device id via HKDF-SHA256.
  Uint8List deriveKey(String deviceId) {
    final hkdf = HKDFKeyDerivator(SHA256Digest())
      ..init(HkdfParameters(
        _masterKey,
        32,
        utf8.encode(deviceId), // salt
        utf8.encode(kHkdfInfo), // info
      ));
    final out = Uint8List(32);
    hkdf.deriveKey(Uint8List(0), 0, out, 0);
    return out;
  }

  /// Encrypt [plaintextJson] for [deviceId], returning the UTF-8 JSON envelope
  /// bytes ready to write to the payload file.
  Uint8List encryptToEnvelope(String plaintextJson, String deviceId) {
    final key = deriveKey(deviceId);
    final iv = _randomBytes(16);
    final data = _runCbc(
      forEncryption: true,
      key: key,
      iv: iv,
      input: _pkcs7Pad(utf8.encode(plaintextJson), 16),
    );

    final envelope = <String, dynamic>{
      'version': kPayloadVersion,
      'algorithm': kPayloadAlgorithm,
      'iv': base64.encode(iv),
      'data': base64.encode(data),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  /// Decrypt an envelope produced by [encryptToEnvelope]. Mirrors the C++
  /// validation so both sides reject the same malformed inputs. Returns the
  /// plaintext JSON string.
  String decryptFromEnvelope(Uint8List envelopeBytes, String deviceId) {
    late final Map<String, dynamic> env;
    try {
      env = jsonDecode(utf8.decode(envelopeBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw PayloadCryptoException('envelope is not valid UTF-8 JSON');
    }
    if (env['version'] != kPayloadVersion) {
      throw PayloadCryptoException('unsupported version: ${env['version']}');
    }
    if (env['algorithm'] != kPayloadAlgorithm) {
      throw PayloadCryptoException(
          'unsupported algorithm: ${env['algorithm']}');
    }
    final ivB64 = env['iv'];
    final dataB64 = env['data'];
    if (ivB64 is! String || dataB64 is! String) {
      throw PayloadCryptoException('missing iv/data fields');
    }
    final iv = base64.decode(ivB64);
    if (iv.length != 16) {
      throw PayloadCryptoException('invalid IV length: ${iv.length}');
    }
    final data = base64.decode(dataB64);

    if (data.isEmpty || data.length % 16 != 0) {
      throw PayloadCryptoException('ciphertext is not a block multiple');
    }
    final key = deriveKey(deviceId);
    final Uint8List padded;
    try {
      padded = _runCbc(forEncryption: false, key: key, iv: iv, input: data);
    } catch (_) {
      throw PayloadCryptoException('AES decryption failed');
    }
    return utf8.decode(_pkcs7Unpad(padded));
  }

  // --- internals -------------------------------------------------------------

  /// Run raw AES-CBC over [input] (must be a 16-byte multiple). We do our own
  /// PKCS7 padding/unpadding so both sides are byte-exact, hence raw CBC here.
  static Uint8List _runCbc({
    required bool forEncryption,
    required Uint8List key,
    required Uint8List iv,
    required Uint8List input,
  }) {
    final cbc = CBCBlockCipher(AESEngine())
      ..init(forEncryption, ParametersWithIV(KeyParameter(key), iv));
    final out = Uint8List(input.length);
    for (var off = 0; off < input.length; off += cbc.blockSize) {
      cbc.processBlock(input, off, out, off);
    }
    return out;
  }

  Uint8List _randomBytes(int n) {
    final b = Uint8List(n);
    for (var i = 0; i < n; i++) {
      b[i] = _random.nextInt(256);
    }
    return b;
  }

  static Uint8List _pkcs7Pad(List<int> input, int blockSize) {
    final padLen = blockSize - (input.length % blockSize);
    final out = Uint8List(input.length + padLen)..setAll(0, input);
    for (var i = input.length; i < out.length; i++) {
      out[i] = padLen;
    }
    return out;
  }

  static Uint8List _pkcs7Unpad(Uint8List input) {
    if (input.isEmpty) {
      throw PayloadCryptoException('empty plaintext');
    }
    final padLen = input.last;
    if (padLen < 1 || padLen > 16 || padLen > input.length) {
      throw PayloadCryptoException('invalid PKCS7 padding');
    }
    for (var i = input.length - padLen; i < input.length; i++) {
      if (input[i] != padLen) {
        throw PayloadCryptoException('corrupt PKCS7 padding');
      }
    }
    return input.sublist(0, input.length - padLen);
  }
}
