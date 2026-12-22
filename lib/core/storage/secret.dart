import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:win32/win32.dart';

import 'app_storage.dart';

Future<Map<String, String>> readStartupSecrets(
  String directory,
  Future<Map<String, String>> Function() read,
) async {
  if (!Platform.isWindows) return Map.of(await read());
  final file = path.join(directory, 'flutter_secure_storage.dat');
  final guard = using(
    (arena) => CreateFile(
      arena.pcwstr(file),
      GENERIC_READ,
      FILE_SHARE_READ,
      null,
      OPEN_EXISTING,
      FILE_ATTRIBUTE_NORMAL,
      null,
    ),
  );
  if (guard.value == INVALID_HANDLE_VALUE) {
    if (guard.error == ERROR_FILE_NOT_FOUND) return {};
    throw FileSystemException('Cannot open sign-in storage', file);
  }
  try {
    final values = await read();
    if (values.isEmpty) await File(file).openRead().drain<void>();
    return Map.of(values);
  } finally {
    CloseHandle(guard.value);
  }
}

/// Everything in secure storage, read once at startup. Overridden in `main`.
final initialSecretsProvider = Provider<Map<String, String>>((ref) => const {});

/// A typed setting kept out of the settings file: API keys and the like. Encrypted
/// with Windows DPAPI in the plugin's own file. Empty when not set.
class Secret {
  Secret(this.key);
  final String key;

  late final provider = NotifierProvider<SecretNotifier, String>(() => SecretNotifier(this));
}

class SecretNotifier extends Notifier<String> {
  SecretNotifier(this._secret);
  final Secret _secret;

  String get _storageKey => 'secret.${_secret.key}';

  @override
  String build() => ref.watch(initialSecretsProvider)[_storageKey] ?? '';

  Future<void> set(String value) async {
    final storage = ref.read(secureStorageProvider);
    value.isEmpty ? await storage.delete(key: _storageKey) : await storage.write(key: _storageKey, value: value);
    if (ref.mounted) state = value;
  }
}
