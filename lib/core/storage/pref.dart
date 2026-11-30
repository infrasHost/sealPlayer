import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_storage.dart';

/// One typed setting, stored under [key] in the state box.
///
/// [T] must be a type Hive stores natively (bool, int, double, String, List, Map).
/// Declare each setting once as a top-level `final`, then:
/// `ref.watch(prefLocale.provider)` and `ref.read(prefLocale.provider.notifier).set(value)`.
class Pref<T> {
  Pref(this.key, this.fallback);

  final String key;
  final T fallback;

  late final provider = NotifierProvider<PrefNotifier<T>, T>(() => PrefNotifier(this));
}

class PrefNotifier<T> extends Notifier<T> {
  PrefNotifier(this._pref);

  final Pref<T> _pref;

  @override
  T build() {
    // A stored value of the wrong type (after a setting changes type) falls back.
    final stored = ref.watch(stateBoxProvider).get(_pref.key);
    return stored is T ? stored : _pref.fallback;
  }

  void set(T value) {
    ref.read(stateBoxProvider).put(_pref.key, value);
    state = value;
  }
}

/// Language code, or empty to follow the system.
final prefLocale = Pref<String>('locale', '');
