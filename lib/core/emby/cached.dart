// Stale-while-revalidate loading for item lists: show the last saved result at once,
// then replace it with the fresh one.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../servers/servers.dart';
import '../storage/app_storage.dart';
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
  final raw = box.get(fullKey);
  if (raw is String) {
    try {
      yield [
        for (final item in jsonDecode(raw) as List<dynamic>)
          BaseItem.fromJson(item as Map<String, dynamic>),
      ];
      if (!refresh) return;
    } on Object {
      // A cache entry from an older model shape: fall through to the network.
    }
  }
  if (!client.credentials.isAuthenticated) {
    throw EmbyApiException('Missing stored credentials', statusCode: 401);
  }
  final fresh = await fetch(client);
  await cacheItemList(box, fullKey, fresh);
  yield fresh;
}

final _cacheWriteTails = Expando<Future<void>>();

Future<void> cacheItemList(Box<Object?> box, String key, List<BaseItem> items) {
  final tail = _cacheWriteTails[box] ?? Future<void>.value();
  final write = tail.then((_) async {
    final excess = box.length + (box.containsKey(key) ? 0 : 1) - 300;
    await box.put(key, jsonEncode([for (final item in items) item.toJson()]));
    if (excess <= 0) return;
    final other = box.keys
        .cast<Object>()
        .where((entry) => entry != key)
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
