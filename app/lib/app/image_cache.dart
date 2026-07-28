library;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Dedicated artwork cache. Emby image URLs are deliberately token-free, so
/// neither the on-disk key nor cache metadata can leak an access token.
abstract final class SealImageCache {
  static final Map<int, CacheManager> _managers = {};

  static CacheManager forDays(int days) => _managers.putIfAbsent(
        days.clamp(1, 365),
        () => CacheManager(
          Config(
            'sealplayer_artwork_v2_${days.clamp(1, 365)}',
            stalePeriod: Duration(days: days.clamp(1, 365)),
            maxNrOfCacheObjects: 3000,
          ),
        ),
      );

  static Future<void> clear() async {
    for (final manager in _managers.values) {
      await manager.emptyCache();
    }
  }
}
