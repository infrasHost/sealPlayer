import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/emby/cached.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/router/panel_buttons.dart';
import 'package:sealplayer2/features/beacon/beacon_panel.dart';
import 'package:sealplayer2/features/network/network_panel.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_widgets.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/library_prefs.dart';
import 'package:sealplayer2/core/widgets/media_title.dart';
import 'package:sealplayer2/features/detail/detail_sections.dart' show ChaptersSection;
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/media.dart' show BackButton;
import 'package:sealplayer2/core/widgets/windows_ime.dart';
import 'package:sealplayer2/features/detail/detail_page.dart';
import 'package:sealplayer2/features/home/home_page.dart';
import 'package:sealplayer2/features/library/library_page.dart';
import 'package:sealplayer2/features/search/search_page.dart';
import 'package:sealplayer2/features/seerr/seerr_providers.dart';
import 'package:sealplayer2/features/seerr/seerr_widgets.dart';
import 'package:sealplayer2/features/servers/server_dialog.dart';
import 'package:sealplayer2/features/servers/login_page.dart';
import 'package:sealplayer2/features/settings/network_settings.dart';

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
    c.read(serversProvider.notifier).put(_server.copyWith(routes: const [
      ServerRoute(name: '', url: 'https://example.test', ignoreCertificateErrors: true),
    ]));
    expect(container().read(embyProvider)!.ignoreCertificateErrors, isTrue);
  });

  Future<List<String?>> serveLogin() async {
    FlutterSecureStorage.setMockInitialValues({});
    final routes = <String?>[];
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    http.listen((request) async {
      routes.add(request.headers.value(HttpHeaders.proxyAuthorizationHeader));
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
    return routes;
  }

  test('adding another server preserves the current server and manual order', () async {
    await serveLogin();
    final c = container();
    c.read(serversProvider.notifier).put(_server);
    await c.read(serversProvider.notifier).login('http://library.test', 'Local', '', makeCurrent: false);
    expect(c.read(serversProvider).map((server) => server.name), ['Home', 'A first']);
    expect(container().read(currentServerProvider)?.id, _server.id);
  });

  test('cachedItems shows the cache first, refreshes it, and keeps it when the server fails', () async {
    state.put('servers', '[${_serverJson()}]');
    var fail = false;
    final provider = StreamProvider.autoDispose<List<BaseItem>>(
      (ref) => cachedItems(ref, 'k', (client) async {
        if (fail) throw EmbyApiException('down');
        return [BaseItem(id: '1', name: 'fresh')];
      }), dependencies: [currentServerProvider, embyProvider],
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

    await state.put('cache.data', false);
    final withoutCache = container(client: client).listen(provider, (_, _) {});
    await pumpEventQueue();
    expect(withoutCache.read().hasError, isTrue);
    expect(withoutCache.read().hasValue, isFalse, reason: 'the saved copy is disabled');
  });

  test('a new cached list evicts only one entry at capacity', () async {
    await cache.putAll({
      'a|resume': '[]',
      'a|hero|today': '[]',
      for (var index = 0; index < 298; index++) 'b|grid|$index': '[]',
    });
    await cacheItemList(cache, 'a|resume', const []);
    await cacheItemList(cache, 'a|views', const []);
    expect(cache.length, 300);
    expect(cache.keys.where((key) => key.startsWith('b|grid|')), hasLength(297));
    await Future.wait([
      cacheItemList(cache, 'c|grid|new', const []),
      cacheItemList(cache, 'b|latest|films', const []),
    ]);
    expect(cache.length, 300);
    expect(cache.keys.where((key) => key.startsWith('b|grid|')), hasLength(295));
    expect(cache.keys, containsAll(['a|resume', 'a|hero|today', 'a|views', 'c|grid|new', 'b|latest|films']));
  });

  group('browsing', () {
    Future<void> pumpApp(WidgetTester tester, {
      bool signedIn = true,
      StubResponse? respond,
      NetworkBoot? boot,
      bool discover = false,
      String locale = 'zh',
    }) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (!signedIn) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      state.put('locale', locale);
      if (signedIn) {
        final server = discover ? _server.copyWith(seerrUrl: 'https://requests.test') : _server;
        state.put('servers', jsonEncode([server.toJson()]));
      }
      await tester.pumpWidget(ProviderScope(
        retry: (count, error) => null,
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          if (boot != null) networkBootProvider.overrideWithValue(boot),
          if (discover) seerrSessionProvider.overrideWith((ref) async => throw StateError('Offline')),
          diskProbeProvider.overrideWithValue((_) async => const DiskSpace(8 << 30)),
          deviceIdProvider.overrideWithValue('test-device'),
          accountClientProvider.overrideWith((ref, id) => stubClient(StubHttpAdapter(respond ?? (r) => _fakeServer(r.path)))),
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
      expect(find.byType(WindowChromeButtons), findsOneWidget);
      expect(tester.widget<WindowChromeScope>(find.byType(WindowChromeScope)).active, isTrue);
      expect(find.byType(PasswordBox), findsOneWidget);
      final input = find.descendant(of: find.byKey(const Key('serverHost')), matching: find.byType(EditableText));
      expect(tester.widget<EditableText>(input).selectionColor, SealColors.glassSelected);
      expect(tester.getCenter(find.text('连接你的媒体库')).dx, 1050);
      expect(tester.getCenter(input).dx, lessThan(700));
      expect(tester.widget<RepeatingAnimationBuilder<double>>(find.byType(RepeatingAnimationBuilder<double>)).paused, isTrue);
      await tester.enterText(find.byKey(const Key('serverHost')), 'library.test');
      tester.view.physicalSize = const Size(360, 520);
      await tester.pumpAndSettle();
      expect(find.text('连接你的媒体库'), findsNothing);
      expect(find.text('添加 Emby 服务器'), findsOneWidget);
      expect(tester.widget<EditableText>(input).controller.text, 'library.test');
      expect(find.byKey(const Key('serverSubmit')).hitTestable(), findsOneWidget);
    });

    for (final openSettings in [true, false]) {
      testWidgets('signed-in system warning can ${openSettings ? 'open settings' : 'be dismissed'}', (tester) async {
        final boot = NetworkBoot(state, () async => null, (_) async {}, Directory('.'))
          ..phase = BootPhase.ready
          ..announcement = openSettings ? '' : 'replaced'
          ..profile = const NetworkProfile(NetworkMode.direct, others: NetworkRoute.system);
        addTearDown(boot.shutdown);
        await pumpApp(tester, boot: boot);
        final warning = find.byKey(const Key('systemProxyWarning'));
        expect(warning, findsOneWidget);
        final caption = tester.getRect(find.byType(WindowChromeButtons));
        expect(caption.top, 12);
        expect(tester.getRect(warning).left, 24);
        expect(tester.getRect(warning).right, caption.right);
        expect(tester.getTopLeft(warning).dy, greaterThan(caption.bottom));
        expect(find.textContaining('Windows 代理设置'), findsOneWidget);
        final control = openSettings ? find.byType(Button) : find.byType(IconButton);
        await tester.tap(find.descendant(of: warning, matching: control));
        await tester.pumpAndSettle();
        expect(warning, findsNothing);
        expect(boot.systemWarning, isFalse);
        if (openSettings) {
          expect(find.byType(NetworkSettings), findsOneWidget);
          expect(find.byKey(const ValueKey('network-0')), findsOneWidget);
          await tester.tap(find.text('返回'));
          await tester.pumpAndSettle();
        } else {
          expect(find.textContaining('原节点已移除'), findsOneWidget);
          await tester.tap(find.descendant(of: find.byType(InfoBar), matching: find.byType(IconButton)));
          await tester.pumpAndSettle();
          expect(boot.announcement, isEmpty);
        }
        expect(find.byType(NetworkSettings), findsNothing);
        expect(find.byKey(const Key('serverPicker')), findsOneWidget);
      });
    }

    testWidgets('first sign-in shows the system warning next to the selected route', (tester) async {
      final boot = NetworkBoot(state, () async => null, (_) async {}, Directory('.'))
        ..phase = BootPhase.ready
        ..profile = const NetworkProfile(NetworkMode.system);
      addTearDown(boot.shutdown);
      await pumpApp(tester, signedIn: false, boot: boot);
      expect(find.byKey(const Key('systemProxyWarning')), findsNothing);
      expect(find.textContaining('Windows 代理设置'), findsOneWidget);
      expect(find.byKey(const Key('loginNetworkSettings')), findsOneWidget);
      await tester.tap(find.byKey(const Key('serverExit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('直连'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Windows 代理设置'), findsNothing);
    });

    testWidgets('private Emby uses the selected route from first sign-in through reload', (tester) async {
      await pumpApp(tester, signedIn: false);
      final scope = ProviderScope.containerOf(tester.element(find.byType(LoginPage)), listen: false);
      final proxy = find.byKey(const Key('serverProxyPrivate'));
      expect(tester.widget<Checkbox>(proxy).checked, isFalse);
      await tester.enterText(find.byKey(const Key('serverHost')), 'http://192.168.1.100:8096');
      await tester.enterText(find.byKey(const Key('serverUsername')), 'Local');
      await tester.tap(find.byKey(const Key('serverExit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('通过内置代理'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(proxy);
      await tester.tap(proxy);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(proxy).checked, isTrue);
      final submit = find.byKey(const Key('serverSubmit'));
      final routes = await tester.runAsync(serveLogin);
      await tester.ensureVisible(submit);
      final verify = tester.widget<FilledButton>(submit).onPressed!;
      await tester.runAsync(verify as Future<void> Function());
      await tester.pumpAndSettle();
      expect(scope.read(serversProvider), isEmpty);
      expect(find.text('保存配置'), findsOneWidget);
      await tester.runAsync(() async {
        final saved = Completer<void>();
        final listener = scope.listen(serversProvider, (_, servers) => saved.complete());
        addTearDown(listener.close);
        await tester.tap(submit);
        await saved.future.timeout(const Duration(seconds: 5));
        listener.close();
        final client = container().read(embyProvider)!;
        expect(client.proxyPrivate, isTrue);
        expect(client.routeOverride, NetworkRoute.subscription);
        await client.getPublicSystemInfo();
        final expected = 'Basic ${base64Encode(utf8.encode('emby-up-subscription:fixture'))}';
        expect(routes, List.filled(5, expected));
      });
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(WindowChromeButtons), findsOneWidget);
      await scope.read(serversProvider.notifier).remove(scope.read(serversProvider).single.id);
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(WindowChromeButtons), findsOneWidget);
    });

    testWidgets(
      'first login can manage subscriptions and return to the same form',
      (tester) async {
        final boot =
            NetworkBoot(state, () async => null, (_) async {}, Directory('.'))
              ..phase = BootPhase.ready
              ..profile = const NetworkProfile(NetworkMode.direct);
        addTearDown(boot.shutdown);
        await pumpApp(tester, signedIn: false, boot: boot);
        final host = find.byKey(const Key('serverHost'));
        final username = find.byKey(const Key('serverUsername'));
        await tester.enterText(host, 'https://library.test');
        await tester.enterText(username, 'tester');
        await tester.enterText(find.byType(PasswordBox), 'fixture-password');
        await tester.tap(find.byKey(const Key('serverExit')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('通过内置代理'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('loginNetworkSettings')));
        await tester.tap(find.byKey(const Key('loginNetworkSettings')));
        await tester.pumpAndSettle();
        expect(find.byType(NetworkSettings), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('network-2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('feedFile')), findsOneWidget);
        await tester.tap(find.text('返回'));
        await tester.pumpAndSettle();
        expect(find.byType(NetworkSettings), findsNothing);
        expect(tester.widget<TextBox>(host).controller!.text, 'library.test');
        expect(tester.widget<Checkbox>(find.byKey(const Key('serverHttps'))).checked, isTrue);
        expect(tester.widget<TextBox>(username).controller!.text, 'tester');
        expect(
          tester.widget<PasswordBox>(find.byType(PasswordBox)).controller!.text,
          'fixture-password',
        );
        expect(
          tester.widget<ServerExitField>(find.byType(ServerExitField)).value,
          NetworkRoute.subscription,
        );
      },
    );

    for (final ask in [true, false]) {
      testWidgets('closing to tray sends the localized notification (ask=$ask)', (t) async {
        const channel = MethodChannel('sealplayer/window');
        final messenger = t.binding.defaultBinaryMessenger;
        final calls = <MethodCall>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        if (!ask) await state.put('closeAction', 'tray');
        await pumpApp(t);
        final hides = calls.where((call) => call.method == 'hideToTray');
        expect(hides, isEmpty);
        Future<void> close() => messenger.handlePlatformMessage(channel.name,
            channel.codec.encodeMethodCall(const MethodCall('close')), null);
        final pending = close();
        await t.pumpAndSettle();
        if (ask) {
          expect(hides, isEmpty);
          await t.tap(find.text('最小化到托盘'));
          await t.pumpAndSettle();
        }
        await pending;
        expect(hides.single.arguments, '已收起到系统托盘，点击托盘图标可重新打开。');
        expect(calls.where((c) => c.method == 'setTray').last.arguments[0], isTrue);
        expect(calls.where((c) => c.method == 'quit'), isEmpty);
      });
    }

    testWidgets('native drag band follows the toolbar and excludes each actual control', (t) async {
      const channel = MethodChannel('sealplayer/window');
      final messenger = t.binding.defaultBinaryMessenger;
      var rects = <Rect>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chromeDrag') {
          final args = call.arguments as List;
          rects = [for (var i = 1; i < args.length; i += 4)
            Rect.fromLTRB(args[i], args[i+1], args[i+2], args[i+3])];
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await pumpApp(t);
      for (final width in [1400.0, 1280.0, 1020.0, 1019.0, 900.0, 824.0, 823.0, 600.0, 520.0, 500.0, 499.0, 380.0, 360.0]) {
        t.view.physicalSize = Size(width, 800);
        await t.pumpAndSettle();
        final band = rects.first;
        final controls = rects.skip(1);
        final buttonRow = t.getRect(find.byKey(const Key('serverPicker')));
        final network = t.getRect(find.byKey(const Key('networkButton')));
        final together = t.getRect(find.byKey(const Key('beaconButton')));
        final gap = width >= 500 && width < 522 ? 4.0 : 8.0;
        final inset = width < 500 ? 16.0 : 24.0;
        final caption = t.getRect(find.byType(WindowChromeButtons));
        expect(buttonRow.left, inset);
        expect(caption.right, width - inset);
        expect(caption.top, 12);
        expect(controls, contains(caption));
        expect(network.left - buttonRow.right, closeTo(gap, .01));
        expect(network.height, 40);
        expect(together.size, const Size.square(40));
        final offline = t.getRect(find.byKey(const Key('offlineButton')));
        final refresh = t.getCenter(find.byKey(const Key('refreshRotation')));
        expect(offline.size, const Size.square(40));
        expect(together.center.dx - offline.center.dx, closeTo(40 + gap, .01));
        expect(offline.center.dx - refresh.dx, closeTo(40 + gap, .01));
        expect(network.right, lessThan(refresh.dx - 20));
        final input = find.byKey(const Key('browseSearch'));
        if (input.evaluate().isNotEmpty) {
          expect(t.getCenter(input).dx, closeTo(width / 2, .01));
          expect(t.getSize(input).width, (width - 724).clamp(100, 450));
          expect(t.getRect(input).right, lessThan(refresh.dx - 20));
        } else {
          expect(t.getCenter(find.byIcon(FluentIcons.search).first).dx - 20, greaterThan(network.right));
        }
        final settings = t.getCenter(find.byIcon(FluentIcons.settings).first);
        expect(settings.dx - together.center.dx, closeTo(40 + gap, .01));
        expect(settings.dx + 20, width < 500 ? width - inset : caption.left - 8);
        expect(network.width, width >= 1020 ? greaterThan(40) : equals(40));
        expect(buttonRow.top, width < 500 ? 60 : 12);
        expect(band.bottom, buttonRow.bottom);
        expect(band.left, 0); expect(band.right, width);
        for (final widget in [find.byKey(const Key('serverPicker')), find.byKey(const Key('browseSearch')),
          find.byKey(const Key('networkButton')), find.byKey(const Key('offlineButton')), find.byKey(const Key('beaconButton')),
          find.byKey(const Key('refreshRotation')), find.byIcon(FluentIcons.settings), find.byType(WindowChromeButtons)]) {
          if (widget.evaluate().isEmpty) continue;
          expect(controls.any((rect) => rect.contains(t.getCenter(widget.first))), isTrue);
        }
        final dragPoint = Offset(buttonRow.right+2, buttonRow.center.dy);
        expect(band.contains(dragPoint), isTrue);
        expect(controls.any((rect) => rect.contains(dragPoint)), isFalse, reason: 'width $width, drag point $dragPoint, exclusions $controls');
      }
    });

    testWidgets('toolbar panels share one open target and close on escape and tab changes', (t) async {
      await pumpApp(t);
      await t.tap(find.byKey(const Key('serverPicker')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('serverPickerFlyout')), findsOneWidget);
      t.widget<NetworkButton>(find.byType(NetworkButton)).onPressed();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('serverPickerFlyout')), findsNothing);
      expect(find.byType(NetworkPanel), findsOneWidget);
      expect(t.getSize(find.byKey(const Key('networkFlyout'))).width, 380);
      t.widget<OfflineButton>(find.byType(OfflineButton)).onPressed();
      await t.pumpAndSettle();
      expect(find.byType(NetworkPanel), findsNothing);
      expect(t.getSize(find.byKey(const Key('offlineFlyout'))).width, 380);
      expect(find.byType(OfflineEmpty), findsOneWidget);
      expect(find.text('还没有离线影片'), findsOneWidget);
      t.widget<BeaconButton>(find.byType(BeaconButton)).onPressed();
      await t.pumpAndSettle();
      expect(find.byType(OfflinePanel), findsNothing);
      expect(find.byType(BeaconPanel), findsOneWidget);
      expect(t.getSize(find.byKey(const Key('beaconFlyout'))).width, 384);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(BeaconPanel), findsNothing);
      await t.tap(find.byType(BeaconButton));
      await t.pumpAndSettle();
      final library = find.byKey(const ValueKey(AppDestination.library));
      t.widget<HoverButton>(find.descendant(of: library, matching: find.byType(HoverButton))).onPressed!();
      await t.pumpAndSettle();
      expect(find.byType(BeaconPanel), findsNothing);
      expect(find.byType(LibraryPage), findsOneWidget);
    });

    for (final (name, width, footer) in [
      ('network', 1400.0, '打开完整网络设置'),
      ('network', 500.0, '打开完整网络设置'),
      ('offline', 360.0, '打开离线中心（管理全部已下载）'),
      ('beacon', 499.0, '更改服务器'),
    ]) {
      testWidgets('$name at $width restores keyboard focus only for keyboard dismissal', (t) async {
        final manager = FocusManager.instance;
        final previous = manager.highlightStrategy;
        addTearDown(() => manager.highlightStrategy = previous);
        manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        await pumpApp(t);
        t.view.physicalSize = Size(width, 520);
        await t.pumpAndSettle();
        final button = find.byKey(Key('${name}Button'));
        final panel = find.byKey(Key('${name}Flyout'));
        final close = find.descendant(of: panel, matching: find.byType(PanelCloseButton));
        final detector = find.descendant(of: button, matching: find.byType(FocusableActionDetector));
        final focus = t.widget<FocusableActionDetector>(detector).focusNode!;
        final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer();
        addTearDown(mouse.removePointer);
        const outside = Offset(6, 450);
        Future<void> click(Offset position) async {
          await mouse.moveTo(position);
          await mouse.down(position);
          await mouse.up();
          await mouse.moveTo(outside);
          await t.pumpAndSettle();
        }
        void checkClosed({required bool focused}) {
          expect(panel, findsNothing);
          expect(focus.hasPrimaryFocus, focused);
          final pill = find.byKey(const Key('networkPill'));
          if (name == 'network' && pill.evaluate().isNotEmpty) {
            final decoration = t.widget<AnimatedContainer>(pill).decoration! as BoxDecoration;
            expect(decoration.border!.top.color, focused ? SealColors.accent : Colors.transparent);
            expect(decoration.color, Colors.transparent);
          } else {
            final surface = find.descendant(of: button, matching: find.byType(WindowGlass));
            expect(t.widget<WindowGlass>(surface).borderColor, focused ? SealColors.accent : SealColors.glassBorder);
            final fill = find.descendant(of: surface, matching: find.byType(AnimatedContainer));
            expect((t.widget<AnimatedContainer>(fill).decoration! as BoxDecoration).color, Colors.transparent);
          }
        }

        final trigger = t.getCenter(button);
        await click(trigger);
        final glass = t.widget<WindowGlass>(find.ancestor(of: panel, matching: find.byType(WindowGlass)).first);
        expect((glass.radius, glass.sigma, glass.tint, glass.borderColor), (18, 12, SealColors.glassTint, SealColors.glassBorder));
        expect(t.widget<Container>(panel).padding, const EdgeInsets.all(12));
        expect(t.getSize(close), const Size.square(30));
        final action = find.widgetWithText(Button, footer);
        expect(t.getSize(action).width, t.getSize(panel).width - 24);
        expect(t.widget<Button>(action).style, isNull);
        expect(find.ancestor(of: action, matching: find.byType(SingleChildScrollView)), findsNothing);
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        checkClosed(focused: true);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        await click(t.getCenter(close));
        checkClosed(focused: false);
        for (final position in [outside, trigger]) {
          await click(trigger);
          expect(panel, findsOneWidget);
          await click(position);
          checkClosed(focused: false);
        }
        focus.requestFocus();
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        checkClosed(focused: true);
      });
    }

    testWidgets('watch together flyout opens the service and sync settings tab', (t) async {
      await pumpApp(t);
      await t.tap(find.byType(BeaconButton));
      await t.pumpAndSettle();
      expect(find.text('同步服务器地址'), findsNothing);
      expect(find.text('应用编号（App ID）'), findsNothing);
      await t.tap(find.text('更改服务器'));
      await t.pumpAndSettle();
      expect(find.byType(BeaconPanel), findsNothing);
      expect(find.byType(BeaconSettings), findsOneWidget);
      expect(find.text('账号与服务'), findsOneWidget);
      expect(find.text('同步策略'), findsOneWidget);
      expect(find.text('创建房间'), findsNothing);
      expect(find.text('加入房间'), findsNothing);
    });

    testWidgets('large text uses the compact network button and proxy preview opens subscription settings', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final boot = NetworkBoot(state, () async => null, (_) async {}, Directory('.'))
        ..phase = BootPhase.ready
        ..profile = const NetworkProfile(NetworkMode.direct);
      addTearDown(boot.shutdown);
      await pumpApp(t, boot: boot);
      expect(find.byKey(const Key('networkPill')), findsOneWidget);
      t.view.physicalSize = const Size(1020, 800);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('networkPill')), findsNothing);
      t.view.physicalSize = const Size(380, 640);
      await t.pumpAndSettle();
      await t.tap(find.byType(BeaconButton));
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(BeaconPanel)).width, lessThan(380));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      await t.tap(find.byType(NetworkButton));
      await t.pumpAndSettle();
      await t.tap(find.text('代理'));
      await t.pumpAndSettle();
      expect(boot.profile!.mode, NetworkMode.direct);
      await t.tap(find.text('前往订阅管理'));
      await t.pumpAndSettle();
      expect(find.byType(NetworkPanel), findsNothing);
      expect(find.byKey(const Key('feedFile')), findsOneWidget);
      await t.tap(find.bySemanticsLabel('返回').first);
      await t.pumpAndSettle();
      await t.tap(find.byType(NetworkButton));
      await t.pumpAndSettle();
      await t.tap(find.text('打开完整网络设置'));
      await t.pumpAndSettle();
      expect(find.byType(NetworkPanel), findsNothing);
      expect(find.byKey(const ValueKey('network-0')), findsOneWidget);
      expect(find.byKey(const Key('feedFile')), findsNothing);
    });

    testWidgets('modal dialogs preserve native caption and drag targets through resize', (tester) async {
      const channel = MethodChannel('sealplayer/window');
      final messenger = tester.binding.defaultBinaryMessenger;
      final areas = <String, List>{};
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chromeDrag' || call.method == 'chromeBounds') {
          areas[call.method] = call.arguments as List;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await pumpApp(tester);
      final caption = find.byType(WindowChromeButtons);
      showDialog<void>(
        context: tester.element(caption),
        barrierDismissible: false,
        builder: (_) => const ContentDialog(title: Text('Dialog')),
      );
      await tester.pumpAndSettle();
      expect(areas['chromeBounds'], hasLength(5));
      expect(areas['chromeDrag']!.length, greaterThan(5));
      tester.view.physicalSize = const Size(520, 400);
      await tester.pumpAndSettle();
      expect(areas['chromeBounds']![3], 496);
      expect(areas['chromeDrag']![3], 520);
      Navigator.pop(tester.element(find.text('Dialog')));
      await tester.pumpAndSettle();
    });

    testWidgets('native maximize removes the frame and restore brings it back', (t) async {
      await pumpApp(t);
      const events = MethodChannel('sealplayer/window_chrome');
      BoxBorder? frame() {
        final scope = t.widget<WindowChromeScope>(find.byType(WindowChromeScope));
        return ((scope.child as DecoratedBox).decoration as BoxDecoration).border;
      }
      expect(frame(), isNotNull);
      for (final maximized in [true, false]) {
        await t.binding.defaultBinaryMessenger.handlePlatformMessage(events.name,
          events.codec.encodeMethodCall(MethodCall('chromeMaximized', maximized)), null);
        await t.pump();
        expect(frame(), maximized ? isNull : isNotNull);
      }
    });

    testWidgets('settings shares the browse caption and returns to the same home', (tester) async {
      await pumpApp(tester);
      expect(find.byType(WindowChromeButtons), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('设置').first);
      await tester.pumpAndSettle();
      expect(find.byType(WindowChromeBar), findsOneWidget);
      expect(find.byType(WindowChromeButtons), findsOneWidget);
      expect(find.byKey(const Key('browseSearch')), findsNothing);
      await tester.tap(find.bySemanticsLabel('返回').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('browseSearch')), findsOneWidget);
      expect(find.byType(WindowChromeButtons), findsOneWidget);
    });

    testWidgets('picker opens the add dialog directly with IME protection and returns home', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('serverPicker')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('serverManage')), findsNothing);
      await tester.tap(find.text('添加服务器'));
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.descendant(of: find.byType(PasswordImeScope), matching: find.byType(PasswordBox)), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      expect(find.byKey(const Key('serverPicker')), findsOneWidget);
    });

    testWidgets('latest shelf heading and chevron open that library', (t) async {
      await pumpApp(t);
      final title = find.text('最新 · Films');
      await t.ensureVisible(title);
      final link = find.ancestor(of: title, matching: find.byType(HoverButton)).first;
      expect(find.descendant(of: link, matching: find.byIcon(FluentIcons.chevron_right)), findsOneWidget);
      await t.tap(title); await t.pumpAndSettle();
      expect(find.byKey(const Key('librarySort')), findsOneWidget);
      expect(find.text('Films'), findsOneWidget);
    });

    testWidgets('browse crossfades share artwork and slide one dock indicator', (tester) async {
      await pumpApp(tester);
      final capsule = find.byType(WindowChromeButtons);
      final buttons = tester.getRect(capsule);
      final indicator = find.byKey(const Key('dockIndicator'));
      final home = find.byKey(const ValueKey(AppDestination.home));
      final library = find.byKey(const ValueKey(AppDestination.library));
      final favorites = find.byKey(const ValueKey(AppDestination.favorites));
      final backdrop = tester.element(find.byType(HomeBackdrop));
      final original = tester.getRect(find.byType(HomePage));
      expect(tester.getRect(indicator), tester.getRect(home));
      await tester.tap(library);
      await tester.pump();
      expect(find.byType(LibraryPage).hitTestable(), findsNothing);
      await tester.pump(const Duration(milliseconds: 48));
      expect(tester.getRect(find.byType(HomePage)), original);
      expect(tester.getRect(find.byType(LibraryPage)), original);
      expect(MediaQuery.paddingOf(tester.element(find.byType(LibraryPage))), const EdgeInsets.only(top: 66, bottom: 76));
      for (final page in [HomePage, LibraryPage]) {
        final layer = find.ancestor(of: find.byType(page), matching: find.byType(Opacity)).first;
        expect(tester.widget<Opacity>(layer).opacity, inExclusiveRange(0, 1));
      }
      expect(tester.getCenter(indicator).dx, inExclusiveRange(tester.getCenter(home).dx, tester.getCenter(library).dx));
      await tester.tap(favorites);
      await tester.pumpAndSettle();
      expect(find.byType(FavoritesPage), findsOneWidget);
      expect(tester.getRect(indicator), tester.getRect(favorites));
      expect(tester.getRect(capsule), buttons);
      expect(tester.element(find.byType(HomeBackdrop)), same(backdrop));
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pump();
      await tester.tap(library);
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(indicator), tester.getRect(library));
      expect(find.byType(FavoritesPage), findsNothing);
      expect(find.byType(LibraryPage), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('drilldown moves horizontally and detail lifts under fixed window buttons', (tester) async {
      const channel = MethodChannel('sealplayer/window');
      final messenger = tester.binding.defaultBinaryMessenger;
      var controls = <Rect>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'chromeDrag') {
          final args = call.arguments as List;
          controls = [for (var start = 5; start < args.length; start += 4)
            Rect.fromLTRB(args[start], args[start+1], args[start+2], args[start+3])];
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await pumpApp(tester);
      final capsule = find.byType(WindowChromeButtons);
      final buttons = tester.getRect(capsule);
      await tester.tap(find.text('媒体库').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Films'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 55));
      final wall = find.byType(ItemListPage);
      final back = find.descendant(of: wall, matching: find.byType(BackButton));
      expect(tester.getTopLeft(find.byType(LibraryPage)).dx, inExclusiveRange(-8, 0));
      expect(tester.getTopLeft(wall).dx, inExclusiveRange(0, 24));
      expect(controls, contains(tester.getRect(back)));
      expect(tester.getRect(capsule), buttons);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(wall).dx, 0);
      expect(controls, contains(tester.getRect(back)));
      await tester.tap(find.text('Big Buck Bunny'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final detail = find.descendant(of: find.byType(DetailPage), matching: find.byType(CustomScrollView)).first;
      expect(tester.getTopLeft(detail).dy, inExclusiveRange(0, 16));
      expect(tester.getRect(capsule), buttons);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(detail).dy, 0);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(tester.getTopLeft(detail).dy, inExclusiveRange(0, 16));
      await tester.pumpAndSettle();
      expect(find.byType(DetailPage), findsNothing);
      expect(wall, findsOneWidget);
    });

    testWidgets('leaving search keeps results visible until the route fades out', (tester) async {
      await pumpApp(tester);
      final input = find.byKey(const Key('browseSearch'));
      await tester.enterText(input, 'rabbit');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      final results = find.descendant(of: find.byType(SearchPage), matching: find.byKey(const PageStorageKey('searchResults')));
      expect(results, findsOneWidget);
      expect(tester.widget<TextBox>(input).focusNode!.hasFocus, isTrue);
      tester.testTextInput.enterText('rabbit 2');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(input).controller!.text, 'rabbit 2');
      await tester.tap(find.descendant(of: results, matching: find.text('Big Buck Bunny')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.byKey(const Key('serverPicker')), findsNothing);
      expect(find.byKey(const Key('refreshRotation')), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(input).controller!.text, 'rabbit 2');
      await tester.tap(find.bySemanticsLabel('返回').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(results, findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(tester.widget<TextBox>(input).controller!.text, isEmpty);
    });

    testWidgets('home, library wall and detail show the server content', (tester) async {
      await pumpApp(tester);
      expect(find.text('最新 · Films'), findsOneWidget);
      expect(find.text('Big Buck Bunny'), findsOneWidget);

      await tester.tap(find.text('媒体库').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Films'));
      await tester.pumpAndSettle();
      expect(find.text('加入日期'), findsOneWidget);

      await tester.tap(find.text('Big Buck Bunny'));
      await tester.pumpAndSettle();
      expect(find.text('A rabbit has a bad day.'), findsOneWidget);
      expect(find.text('播放'), findsOneWidget);
    });

    testWidgets('detail title and chapters honor the library settings', (tester) async {
      await state.putAll({'detail.logo': false, 'detail.chapters': false});
      await pumpApp(tester, respond: (request) => request.path.endsWith('/Items/m1') ? {
        'Id': 'm1', 'Name': 'Big Buck Bunny', 'Type': 'Movie',
        'ImageTags': {'Logo': 'logo'},
        'Chapters': [{'StartPositionTicks': 0, 'Name': 'Opening'}],
        'MediaSources': [{'Id': 'source1', 'Container': 'mkv'}],
      } : _fakeServer(request.path));
      await tester.tap(find.text('Big Buck Bunny').first);
      await tester.pumpAndSettle();
      final title = find.byType(MediaTitle);
      expect(tester.widget<MediaTitle>(title).useLogo, isFalse);
      expect(find.byType(ChaptersSection), findsNothing);
      final scope = ProviderScope.containerOf(tester.element(title), listen: false);
      scope.read(prefDetailChapters.provider.notifier).set(true);
      await tester.pumpAndSettle();
      expect(find.byType(ChaptersSection), findsOneWidget);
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
      expect(find.widgetWithText(HyperlinkButton, 'Genre 5'), findsOneWidget);
      expect(find.textContaining('1:12:15'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('detail request failure keeps the tapped item and offers retry', (tester) async {
      var fail = true;
      await pumpApp(tester, respond: (r) => r.path.endsWith('/Items/m1') && fail
          ? (503, <String, Object?>{}) : _fakeServer(r.path));
      await tester.tap(find.text('Big Buck Bunny').first);
      await tester.pumpAndSettle();
      final titles = find.text('Big Buck Bunny');
      expect(titles, findsNWidgets(2));
      expect(tester.getSize(titles.first).height, greaterThan(tester.getSize(titles.last).height));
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

    testWidgets('favorites and both search scopes scroll behind the dock and clear it at the end', (tester) async {
      await pumpApp(tester);
      tester.view.physicalSize = const Size(1280, 400);
      await tester.pumpAndSettle();
      final dock = find.ancestor(of: find.text('首页'), matching: find.byType(WindowGlass));
      Future<void> checkResults(String key) async {
        await tester.pumpAndSettle();
        final results = find.byKey(PageStorageKey(key));
        expect(tester.getBottomLeft(results).dy, 400);
        await tester.drag(results, const Offset(0, -360));
        await tester.pumpAndSettle();
        final title = find.text('Big Buck Bunny').first;
        expect(tester.getBottomLeft(title).dy, lessThan(tester.getTopLeft(dock).dy));
        expect(title.hitTestable(), findsOneWidget);
      }

      await tester.tap(find.text('收藏').last);
      await checkResults('searchResults');
      await tester.enterText(find.byKey(const Key('browseSearch')), 'rabbit');
      await tester.pump(const Duration(milliseconds: 450));
      await checkResults('searchResults');
      await tester.tap(find.byKey(const Key('searchScope')));
      await checkResults('searchAll:rabbit');
    });

    testWidgets('search shrinks then folds to a focused one-click input; dock stays fixed', (tester) async {
      await pumpApp(tester);
      final search = find.byKey(const Key('browseSearch'));
      final wide = tester.getSize(search).width;
      tester.view.physicalSize = const Size(824, 800);
      await tester.pumpAndSettle();
      expect(tester.getSize(search).width, lessThan(wide));
      for (final states in [<WidgetState>{}, {WidgetState.hovered}, {WidgetState.focused}]) {
        expect(tester.widget<TextBox>(search).decoration!.resolve(states).color, Colors.transparent);
      }
      expect(tester.widget<TextBox>(search).highlightColor, Colors.transparent);
      expect(tester.widget<TextBox>(search).unfocusedColor, Colors.transparent);
      tester.view.physicalSize = const Size(520, 800);
      await tester.pumpAndSettle();
      expect(search, findsNothing);
      await tester.tap(find.byIcon(FluentIcons.search).first);
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(search).focusNode!.hasFocus, isTrue);
      final input = find.descendant(of: search, matching: find.byType(EditableText));
      expect(tester.widget<EditableText>(input).selectionColor, SealColors.glassSelected);
      await tester.tap(find.byKey(const Key('searchScope')));
      await tester.pumpAndSettle();
      expect(find.text('最新 · Films'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('返回').first);
      await tester.pumpAndSettle();
      expect(search, findsNothing);
      final home = find.text('首页');
      final dockY = tester.getCenter(home).dy;
      await tester.drag(find.byType(ListView).first, const Offset(0, -330));
      await tester.pumpAndSettle();
      expect(tester.getCenter(home).dy, dockY);
      expect(tester.takeException(), isNull);
    });

    for (final (locale, scope) in [('zh', '探索库'), ('en', 'Discover')]) {
      testWidgets('Discover scope leaves space for the query and clear button in $locale', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = 1.25;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpApp(t, discover: true, locale: locale);
        await t.tap(find.byKey(const ValueKey(AppDestination.discover)));
        await t.pumpAndSettle();
        final field = find.byKey(const Key('browseSearch'));
        final input = find.descendant(of: field, matching: find.byType(EditableText));
        final tag = find.descendant(of: field, matching: find.byType(SeerrTag));
        final clear = find.byKey(const Key('clearSearch'));
        for (final width in [1400.0, 900.0, 899.0, 500.0, 499.0, 360.0]) {
          t.view.physicalSize = Size(width, 720);
          await t.pumpAndSettle();
          if (field.evaluate().isEmpty) {
            await t.tap(find.byIcon(FluentIcons.search).first);
            await t.pumpAndSettle();
          }
          await t.enterText(field, 'A long search query');
          await t.pumpAndSettle();
          expect(t.widget<SeerrTag>(tag).label, scope);
          expect(t.widget<SeerrTag>(tag).color, isNull);
          expect(t.getSize(input).width, greaterThan(20));
          expect(t.getRect(input).right, lessThanOrEqualTo(t.getRect(tag).left));
          expect(t.getTopRight(tag).dx, lessThanOrEqualTo(t.getRect(clear).left));
          await t.tap(clear);
          await t.pumpAndSettle();
          expect(t.widget<TextBox>(field).controller!.text, isEmpty);
        }
      });
    }

    testWidgets('search scope and row menus are separate accessible actions', (tester) async {
      await pumpApp(tester);
      final field = tester.getSemantics(find.byType(EditableText));
      final scope = tester.getSemantics(find.byKey(const Key('searchScope')));
      expect(scope.id, isNot(field.id));
      tester.semantics.tap(find.semantics.byLabel('当前仅搜索此服务器。点击搜索全部服务器。'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(find.byKey(const Key('browseSearch'))).placeholder, '搜索全部服务器');
      tester.semantics.tap(find.semantics.byLabel('服务器: Home'));
      await tester.pumpAndSettle();
      final more = tester.getSemantics(find.byKey(const Key('serverMore.s1:user-1')));
      final name = tester.getSemantics(find.descendant(
        of: find.byKey(const Key('serverRow.s1:user-1')), matching: find.text('Home'),
      ));
      expect(more.id, isNot(name.id));
      expect(more.getSemanticsData().label, contains('Home'));
    });

    testWidgets('search history, media specs and poster preferences work together', (tester) async {
      await state.putAll({
        'search.remember': true,
        'search.specs': true,
        'poster.rating': true,
        'poster.hideCount': true,
        'search.history.s1:user-1': ['previous', 'rabbit'],
      });
      await pumpApp(tester, respond: (request) {
        final query = request.queryParameters;
        if (query['SearchTerm'] == null) return _fakeServer(request.path);
        if (query['IncludeItemTypes'] == 'Person') return emptyItems();
        return _items([{
          'Id': 'matching', 'Name': 'Match', 'Type': 'Movie',
          'CommunityRating': 8.5,
          'MediaStreams': [{'Type': 'Video', 'Height': 1080, 'VideoRange': 'HDR'}],
          'UserData': {'UnplayedItemCount': 42},
        }]);
      });
      final field = find.byKey(const Key('browseSearch'));
      final clear = find.byKey(const Key('clearSearch'));
      await tester.enterText(field, ' rabbit ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('1080p · HDR'), findsOneWidget);
      expect(find.text('★ 8.5', findRichText: true), findsOneWidget);
      expect(find.text('42'), findsNothing);
      expect(state.get('search.history.s1:user-1'), ['rabbit', 'previous']);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('最近搜索'), findsOneWidget);
      await tester.tap(find.text('previous'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, 'previous');
      expect(state.get('search.history.s1:user-1'), ['previous', 'rabbit']);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(find.text('清空历史'));
      await tester.pumpAndSettle();
      expect(state.get('search.history.s1:user-1'), isEmpty);
      expect(find.text('最近搜索'), findsNothing);
    });

    testWidgets(
      'history filters, deletes in place, dismisses and accepts keyboard navigation',
      (t) async {
        const key = 'search.history.s1:user-1';
        await state.put(key, ['river', 'winter', 'sea']);
        final terms = <String>[];
        await pumpApp(
          t,
          respond: (r) {
            final term = r.queryParameters['SearchTerm'];
            if (term != null) terms.add(term);
            return _fakeServer(r.path);
          },
        );
        final field = find.byKey(const Key('browseSearch'));
        final menu = find.byKey(const Key('searchHistory'));
        await t.tap(field);
        await t.pumpAndSettle();
        expect(menu, findsOneWidget);
        expect(t.getTopLeft(menu).dy, greaterThan(t.getBottomLeft(field).dy));
        await t.tap(find.byKey(const ValueKey('removeSearch:winter')));
        await t.pumpAndSettle();
        expect(state.get(key), ['river', 'sea']);
        expect(menu, findsOneWidget);
        expect(terms, isEmpty);
        await t.enterText(field, 'RI');
        await t.pump();
        expect(find.text('river'), findsOneWidget);
        expect(find.text('sea'), findsNothing);
        await t.enterText(field, 'xxx');
        await t.pump();
        expect(menu, findsNothing);
        await t.enterText(field, '');
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(menu, findsNothing);
        await t.tap(field);
        await t.pump();
        await t.tapAt(const Offset(70, 360));
        await t.pump();
        expect(menu, findsNothing);
        await t.tap(field);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(terms, contains('sea'));
        expect(menu, findsNothing);
        expect(state.get(key), ['sea', 'river']);
      },
    );

    testWidgets(
      'compact history fits large text and honors disabled recording',
      (t) async {
        await state.put(
          'search.history.s1:user-1',
          List.generate(12, (i) => '$i ${'long name ' * 5}'),
        );
        await pumpApp(t);
        t.view.physicalSize = const Size(400, 560);
        t.platformDispatcher.textScaleFactorTestValue = 1.45;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        await t.tap(find.byIcon(FluentIcons.search).first);
        await t.pumpAndSettle();
        final menu = find.byKey(const Key('searchHistory'));
        expect(t.getRect(menu).bottom, lessThanOrEqualTo(560));
        final field = t.getRect(find.byKey(const Key('browseSearch')));
        expect(t.getRect(menu).right, 384);
        expect(t.getRect(menu).left, field.left);
        expect(t.getRect(menu).width, field.width);
        final container = ProviderScope.containerOf(
          t.element(menu),
          listen: false,
        );
        container.read(prefSearchHistory.provider.notifier).set(false);
        await t.pumpAndSettle();
        expect(menu, findsNothing);
        await t.tap(find.byKey(const Key('browseSearch')));
        await t.pumpAndSettle();
        expect(menu, findsNothing);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'late searches cannot hide the current ring or publish old results',
      (t) async {
        final old = Completer<Object?>(), current = Completer<Object?>();
        await pumpApp(
          t,
          respond: (r) => switch (r.queryParameters['SearchTerm']) {
            'old' => old.future,
            'new' => current.future,
            _ => _fakeServer(r.path),
          },
        );
        final field = find.byKey(const Key('browseSearch'));
        final ring = find.byKey(const Key('searchLoading'));
        final scope = find.byKey(const Key('searchScope'));
        final before = t.getRect(scope);
        await t.enterText(field, 'old');
        await t.pump(const Duration(milliseconds: 450));
        await t.pump();
        expect(ring, findsOneWidget);
        expect(t.getRect(scope), before);
        await t.enterText(field, 'new');
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pump();
        old.complete(
          _items([
            {'Id': 'old', 'Name': 'Stale', 'Type': 'Movie'},
          ]),
        );
        await t.pump(const Duration(milliseconds: 240));
        expect(ring, findsOneWidget);
        expect(find.text('Stale'), findsNothing);
        current.complete(emptyItems());
        await t.pumpAndSettle();
        expect(ring, findsNothing);
        expect(t.getRect(scope), before);
      },
    );

    testWidgets('Enter searches immediately and clear keeps the field active', (tester) async {
      await state.put('search.remember', false);
      final terms = <String>[];
      await pumpApp(tester, respond: (r) {
        final term = r.queryParameters['SearchTerm'];
        if (term != null) terms.add(term.toString());
        return _fakeServer(r.path);
      });
      final field = find.byKey(const Key('browseSearch'));
      await tester.enterText(field, ' rabbit ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(terms, contains('rabbit'));
      expect(state.containsKey('search.history.s1:user-1'), isFalse);
      await tester.tap(find.byKey(const Key('clearSearch')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
      expect(tester.widget<TextBox>(field).focusNode!.hasFocus, isTrue);
      expect(find.byKey(const Key('clearSearch')), findsNothing);
    });

    testWidgets('search sends committed text only and keeps a single input', (tester) async {
      final terms = <String>[];
      await pumpApp(tester, respond: (r) {
        final term = r.queryParameters['SearchTerm'];
        if (term != null) terms.add(term.toString());
        return _fakeServer(r.path);
      });
      final field = find.byKey(const Key('browseSearch'));
      await tester.tap(find.byKey(const Key('searchScope')));
      await tester.pumpAndSettle();
      expect(find.text('最新 · Films'), findsOneWidget);
      expect(find.byKey(const Key('serverPicker')), findsOneWidget);
      expect(terms, isEmpty);
      await tester.tap(field);
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: 'hai', composing: TextRange(start: 0, end: 3)));
      await tester.pump(const Duration(milliseconds: 500));
      expect(terms, isEmpty);
      await tester.enterText(field, '海');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(terms, isNotEmpty);
      expect(terms.every((t) => t == '海'), isTrue);
      expect(find.byType(TextBox), findsOneWidget);
      await tester.tap(find.text('收藏').last);
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
    });
  });
}

String _serverJson() =>
    '{"id":"s1:user-1","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}],"route":0}';
