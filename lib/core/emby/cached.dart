// Stale-while-revalidate loading for item lists: show the last saved result at once,
// then replace it with the fresh one.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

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
        for (final item in jsonDecode(raw) as List<dynamic>) BaseItem.fromJson(item as Map<String, dynamic>),
      ];
      if (!refresh) return;
    } on Object {
      // A cache entry from an older model shape: fall through to the network.
    }
  }
  final fresh = await fetch(client);
  // ponytail: no per-entry eviction, the whole cache is dropped once it holds 300 lists.
  // Switch to least-recently-used eviction if that shows up as visible reloads.
  if (box.length > 300) await box.clear();
  await box.put(fullKey, jsonEncode([for (final item in fresh) item.toJson()]));
  yield fresh;
}
