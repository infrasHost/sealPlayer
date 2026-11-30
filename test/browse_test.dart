import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/emby/cached.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/servers/login_page.dart';

import 'support/fake_emby.dart';

const _server = Server(
  id: 's1:user-1',
  name: 'Home',
  username: 'me',
  userId: 'user-1',
  routes: [ServerRoute(name: '', url: 'http://example.test')],
);

Map<String, Object?> _items(List<Map<String, Object?>> items) => {'Items': items, 'TotalRecordCount': items.length};

/// A tiny server: one movie library holding one movie.
Object? _fakeServer(String path) {
  const movie = {'Id': 'm1', 'Name': 'Big Buck Bunny', 'Type': 'Movie', 'ProductionYear': 2008};
  if (path.endsWith('/Views')) {
    return _items([
      {'Id': 'v1', 'Name': 'Films', 'Type': 'CollectionFolder', 'CollectionType': 'movies'},
    ]);
  }
  if (path.endsWith('/Items/Latest')) return [movie];
  if (path.endsWith('/Items/m1')) return {...movie, 'Overview': 'A rabbit has a bad day.'};
  if (path.endsWith('/Items')) return _items([movie]);
  return _items([]);
}

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;

  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  ProviderContainer container({EmbyClient? client}) {
    final c = ProviderContainer(
      retry: (count, error) => null,
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        deviceIdProvider.overrideWithValue('test-device'),
        if (client != null) embyProvider.overrideWithValue(client),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('normalizeServerUrl adds the scheme only when it is missing', () {
    expect(normalizeServerUrl(' emby.lan:8096 '), 'http://emby.lan:8096');
    expect(normalizeServerUrl('https://emby.example.com'), 'https://emby.example.com');
    expect(normalizeServerUrl('  '), '');
  });

  test('servers persist, and the current one falls back to the first', () {
    final c = container();
    expect(c.read(currentServerProvider), isNull);
    c.read(serversProvider.notifier).put(_server);
    c.read(serversProvider.notifier).put(_server.copyWith(route: 0, name: 'Renamed'));

    final reopened = container();
    expect(reopened.read(serversProvider).single.name, 'Renamed');
    expect(reopened.read(currentServerProvider)!.url, 'http://example.test');
    expect(reopened.read(embyProvider)!.credentials.userId, 'user-1');
  });

  test('cachedItems shows the cache first, refreshes it, and keeps it when the server fails', () async {
    state.put('servers', '[${_serverJson()}]');
    var fail = false;
    final provider = StreamProvider.autoDispose<List<BaseItem>>(
      (ref) => cachedItems(ref, 'k', (client) async {
        if (fail) throw EmbyApiException('down');
        return [BaseItem(id: '1', name: 'fresh')];
      }),
    );
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));

    final first = container(client: client);
    final seen = <String>[];
    first.listen(provider, (_, next) {
      if (next.hasValue) seen.add(next.requireValue.map((i) => i.name).join());
    }, fireImmediately: true);
    await first.read(provider.future);
    await pumpEventQueue();
    expect(seen, ['fresh']);

    fail = true;
    final second = container(client: client);
    final sub = second.listen(provider, (_, _) {});
    await pumpEventQueue();
    final value = sub.read();
    expect(value.hasError, isTrue);
    expect(value.value!.single.name, 'fresh', reason: 'cached list stays visible');
  });

  group('browsing', () {
    Future<void> pumpApp(WidgetTester tester, {bool signedIn = true}) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      state.put('locale', 'zh');
      if (signedIn) state.put('servers', '[${_serverJson()}]');
      await tester.pumpWidget(ProviderScope(
        retry: (count, error) => null,
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          deviceIdProvider.overrideWithValue('test-device'),
          embyProvider.overrideWithValue(stubClient(StubHttpAdapter((r) => _fakeServer(r.path)))),
        ],
        child: const SealApp(),
      ));
      await tester.pumpAndSettle();
      // Rows load after the libraries do, with nothing animating in between to wait on.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('first launch shows the sign-in page', (tester) async {
      await pumpApp(tester, signedIn: false);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(PasswordBox), findsOneWidget);
    });

    testWidgets('home, library wall and detail show the server content', (tester) async {
      await pumpApp(tester);
      expect(find.text('最新 · Films'), findsOneWidget);
      expect(find.text('Big Buck Bunny'), findsOneWidget);

      await tester.tap(find.byIcon(FluentIcons.library));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Films'));
      await tester.pumpAndSettle();
      expect(find.text('按名称'), findsOneWidget);

      await tester.tap(find.text('Big Buck Bunny'));
      await tester.pumpAndSettle();
      expect(find.text('A rabbit has a bad day.'), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
    });
  });
}

String _serverJson() =>
    '{"id":"s1:user-1","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}],"route":0}';
