import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_storage.dart';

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
    state = value;
    final storage = ref.read(secureStorageProvider);
    value.isEmpty ? await storage.delete(key: _storageKey) : await storage.write(key: _storageKey, value: value);
  }
}
