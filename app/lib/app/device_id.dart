/// Provides a stable per-installation device id for the Emby auth header and the
/// payload HKDF salt. Persisted so it survives restarts (Emby ties sessions and
/// "devices" to it).
library;

import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Reads the persisted device id, generating and storing one on first run.
Future<String> loadOrCreateDeviceId() async {
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, 'device_id'));
  if (await file.exists()) {
    final existing = (await file.readAsString()).trim();
    if (existing.isNotEmpty) return existing;
  }
  final id = _generateId();
  await file.writeAsString(id, flush: true);
  return id;
}

String _generateId() {
  final rnd = Random.secure();
  final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
