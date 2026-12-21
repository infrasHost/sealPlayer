import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/cached.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/features/detail/detail_summary.dart';

void main() {
  test(
    'cache lifetimes, legacy lists and independent on-disk clearing',
    () async {
      final root = await Directory('docs/local').createTemp('cache-');
      addTearDown(() => root.delete(recursive: true));
      final cache = await Hive.openBox<Object?>('data', path: root.path);
      addTearDown(cache.close);
      await cache.put('old', '[{"Id":"1","Name":"Old"}]');
      expect(readItemList(cache, 'old', 1)!.single.name, 'Old');
      expect(cache.get('old'), isA<Map>());
      await cacheItemList(cache, 'fresh', [BaseItem(id: '1', name: 'New')]);
      expect(readItemList(cache, 'fresh', 1)!.single.name, 'New');
      await cache.put('expired', {'items': '[]', 'saved': 0});
      expect(readItemList(cache, 'expired', 30), isNull);
      expect(readItemList(cache, 'expired', 0), isEmpty);
      final data = await dataCacheBytes(cache);
      expect(data, greaterThan(0));
      expect(data, await File(cache.path!).length());
      final images = await root.createTemp('images');
      final file = await File(
        '${images.path}/expired.jpg',
      ).writeAsBytes([1, 2, 3]);
      await file.setLastModified(
        DateTime.now().subtract(const Duration(days: 8)),
      );
      await File('${images.path}/current.jpg').writeAsBytes([1, 2]);
      await File('${images.path}/index.json').writeAsString('[]');
      expect(await imageCacheBytes(images), 5);
      expect(await imageCacheBytes(images, expireDays: 7), 2);
      expect(await file.exists(), isFalse);
      await cache.clear();
      expect(await dataCacheBytes(cache), 0);
      expect(await imageCacheBytes(images), 2);
      await imageCacheBytes(images, clear: true);
      expect(await imageCacheBytes(images), 0);
    },
  );

  test('episode artwork priority and search specs use server metadata', () {
    final item = BaseItem.fromJson({
      'Id': 'e',
      'Name': 'Episode',
      'SeriesId': 's',
      'Type': 'Episode',
      'ImageTags': {'Primary': 'still'},
      'ParentBackdropItemId': 'parent',
      'MediaStreams': [
        {'Type': 'Video', 'Height': 2160, 'VideoRange': 'DolbyVision'},
      ],
    });
    expect((detailArtwork(item) as EmbyImage).itemId, 'e');
    expect(
      (detailArtwork(item, preferSeries: true) as EmbyImage).itemId,
      'parent',
    );
    expect(videoBadge(item), '2160p · Dolby Vision');
  });
}
