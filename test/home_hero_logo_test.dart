import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/media.dart';

import 'support/fake_emby.dart';

const _serverJson =
    '{"id":"s1:user-1","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}],"route":0}';

const _movie = {
  'Id': 'm1',
  'Name': 'Hero Movie',
  'Type': 'Movie',
  'ProductionYear': 2008,
  'ImageTags': {'Primary': 'poster', 'Logo': 'hero-logo'},
  'BackdropImageTags': ['backdrop'],
};

Map<String, Object?> _items(List<Object?> items) => {
  'Items': items,
  'TotalRecordCount': items.length,
};

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;

  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  testWidgets(
    'the hero uses the logo and still shows the title before the year',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      state.put('locale', 'en');
      state.put('servers', '[$_serverJson]');

      final adapter = StubHttpAdapter((request) {
        final path = request.path;
        if (path.endsWith('/Views')) {
          return _items([
            {
              'Id': 'v1',
              'Name': 'Films',
              'Type': 'CollectionFolder',
              'CollectionType': 'movies',
            },
          ]);
        }
        if (path.endsWith('/Items/Resume') || path.endsWith('/Items/Latest')) {
          return _items([]);
        }
        if (path.endsWith('/Items')) return _items([_movie]);
        return _items([]);
      });

      await tester.pumpWidget(
        ProviderScope(
          retry: (count, error) => null,
          overrides: [
            stateBoxProvider.overrideWithValue(state),
            cacheBoxProvider.overrideWithValue(cache),
            deviceIdProvider.overrideWithValue('test-device'),
            embyProvider.overrideWithValue(stubClient(adapter)),
          ],
          child: const SealApp(),
        ),
      );
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }

      final logo = find.byWidgetPredicate(
        (widget) => widget is EmbyImage && widget.type == 'Logo',
      );
      expect(logo, findsOneWidget);
      expect(tester.widget<EmbyImage>(logo).itemId, 'm1');
      expect(tester.widget<EmbyImage>(logo).tag, 'hero-logo');
      expect(find.text('Hero Movie  ·  2008'), findsOneWidget);
    },
  );
}
