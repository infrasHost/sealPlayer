// Stale-while-revalidate loading for item lists: show the last saved result at once,
// then replace it with the fresh one.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../servers/servers.dart';
import '../storage/app_storage.dart';
import '../storage/library_prefs.dart';
import 'emby_client.dart';
import 'models/base_item.dart';

/// Yields the cached list for [key] (if any), then the result of [fetch].
/// With [refresh] false a cache hit is final, for lists that must not change under the user.
Stream<List<BaseItem>> cachedItems(
  Ref ref,
  String key,
  Future<List<BaseItem>> Function(EmbyClient client) fetch, {
  bool refresh = true,
}) async* {
  final server = ref.watch(currentServerProvider);
  final client = ref.watch(embyProvider);
  if (server == null || client == null) {
    yield const [];
    return;
  }
  final box = ref.watch(cacheBoxProvider);
  final fullKey = '${server.id}|$key';
  final enabled = ref.watch(prefCacheData.provider);
  final days = ref.watch(prefCacheDays.provider);
  final cached = enabled ? readItemList(box, fullKey, days) : null;
  if (cached != null) {
    yield cached;
    if (!refresh) return;
  }
  if (!client.credentials.isAuthenticated) {
    throw EmbyApiException('Missing stored credentials', statusCode: 401);
  }
  final fresh = await fetch(client);
  if (enabled) await cacheItemList(box, fullKey, fresh);
  yield fresh;
}

/// Hive caps string keys at 255 UTF-8 bytes; hash long keys to a fixed-length key
/// so multi-byte tags or filters never corrupt the cache box on disk.
String cacheStorageKey(String key) {
  final bytes = utf8.encode(key);
  if (bytes.length <= 200) return key;
  return 'h:${sha256.convert(bytes)}';
}

/// Older installations stored only JSON. Give these entries one full lifetime
/// from their first read so offline users can still reach their saved lists.
List<BaseItem>? readItemList(Box<Object?> box, String key, int days) {
  final storageKey = cacheStorageKey(key);
  final entry = box.get(storageKey);
  final raw = entry is Map ? entry['items'] : entry;
  if (raw is! String) return null;
  final now = DateTime.now().millisecondsSinceEpoch;
  if (entry is Map) {
    final saved = entry['saved'];
    if (saved is! int ||
        days > 0 && now - saved >= days * Duration.millisecondsPerDay) {
      return null;
    }
  }
  try {
    final items = [
      for (final item in jsonDecode(raw) as List)
        BaseItem.fromJson(item as Map<String, dynamic>),
    ];
    if (entry is String) box.put(storageKey, {'items': raw, 'saved': now});
    return items;
  } on Object {
    return null;
  }
}

Future<int> dataCacheBytes(Box<Object?> box) async {
  final path = box.path;
  if (path == null) return 0;
  await box.flush();
  return File(path).length();
}

final _cacheWriteTails = Expando<Future<void>>();

Future<void> cacheItemList(Box<Object?> box, String key, List<BaseItem> items) {
  final storageKey = cacheStorageKey(key);
  final tail = _cacheWriteTails[box] ?? Future<void>.value();
  final write = tail.then((_) async {
    final excess = box.length + (box.containsKey(storageKey) ? 0 : 1) - 300;
    await box.put(storageKey, {
      'saved': DateTime.now().millisecondsSinceEpoch,
      'items': jsonEncode([for (final item in items) item.toJson()]),
    });
    if (excess <= 0) return;
    final other = box.keys
        .cast<Object>()
        .where((entry) => entry != storageKey)
        .toList();
    final candidates = <Object>{}
      ..addAll(
        other.whereType<String>().where((entry) => entry.contains('|grid|')),
      )
      ..addAll(
        other.where(
          (entry) =>
              entry is! String ||
              !entry.endsWith('|resume') && !entry.contains('|hero|'),
        ),
      )
      ..addAll(other);
    // ponytail: per-box writes are serialized to avoid concurrent over-eviction.
    await box.deleteAll(candidates.take(excess));
  });
  _cacheWriteTails[box] = write.catchError((Object _) {});
  return write;
}
