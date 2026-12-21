import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/cached.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/library_prefs.dart';
import 'package:sealplayer2/core/widgets/image_cache.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/features/detail/detail_summary.dart';

import 'support/fake_emby.dart';

void main() {
  testWidgets(
    'poster presets change request size, quality and cache key together',
    (tester) async {
      final keys = <String?>{};
      for (final (preset, width, quality) in [
        ('low', '200', '55'),
        ('medium', '300', '75'),
        ('high', '400', '90'),
        ('original', null, null),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(preset),
            overrides: [
              embyProvider.overrideWithValue(
                stubClient(StubHttpAdapter((_) => emptyItems())),
              ),
              currentServerProvider.overrideWithValue(null),
              prefImageQuality.provider.overrideWithBuild((_, _) => preset),
            ],
            child: const FluentApp(
              home: EmbyImage(itemId: 'id', tag: 'art'),
            ),
          ),
        );
        final image = tester.widget<CachedNetworkImage>(
          find.byType(CachedNetworkImage),
        );
        final query = Uri.parse(image.imageUrl).queryParameters;
        expect(query['quality'], quality);
        expect(query['maxWidth'], width);
        expect(keys.add(image.cacheKey), isTrue);
      }
    },
  );

  test(
    'cache lifetimes, legacy lists and independent on-disk clearing',
    () async {
      final local = await Directory('docs/local').create(recursive: true);
      final root = await local.createTemp('cache-');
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
    final episode = detailArtwork(item) as EmbyImage;
    final series = detailArtwork(item, preferSeries: true) as EmbyImage;
    expect(episode.itemId, 'e');
    expect((episode.fallback as EmbyImage).itemId, 'parent');
    expect(series.itemId, 'parent');
    expect((series.fallback as EmbyImage).itemId, 'e');
    expect(videoBadge(item), '2160p · Dolby Vision');
  });
}
