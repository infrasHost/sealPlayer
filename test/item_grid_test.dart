import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/item_grid.dart';
import 'package:sealplayer2/core/widgets/skeleton.dart';

import 'support/fake_emby.dart';

const _server = Server(
  id: 'account',
  name: 'Home',
  username: 'me',
  userId: 'user-1',
  routes: [ServerRoute(name: '', url: 'http://example.test')],
);

Map<String, Object?> _item(int index) => {
  'Id': 'item-$index',
  'Name': 'Item $index',
  'Type': 'Movie',
};

Future<void> _advance(WidgetTester tester) async {
  for (var count = 0; count < 8; count++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;

  setUp(() async {
    state = await Hive.openBox<Object?>('grid-state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('grid-cache', bytes: Uint8List(0));
  });

  tearDown(Hive.close);

  Future<void> pump(
    WidgetTester tester,
    ItemQuery query,
    StubHttpAdapter adapter,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          currentServerProvider.overrideWithValue(_server),
          embyProvider.overrideWithValue(stubClient(adapter)),
        ],
        child: FluentApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: ScaffoldPage(content: ItemGrid(query: query)),
        ),
      ),
    );
    await _advance(tester);
  }

  testWidgets('first retry replaces the error with loading cards immediately', (
    tester,
  ) async {
    final pending = Completer<Object?>();
    var failing = true;
    await pump(
      tester,
      const ItemQuery(),
      StubHttpAdapter((_) => failing ? (503, {}) : pending.future),
    );
    failing = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(SkeletonCard), findsWidgets);
    pending.complete(emptyItems());
    await _advance(tester);
    expect(find.byType(SkeletonCard), findsNothing);
  });

  testWidgets('an expired account can sign in above the saved posters', (
    tester,
  ) async {
    const query = ItemQuery();
    await cache.put('account|grid|${query.key}', jsonEncode([_item(0)]));
    await pump(tester, query, StubHttpAdapter((_) => (401, {})));
    final signIn = find.byKey(const ValueKey('signInAgain:account'));
    expect(
      tester.getBottomLeft(signIn).dy,
      lessThan(tester.getTopLeft(find.text('Item 0')).dy),
    );
  });

  testWidgets('first-page refresh retry requests StartIndex zero again', (
    tester,
  ) async {
    const query = ItemQuery(parentId: 'library');
    await cache.put(
      'account|grid|${query.key}',
      jsonEncode([BaseItem.fromJson(_item(0)).toJson()]),
    );
    final starts = <String?>[];
    var failing = true;
    final adapter = StubHttpAdapter((request) {
      if (request.path.endsWith('/Items')) {
        final start = request.queryParameters['StartIndex']?.toString();
        starts.add(start);
        return failing
            ? (503, {})
            : {
                'Items': [_item(0)],
                'TotalRecordCount': 1,
              };
      }
      return emptyItems();
    });
    await pump(tester, query, adapter);
    expect(starts, ['0']);
    expect(find.text('Showing saved items'), findsOneWidget);
    expect(find.text('Item 0'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    failing = false;
    await tester.tap(find.text('Retry'));
    await _advance(tester);
    expect(starts, ['0', '0']);
    expect(find.text('Item 0'), findsOneWidget);
  });

  testWidgets('failed later page retry preserves its original offset', (
    tester,
  ) async {
    const query = ItemQuery(parentId: 'library');
    final starts = <String?>[];
    var failPage = true;
    final adapter = StubHttpAdapter((request) {
      if (!request.path.endsWith('/Items')) return emptyItems();
      final start = request.queryParameters['StartIndex']?.toString();
      starts.add(start);
      if (start == '100' && failPage) return (503, {});
      final offset = int.parse(start!);
      return {
        'Items': [
          for (var index = offset; index < offset + 100; index++) _item(index),
        ],
        'TotalRecordCount': 250,
      };
    });
    await pump(tester, query, adapter);
    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await _advance(tester);
    expect(starts, ['0', '100']);
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Retry'), findsOneWidget);

    failPage = false;
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await _advance(tester);
    expect(starts, ['0', '100', '100']);
  });
}
