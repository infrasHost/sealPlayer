import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';

/// Settings and server profiles. Overridden in `main` once the box is open.
final stateBoxProvider = Provider<Box<Object?>>((ref) => throw UnimplementedError());

/// The app's data directory. Overridden in `main`.
final supportDirProvider = Provider<String>((ref) => throw UnimplementedError());

/// Cached list responses; safe to delete at any time.
final cacheBoxProvider = Provider<Box<Object?>>((ref) => throw UnimplementedError());

/// Starts the app over from what is on disk now, without closing the window. Used after a
/// restore, when everything on screen was read before. Overridden in `main`.
final restartAppProvider = Provider<Future<void> Function()>((ref) => throw UnimplementedError());

/// Access tokens and other secrets (DPAPI-encrypted file, not the settings file).
final secureStorageProvider = Provider((ref) => const FlutterSecureStorage());

/// Opens both boxes under [directory], which must be the app support directory:
/// Hive's Flutter default is the user's Documents folder, where the old app left its files.
Future<({Box<Object?> state, Box<Object?> cache})> openStorage(String directory) async {
  Hive.init(directory);
  final state = await Hive.openBox<Object?>('state');
  Box<Object?> cache;
  try {
    cache = await Hive.openBox<Object?>('cache');
  } on Object {
    await Hive.deleteBoxFromDisk('cache');
    cache = await Hive.openBox<Object?>('cache');
  }
  return (state: state, cache: cache);
}
