// Every intentional Home click reloads the Home providers once, re-clicks too.
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';

import 'support/fake_emby.dart';

const _serverJson =
    '{"id":"s1:user-1","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}],"route":0}';

const _movie = {
  'Id': 'm1',
  'Name': 'Refresh Movie',
  'Type': 'Movie',
  'ProductionYear': 2008,
  'ImageTags': {'Primary': 'tag'},
  'BackdropImageTags': ['backdrop'],
};

Map<String, Object?> _items(List<Object?> items) => {'Items': items, 'TotalRecordCount': items.length};

// Image requests are intentionally pending. Advance finite navigation and hover
// transitions without waiting for the repeating image placeholder to settle.
Future<void> _advance(WidgetTester t) async {
  for (var i = 0; i < 6; i++) { await t.pump(const Duration(milliseconds: 100)); }
}

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;

  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  testWidgets('hiding all home modules skips the hero, lists, and artwork requests', (tester) async {
    await state.putAll({'servers':'[$_serverJson]','home.hideLibraries':true,'home.hideResume':true,'home.hideHero':true});
    final adapter = StubHttpAdapter((_)=>emptyItems());
    await tester.pumpWidget(ProviderScope(overrides:[
      stateBoxProvider.overrideWithValue(state),cacheBoxProvider.overrideWithValue(cache),
      deviceIdProvider.overrideWithValue('test-device'),embyProvider.overrideWithValue(stubClient(adapter)),
    ],child:const SealApp()));
    await _advance(tester);
    expect(adapter.requests,isEmpty);
  });

  testWidgets('each Home click re-requests views, hero, resume and latest once; frames do not', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    state.put('locale', 'zh');
    state.put('servers', '[$_serverJson]');

    var views = 0, hero = 0, resume = 0, latest = 0;
    final adapter = StubHttpAdapter((request) {
      final path = request.path;
      if (path.endsWith('/Views')) {
        views++;
        return _items([
          {'Id': 'v1', 'Name': 'Films', 'Type': 'CollectionFolder', 'CollectionType': 'movies'},
        ]);
      }
      if (path.endsWith('/Items/Resume')) {
        resume++;
        return _items([]);
      }
      if (path.endsWith('/Items/Latest')) {
        latest++;
        return _items([_movie]);
      }
      if (path.endsWith('/Items')) {
        hero++;
        return _items([_movie]);
      }
      return _items([]);
    });

    await tester.pumpWidget(ProviderScope(
      retry: (count, error) => null,
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        deviceIdProvider.overrideWithValue('test-device'),
        embyProvider.overrideWithValue(stubClient(adapter)),
      ],
      child: const SealApp(),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect((views, hero, resume, latest), (1, 1, 1, 1));

    final home = find.byIcon(FluentIcons.home).first;
    await tester.tap(home);
    await _advance(tester);
    expect((views, hero, resume, latest), (2, 2, 2, 2), reason: 'one reload per click');

    // Re-clicking the already-selected page still reloads it.
    await tester.tap(home);
    await _advance(tester);
    expect((views, hero, resume, latest), (3, 3, 3, 3));

    // A layout rebuild (window resize) is not a click: no reload.
    tester.view.physicalSize = const Size(1300, 900);
    await _advance(tester);
    await tester.pump(const Duration(seconds: 1));
    expect((views, hero, resume, latest), (3, 3, 3, 3), reason: 'rebuilds do not reload');

    final refresh = find.byKey(const Key('refreshRotation'));
    final rotation = find.descendant(of: refresh, matching: find.byType(RotationTransition));
    await tester.tap(refresh);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    final angle = tester.widget<RotationTransition>(rotation).turns.value;
    expect(angle, greaterThan(0));
    expect(angle, lessThan(1));
    await _advance(tester);
    expect(tester.widget<RotationTransition>(rotation).turns.value, 1);
    expect((views, hero, resume, latest), (4, 4, 4, 4));

    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(refresh);
    await _advance(tester);
    expect(tester.widget<RotationTransition>(rotation).turns.value, 1);
    expect((views, hero, resume, latest), (5, 5, 5, 5));
  });
}
