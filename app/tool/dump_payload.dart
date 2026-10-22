/// Dev tool: decrypt a startup payload envelope and print the plaintext JSON.
///
/// Usage: dart run tool/dump_payload.dart <payloadFile> <deviceId>
library;

import 'dart:convert';
import 'dart:io';

import 'package:sealplayer/crypto/payload_cipher.dart';

void main(List<String> args) {
  final file = args.isNotEmpty ? args[0] : 'test_payload.bin';
  final deviceId = args.length > 1 ? args[1] : 'dev-test-0001';
  final bytes = File(file).readAsBytesSync();
  final json = PayloadCipher().decryptFromEnvelope(bytes, deviceId);
  final decoded = jsonDecode(json) as Map<String, dynamic>;
  print(jsonEncode(decoded['playbackOptions']));
}
