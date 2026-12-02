import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/account_scope.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/detail/detail_page.dart';
import 'package:sealplayer2/features/detail/detail_playback.dart';
import 'package:sealplayer2/features/search/search_page.dart';
import 'package:sealplayer2/player/playback_reporter.dart';
import 'support/fake_emby.dart';

void main() {
  late ProviderContainer root;
  late Map<String, StubHttpAdapter> adapters;
  late Box<Object?> cache;
  final delayed = Completer<Object?>();
  var offline = false;
  Map<String, Object?> page(List<Object?> items) => {
    'Items': items,
    'TotalRecordCount': items.length,
  };
  setUp(() async {
    final state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
    final servers = [
      for (final id in ['a', 'b'])
        Server(
          id: id,
          name: 'Shared',
          username: id,
          userId: id,
          routes: const [
            ServerRoute(name: 'primary', url: 'http://host.test'),
            ServerRoute(name: 'alternate', url: 'http://alt.test'),
          ],
        ),
    ];
    await state.putAll({
      'locale': 'en',
      'servers': jsonEncode(servers.map((s) => s.toJson()).toList()),
      'currentServer': 'a',
    });
    offline = false;
    adapters = {
      for (final id in ['a', 'b'])
        id: StubHttpAdapter((r) {
          final term = r.queryParameters['SearchTerm'];
          final movie = {'Id': 'same', 'Name': '$id result', 'Type': 'Movie'};
          if (r.path.endsWith('/Views')) {
            return offline && id == 'b'
                ? (503, {})
                : page([
                    {
                      'Id': 'lib',
                      'Name': 'Movies',
                      'CollectionType': 'movies',
                      'Type': 'CollectionFolder',
                    },
                  ]);
          }
          if (term == 'slow' && id == 'b') return delayed.future;
          if (term != null && r.queryParameters['IncludeItemTypes'] != 'Person') {
            return page([movie]);
          }
          if (r.path.endsWith('/Items/same')) {
            return {...movie, 'Overview': 'source $id'};
          }
          if (r.path.endsWith('/Latest')) return [];
          return emptyItems();
        }),
    };
    root = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        deviceIdProvider.overrideWithValue('fixture'),
        accountClientProvider.overrideWith((ref, id) {
          final server = ref.watch(savedAccountProvider(id));
          return server == null
              ? null
              : stubClient(
                  adapters[id]!,
                  server: server.url,
                  userId: id,
                  token: 'fixture-$id',
                );
        }),
      ],
    );
  });
  tearDown(() async {
    root.dispose();
    await Hive.close();
  });
  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(1400, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      UncontrolledProviderScope(container: root, child: const SealApp()),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'only explicit all-search queries B; stale replies lose; details and favorite stay on B',
    (t) async {
      await pump(t);
      final field = find.byKey(const Key('browseSearch'));
      await t.enterText(field, 'slow');
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      expect(adapters['b']!.requests, isEmpty);
      final toggle = find.byKey(const Key('searchScope'));
      String? scopeHint() => t.widget<Tooltip>(find.ancestor(of: toggle, matching: find.byType(Tooltip)).first).message;
      expect(scopeHint(), 'Searching this server. Click to search all servers.');
      await t.tap(toggle);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('a')),
          matching: find.text('a result'),
        ),
        findsOneWidget,
      );
      expect(
        adapters['b']!.requests.where(
          (r) => r.queryParameters['SearchTerm'] == 'slow',
        ),
        isNotEmpty,
      );
      await t.enterText(field, 'next');
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      delayed.complete(
        page([
          {'Id': 'old', 'Name': 'stale B', 'Type': 'Movie'},
        ]),
      );
      await t.pumpAndSettle();
      expect(find.text('stale B'), findsNothing);
      await t.tap(find.text('b result'));
      await t.pumpAndSettle();
      expect(find.text('source b'), findsOneWidget);
      expect(find.text('Shared · b'), findsOneWidget);
      await t.tap(find.byIcon(FluentIcons.heart).last);
      await t.pumpAndSettle();
      expect(
        adapters['b']!.requests.any(
          (r) => r.path.contains('/Users/b/FavoriteItems/same'),
        ),
        isTrue,
      );
      expect(
        adapters['a']!.requests.any(
          (r) => r.path.endsWith('/FavoriteItems/same'),
        ),
        isFalse,
      );
      root.read(routerProvider).pop();
      await t.pumpAndSettle();
      expect(t.widget<TextBox>(field).controller!.text, 'next');
      expect(root.read(searchAllProvider), isTrue);
      expect(scopeHint(), 'Searching all servers. Click to search this server.');
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(root.read(searchAllProvider), isFalse);
      expect(t.widget<TextBox>(field).controller!.text, 'next');
      expect(find.text('b result'), findsNothing);
      expect(find.byKey(const Key('serverPicker')), findsNothing);
      await t.tap(find.bySemanticsLabel('Back').first);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('serverPicker')), findsOneWidget);
      expect(root.read(searchAllProvider), isFalse);
      expect(root.read(currentServerProvider)?.id, 'a');
    },
  );
  testWidgets(
    'cached/offline B cannot blank the A row; retry and navigation target B',
    (t) async {
      await cache.put(
        'b|views',
        jsonEncode([
          {'Id': 'lib', 'Name': 'B cached library', 'Type': 'CollectionFolder'},
        ]),
      );
      offline = true;
      await pump(t);
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      expect(find.text('Movies'), findsOneWidget);
      expect(find.text('B cached library'), findsOneWidget);
      expect(find.text('Showing saved libraries'), findsOneWidget);
      final previous = adapters['a']!.requests.length;
      offline = false;
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text('Movies'), findsNWidgets(2));
      expect(adapters['a']!.requests.length, previous);
      await t.tap(find.text('Movies').last);
      await t.pumpAndSettle();
      expect(find.text('Shared · b'), findsOneWidget);
      expect(
        adapters['b']!.requests.any(
          (r) => r.queryParameters['ParentId'] == 'lib',
        ),
        isTrue,
      );
      expect(root.read(currentServerProvider)?.id, 'a');
    },
  );
  testWidgets('removed account route never falls back to default credentials', (
    t,
  ) async {
    await pump(t);
    final previous = adapters['a']!.requests.length;
    root.read(routerProvider).push('/item/same?account=removed');
    await t.pumpAndSettle();
    expect(
      find.text('This server account is no longer available.'),
      findsOneWidget,
    );
    expect(adapters['a']!.requests.length, previous);
  });
  test(
    'identical item IDs keep source selection, alternate route and progress separate',
    () async {
      final a = root.listen(accountContainerProvider('a'), (_, _) {}).read();
      final b = root.listen(accountContainerProvider('b'), (_, _) {}).read();
      expect((await b.read(itemProvider('same').future)).name, 'b result');
      expect((await a.read(itemProvider('same').future)).name, 'a result');
      b
          .read(detailSelectionProvider('same').notifier)
          .chooseSource('b-version');
      expect(a.read(detailSelectionProvider('same')).sourceId, isNull);
      b
          .read(serversProvider.notifier)
          .put(b.read(currentServerProvider)!.copyWith(route: 1));
      expect(b.read(embyProvider)!.serverUrl, 'http://alt.test');
      expect(a.read(embyProvider)!.serverUrl, 'http://host.test');
      final report = PlaybackReporter(
        b.read(embyProvider)!,
        itemId: 'same',
        mediaSourceId: 'b-version',
        playSessionId: 'fixture',
        playMethod: PlayMethod.directPlay,
        read: () => (
          position: 23.0,
          paused: false,
          muted: false,
          volume: 100,
          speed: 1.0,
          audioIndex: null,
          subtitleIndex: null,
        ),
      );
      await report.tick();
      await report.stopped();
      expect(
        adapters['b']!.requests.any(
          (r) =>
              r.path.endsWith('/Playing/Stopped') &&
              r.headers['X-Emby-Token'] == 'fixture-b',
        ),
        isTrue,
      );
      expect(
        adapters['a']!.requests.any(
          (r) => r.path.contains('/Sessions/Playing'),
        ),
        isFalse,
      );
      expect(root.read(currentServerProvider)?.id, 'a');
    },
  );
}
