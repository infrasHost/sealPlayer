import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/ticks.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/watch_history.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/features/servers/watch_history_dialog.dart';

import 'support/fake_emby.dart';

Map<String, Object?> _movie(String id, {int day = 1}) => {
  'Id': id,
  'Name': 'Film $id',
  'Type': 'Movie',
  'RunTimeTicks': secondsToTicks(120),
  'Path': 'private-path',
  'MediaSources': [
    {'Id': 'local', 'Path': 'private-address'},
  ],
  'UserData': {
    'LastPlayedDate': DateTime.utc(2024, 5, day).toIso8601String(),
    'PlaybackPositionTicks': secondsToTicks(60),
  },
};

Map<String, Object?> _page(List<Object?> items, {int? total}) => {
  'Items': items,
  'TotalRecordCount': total ?? items.length,
};

void main() {
  late ProviderContainer root;
  WatchHistory history() => root.read(watchHistoryProvider.notifier);
  late Box<Object?> state;
  late StubHttpAdapter adapter;
  final servers = [
    for (final id in ['a', 'b'])
      Server(
        id: id,
        name: 'Shared',
        username: id,
        userId: id,
        routes: const [ServerRoute(name: '', url: 'http://example.test')],
      ),
  ];

  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    await state.put(
      'servers',
      jsonEncode(servers.map((server) => server.toJson()).toList()),
    );
    adapter = StubHttpAdapter((_) => emptyItems());
    root = ProviderContainer(
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        accountClientProvider.overrideWith(
          (ref, id) => stubClient(adapter, userId: id),
        ),
      ],
    );
  });
  tearDown(() async {
    root.dispose();
    await Hive.close();
  });
  List<BaseItem> records(String accountId) =>
      root.read(accountHistoryProvider(accountId));

  test(
    'records progress across reloads, excludes jumps, and isolates accounts and episodes',
    () async {
      var time = 0;
      final tracker = history().track(
        'b',
        elapsed: () => Duration(seconds: time),
      );
      final first = BaseItem.fromJson(_movie('same'));
      final second = BaseItem(id: 'next', type: 'Episode', name: 'Next');
      void play(BaseItem item, int start, int end) {
        for (var seconds = start; seconds <= end; seconds++, time++) {
          tracker.advance(item, seconds.toDouble(), 120);
        }
      }

      play(first, 0, 0);
      tracker.suspend();
      time += 60;
      play(first, 84, 84);
      expect(tracker.pending, isNull);
      play(first, 85, 85);
      await tracker.pending;
      expect(records('a'), isEmpty);
      expect(
        records('b').single.userData!.playbackPositionTicks,
        secondsToTicks(85),
      );
      expect(root.read(lastWatchedProvider('b')), isNotNull);
      play(first, 86, 92);
      tracker.suspend();
      await tracker.pending;
      play(second, 0, 0);
      tracker.finish();
      await tracker.pending;
      root.invalidate(watchHistoryProvider);
      expect(
        records('b').single.userData!.playbackPositionTicks,
        secondsToTicks(92),
      );
      expect(jsonEncode(state.toMap()), isNot(contains('private-')));
      final next = root
          .read(watchHistoryProvider.notifier)
          .track('b', elapsed: () => Duration(seconds: time));
      for (var seconds = 0; seconds <= 3; seconds++, time++) {
        next.advance(second, seconds.toDouble(), 11);
      }
      next.suspend();
      next.finish();
      await next.pending;
      expect(records('b'), hasLength(2));
      expect(
        records('b').singleWhere((row) => row.id == 'next').userData!.played,
        isTrue,
      );
    },
  );

  test('sparse and repeated reports save only advancing playback', () async {
    var time = 0;
    final tracker = history().track(
      'a',
      elapsed: () => Duration(seconds: time),
    );
    final item = BaseItem(id: 'ep', type: 'Episode', name: 'Episode');
    void report(int seconds, double position) {
      time = seconds;
      tracker.advance(item, position, 1800);
    }

    report(0, 120);
    report(3, 120);
    expect(tracker.pending, isNull);
    report(6, 123.5);
    await tracker.pending;
    final initial = tracker.pending;
    expect(
      records('a').single.userData!.playbackPositionTicks,
      secondsToTicks(123.5),
    );
    report(9, 126);
    report(12, 129);
    report(15, 132);
    expect(tracker.pending, same(initial));
    report(18, 132);
    expect(tracker.pending, same(initial));
    report(21, 135);
    await tracker.pending;
    expect(
      records('a').single.userData!.playbackPositionTicks,
      secondsToTicks(135),
    );
    tracker.suspend();
    report(23, 1700);
    tracker.suspend();
    await tracker.pending;
    expect(
      records('a').single.userData!.playbackPositionTicks,
      secondsToTicks(135),
    );
  });

  test(
    'sync merges newer snapshots only, stops on repeated or undated pages and never writes to Emby',
    () async {
      var page = _page([_movie('same', day: 3)]);
      adapter = StubHttpAdapter((request) => page);
      await history().sync('a');
      await history().sync('b');
      page = _page([_movie('same'), _movie('older', day: 2)], total: 800);
      expect(await history().sync('b'), 1);
      expect(records('b').map((item) => item.id), ['same', 'older']);
      expect(root.read(lastWatchedProvider('b')), DateTime.utc(2024, 5, 3));
      expect(adapter.requests, hasLength(4));
      final query = adapter.requests.last.queryParameters;
      expect(query['Limit'], 100);
      expect(query['StartIndex'], 2);
      expect(query['SortBy'], 'DatePlayed');
      expect(query['SortOrder'], 'Descending');
      expect(query['IncludeItemTypes'], 'Movie,Episode');
      expect(query.containsKey('IsPlayed'), isFalse);
      page = _page([
        {..._movie('missing'), 'UserData': null},
      ], total: 200);
      expect(await history().sync('b'), 0);
      await history().remove('b', 'same');
      expect(records('b').single.id, 'older');
      page = _page([_movie('same', day: 5)]);
      expect(await history().sync('b'), 1);
      expect(root.read(lastWatchedProvider('b')), DateTime.utc(2024, 5, 5));
      expect(root.read(lastWatchedProvider('a')), DateTime.utc(2024, 5, 3));
      expect(
        adapter.requests.every((request) => request.method == 'GET'),
        isTrue,
      );
      expect(jsonEncode(state.toMap()), isNot(contains('private-')));
    },
  );

  test(
    'recent sorting and revealing private accounts keep the active login',
    () async {
      await state.put('serverPicker.sort', 'recent');
      expect(root.read(currentServerProvider)?.id, 'a');
      adapter = StubHttpAdapter((request) => _page([_movie('other')]));
      await history().sync('b');
      expect(root.read(visibleServersProvider).first.id, 'b');
      expect(root.read(currentServerProvider)?.id, 'a');
      await root
          .read(serversProvider.notifier)
          .put(servers.first.copyWith(isPrivate: true));
      root.read(prefCurrentServer.provider.notifier).set('a');
      expect(root.read(currentServerProvider)?.id, 'b');
      root.read(showPrivateServersProvider.notifier).set(true);
      expect(root.read(currentServerProvider)?.id, 'b');
      expect(root.read(visibleServersProvider), hasLength(2));
      root.invalidate(showPrivateServersProvider);
      expect(root.read(visibleServersProvider).single.id, 'b');
    },
  );

  test(
    'removing one account deletes its token and local history only',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'token.a': 'first',
        'token.b': 'second',
      });
      adapter = StubHttpAdapter((request) => _page([_movie('same')]));
      await history().sync('a');
      await history().sync('b');
      await root.read(serversProvider.notifier).remove('a');
      expect(await root.read(secureStorageProvider).readAll(), {
        'token.b': 'second',
      });
      root.invalidate(watchHistoryProvider);
      expect(records('a'), isEmpty);
      expect(records('b').single.id, 'same');
      expect(root.read(currentServerProvider)?.id, 'b');
    },
  );

  test(
    'sync follows dated pages and stops before the rest of the unwatched library',
    () async {
      adapter = StubHttpAdapter((request) {
        final offset = request.queryParameters['StartIndex'] as int;
        return _page([
          for (var index = 0; index < 100; index++)
            if (offset + index < 128)
              _movie('${offset + index}')
            else
              {'Id': 'new-${offset + index}', 'Type': 'Movie'},
        ], total: 10000);
      });
      expect(await history().sync('b'), 128);
      expect(adapter.requests, hasLength(3));
      expect(records('b'), hasLength(128));
      root
          .read(serversProvider.notifier)
          .put(servers.last.copyWith(isPrivate: true));
      expect(await history().sync('b'), 0);
      expect(adapter.requests, hasLength(3));
    },
  );

  test(
    'clearing an account also discards late replies from an earlier sync',
    () async {
      final response = Completer<Object?>();
      adapter = StubHttpAdapter((_) => response.future);
      final pending = history().sync('a');
      await history().clearAccount('a');
      response.complete(_page([_movie('same')]));
      expect(await pending, 0);
      expect(records('a'), isEmpty);
      expect(await history().sync('a'), 1);
    },
  );

  test(
    'losing access to the selected account cancels pagination and drops results',
    () async {
      final response = Completer<Object?>();
      adapter = StubHttpAdapter((_) => response.future);
      final pending = history().sync('b');
      await state.put('servers', jsonEncode([servers.first.toJson()]));
      root.invalidate(serversProvider);
      response.complete(_page([_movie('same')], total: 200));
      expect(await pending, 0);
      expect(records('b'), isEmpty);
      expect(adapter.requests, hasLength(1));
    },
  );

  testWidgets(
    'history belongs to the selected account, reflows, confirms deletion and opens details or resume',
    (tester) async {
      var offline = false;
      adapter = StubHttpAdapter(
        (request) => offline
            ? (503, {})
            : _page([
                {
                  ..._movie('ep', day: 2),
                  'Type': 'Episode',
                  'SeriesName': 'Show',
                  'IndexNumber': 10,
                  'ParentIndexNumber': 1,
                },
                _movie('movie'),
              ]),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Center(
              child: Button(
                onPressed: () => showWatchHistory(context, servers.last),
                child: const Text('Open'),
              ),
            ),
          ),
          for (final route in ['item', 'play'])
            GoRoute(
              path: '/$route/:id',
              builder: (context, state) => Text(state.uri.toString()),
            ),
        ],
      );
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: root,
          child: FluentApp.router(
            locale: const Locale('en'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      Future<void> tap(Finder target) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Open'));
      expect(adapter.requests, isEmpty);
      await tap(find.text('Sync'));
      expect(adapter.requests.single.path, '/Users/b/Items');
      expect(records('a'), isEmpty);
      expect(find.text('S1:E10 - Film ep'), findsOneWidget);
      final first = find.byKey(const ValueKey('history.ep'));
      final second = find.byKey(const ValueKey('history.movie'));
      expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
      expect(
        ProviderScope.containerOf(
          tester.element(find.byType(EmbyImage).first),
          listen: false,
        ).read(currentServerProvider)!.id,
        'b',
      );
      tester.view.physicalSize = const Size(380, 740);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(first).dx, tester.getTopLeft(second).dx);
      expect(find.byTooltip('Resume').first.hitTestable(), findsOneWidget);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpAndSettle();
      offline = true;
      await tap(find.text('Sync'));
      expect(find.textContaining('Sync failed'), findsOneWidget);
      await tap(find.byTooltip('Delete local entry').last);
      await tap(find.text('Cancel'));
      expect(records('b'), hasLength(2));
      await tap(find.byTooltip('Delete local entry').last);
      await tap(find.text('Delete'));
      expect(records('b'), hasLength(1));
      await tap(find.text('Show'));
      expect(find.text('/item/ep?account=b'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tap(find.text('Open'));
      await tap(find.byTooltip('Resume'));
      expect(find.text('/play/ep?start=600000000&account=b'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tap(find.text('Open'));
      await tap(find.byTooltip('Clear local history'));
      await tap(find.text('Clear'));
      expect(records('b'), isEmpty);
      expect(root.read(currentServerProvider)!.id, 'a');
      expect(adapter.requests, hasLength(2));
    },
  );
}
