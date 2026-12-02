import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/emby/cached.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/windows_ime.dart';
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

  test('old global trust is ignored and only opted-in servers persist an exception', () async {
    await state.put('net.ignoreCertificates', true);
    await state.put('servers', '[${_serverJson()}]');
    final c = container();
    expect(c.read(embyProvider)!.ignoreCertificateErrors, isFalse);
    c.read(serversProvider.notifier).put(_server.copyWith(ignoreCertificateErrors: true));
    expect(container().read(embyProvider)!.ignoreCertificateErrors, isTrue);
  });

  test('adding another server preserves the current server even when sorted first', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final c = container();
    c.read(serversProvider.notifier).put(_server);
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    http.listen((request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(request.uri.path.endsWith('/AuthenticateByName')
          ? {'User': {'Id':'new-user','Name':'Local'}, 'AccessToken':'fixture', 'ServerId':'new'}
          : {'Id':'new', 'ServerName':'A first'}));
      await request.response.close();
    });
    // This unit fixture answers absolute HTTP requests as the published listener.
    publishCore('seal:fixture@127.0.0.1:${http.port}');
    addTearDown(() => publishCore(null));
    await c.read(serversProvider.notifier).login('http://library.test', 'Local', '', makeCurrent: false);
    expect(c.read(serversProvider).first.name, 'A first');
    expect(container().read(currentServerProvider)?.id, _server.id);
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
    Future<void> pumpApp(WidgetTester tester, {bool signedIn = true, StubResponse? respond}) async {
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
          embyProvider.overrideWithValue(stubClient(StubHttpAdapter(respond ?? (r) => _fakeServer(r.path)))),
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

    testWidgets('server list opens a compact dialog with IME protection and returns to the list', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('服务器').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加服务器'));
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.descendant(of: find.byType(PasswordImeScope), matching: find.byType(PasswordBox)), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      expect(find.text('添加服务器'), findsOneWidget);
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

    testWidgets('narrow detail shows tagline, every genre, and an exact resume position', (tester) async {
      await pumpApp(tester, respond: (r) => r.path.endsWith('/Items/m1') ? {
        'Id': 'm1', 'Type': 'Movie', 'Name': 'Big Buck Bunny', 'Taglines': ['Five tags'],
        'Genres': ['Genre 1', 'Genre 2', 'Genre 3', 'Genre 4', 'Genre 5'],
        'UserData': {'PlaybackPositionTicks': 43350000000},
        'MediaSources': [{'Id': 'source1', 'Container': 'mkv'}],
      } : _fakeServer(r.path));
      await tester.tap(find.text('Big Buck Bunny').first);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(540, 800);
      await tester.pumpAndSettle();
      expect(find.text('Five tags'), findsOneWidget);
      expect(find.widgetWithText(Button, 'Genre 5'), findsOneWidget);
      expect(find.textContaining('1:12:15'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('detail request failure keeps the tapped item and offers retry', (tester) async {
      var fail = true;
      await pumpApp(tester, respond: (r) => r.path.endsWith('/Items/m1') && fail
          ? (503, <String, Object?>{}) : _fakeServer(r.path));
      await tester.tap(find.text('Big Buck Bunny').first);
      await tester.pumpAndSettle();
      expect(find.text('Big Buck Bunny'), findsOneWidget);
      expect(find.textContaining('未能更新详情'), findsOneWidget);
      fail = false;
      final retry = find.descendant(of: find.byType(InfoBar), matching: find.byType(Button));
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(find.text('A rabbit has a bad day.'), findsOneWidget);
    });

    testWidgets('failed favorite write disables repeat clicks and rolls the icon back', (tester) async {
      final response = Completer<Object?>();
      var writes = 0;
      await pumpApp(tester, respond: (r) {
        if (r.method == 'POST' && r.path.contains('/FavoriteItems/')) {
          writes++;
          return response.future;
        }
        return _fakeServer(r.path);
      });
      await tester.tap(find.text('Big Buck Bunny').first);
      await tester.pumpAndSettle();
      final heart = find.descendant(of: find.byType(IconButton), matching: find.byIcon(FluentIcons.heart));
      await tester.ensureVisible(heart.last);
      await tester.tap(heart.last);
      await tester.pump();
      final filled = find.byIcon(FluentIcons.heart_fill);
      expect(tester.widget<IconButton>(find.ancestor(of: filled, matching: find.byType(IconButton))).onPressed, isNull);
      await tester.tap(filled);
      for (var i = 0; i < 12 && writes == 0; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(writes, 1);
      response.complete((503, <String, Object?>{}));
      await tester.pumpAndSettle();
      expect(filled, findsNothing);
      expect(find.byType(InfoBar), findsOneWidget);
    });

    testWidgets('the pane toggle collapses the pane and expanding restores it', (tester) async {
      await pumpApp(tester);
      final toggle = find.byIcon(WindowsIcons.global_nav_button);
      void expectAligned() => expect(tester.getCenter(toggle).dx,
          closeTo(tester.getCenter(find.byIcon(FluentIcons.home)).dx, 0.5));
      expectAligned();
      expect(find.byTooltip('收起导航'), findsOneWidget);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(state.get('nav.collapsed'), isTrue);
      expectAligned();
      expect(find.byTooltip('展开导航'), findsOneWidget);
      expect(find.text('首页'), findsNothing, reason: 'collapsed pane shows icons only');

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(state.get('nav.collapsed'), isFalse);
      expect(find.text('首页'), findsOneWidget);
    });

    testWidgets('dragging the pane edge resizes it and the width is remembered', (tester) async {
      await pumpApp(tester);
      final handle = find.byKey(const Key('paneResize'));
      expect(handle, findsOneWidget);

      await tester.drag(handle, const Offset(60, 0));
      await tester.pumpAndSettle();
      expect((state.get('nav.width') as double), closeTo(380, 1));
    });

    testWidgets('a narrow window opens and closes the pane with the same toggle', (tester) async {
      await pumpApp(tester);
      tester.view.physicalSize = const Size(520, 800);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paneResize')), findsNothing);

      // The closed pane still builds its items off-canvas, so ask the pane itself.
      bool isOpen() => tester.state<NavigationViewState>(find.byType(NavigationView)).isMinimalPaneOpen;

      final toggle = find.byIcon(WindowsIcons.global_nav_button);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(isOpen(), isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(isOpen(), isFalse);
    });
  });
}

String _serverJson() =>
    '{"id":"s1:user-1","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}],"route":0}';
