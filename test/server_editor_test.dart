import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/servers/login_page.dart';
import 'package:sealplayer2/features/servers/server_address.dart'
    show ServerAddress;
import 'package:sealplayer2/features/servers/server_editor.dart';
import 'package:sealplayer2/features/servers/server_actions.dart';

import 'support/fake_emby.dart';

void main() {
  const a = Server(
    id: 'A:user',
    name: 'Alpha',
    username: 'a',
    userId: 'user',
    routes: [ServerRoute(name: '', url: 'http://a.test')],
  );
  const b = Server(
    id: 'B:user',
    name: 'Beta',
    username: 'b',
    userId: 'user',
    routes: [ServerRoute(name: '', url: 'https://b.test:8080/emby')],
  );
  late ProviderContainer c;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    final box = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    await box.put('currentServer', a.id);
    c = ProviderContainer(
      overrides: [
        stateBoxProvider.overrideWithValue(box),
        deviceIdProvider.overrideWithValue('test'),
      ],
    );
    c.read(serversProvider.notifier)
      ..put(a)
      ..put(b);
  });
  tearDown(() async {
    c.dispose();
    await Hive.close();
  });

  test(
    'paste replaces the URL, keeps IPv6 and the base path, and rejects invalid input',
    () {
      final address = ServerAddress('https://a.test:4444/emby');
      addTearDown(address.dispose);
      void paste(String input) {
        address.host.text = input;
        address.hostChanged(input);
      }

      paste('https://b.test:5555/jelly');
      expect(address.host.text, 'b.test');
      expect(address.port.text, '5555');
      expect(address.path.text, '/jelly');
      paste('http://[::1]:8096/emby');
      expect(address.https, isFalse);
      expect(address.value.toString(), 'http://[::1]:8096/emby');
      paste('https://b.test');
      expect(address.https, isTrue);
      expect(address.port.text, isEmpty);
      expect(address.path.text, isEmpty);
      address.path.text = 'a/b';
      expect(address.value.toString(), 'https://b.test/a/b');
      paste('https://c.test:443/');
      expect(address.port.text, '443');
      expect(address.host.text, 'c.test');
      address.https = false;
      expect(address.value.toString(), 'http://c.test:443');
      for (final invalid in ['0', '65536', '+123', '123x']) {
        address.port.text = invalid;
        expect(address.value, isNull, reason: invalid);
      }
      for (final invalid in [
        'https://user:pw@host',
        'ftp://host',
        'test:',
        'test:65536',
        'test?user=me',
        'test/emby#bad',
        'host name',
      ]) {
        expect(parseServerAddress(invalid), isNull, reason: invalid);
      }
    },
  );

  testWidgets(
    'cancel and local rename never switch accounts or require credentials',
    (t) async {
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: FluentApp(
            locale: const Locale('en'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: Builder(
              builder: (ctx) => Button(
                onPressed: () =>
                    editServer(ctx, c.read(savedAccountProvider(b.id))!),
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await t.tap(find.text('Open editor'));
        await t.pumpAndSettle();
      }

      await open();
      final host = find.byKey(const Key('serverHost'));
      final alias = find.byKey(const Key('serverAlias'));
      expect(
        t.widget<PasswordBox>(find.byType(PasswordBox)).controller!.text,
        isEmpty,
      );
      await t.enterText(host, 'https://new.test:8443/new/path');
      expect(
        t.widget<TextBox>(find.byKey(const Key('serverPort'))).controller!.text,
        '8443',
      );
      expect(
        t.widget<TextBox>(find.byKey(const Key('serverPath'))).controller!.text,
        '/new/path',
      );
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(c.read(savedAccountProvider(b.id))!.url, b.url);
      await open();
      final trust = find.byKey(const Key('serverTrust'));
      final proxy = find.byKey(const Key('serverProxyPrivate'));
      final exit = find.byKey(const Key('serverExit'));
      final labels = AppLocalizations.of(t.element(exit));
      Future<void> selectExit(String label) async {
        await t.ensureVisible(exit);
        await t.tap(exit);
        await t.pumpAndSettle();
        await t.tap(find.text(label).last);
        await t.pumpAndSettle();
      }

      await selectExit(labels.netSystem);
      await t.ensureVisible(trust);
      await t.tap(trust);
      await t.pumpAndSettle();
      await t.tap(find.text('Turn on anyway'));
      await t.pumpAndSettle();
      expect(t.widget<Checkbox>(trust).checked, isTrue);
      final port = find.byKey(const Key('serverPort'));
      await t.ensureVisible(port);
      await t.enterText(port, '9000');
      await t.pumpAndSettle();
      expect(t.widget<Checkbox>(trust).checked, isFalse);
      await t.ensureVisible(proxy);
      await t.tap(proxy);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(
        c.read(savedAccountProvider(b.id))!.ignoreCertificateErrors,
        isFalse,
      );
      expect(c.read(savedAccountProvider(b.id))!.proxyPrivate, isFalse);
      expect(
        c.read(savedAccountProvider(b.id))!.routeOverride,
        NetworkRoute.inherit,
      );
      await open();
      await selectExit(labels.netSubscription);
      await t.ensureVisible(proxy);
      await t.tap(proxy);
      await t.ensureVisible(alias);
      await t.enterText(alias, 'Archive');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      final updated = c.read(savedAccountProvider(b.id))!;
      expect(updated.name, 'Beta');
      expect(updated.proxyPrivate, isTrue);
      expect(updated.routeOverride, NetworkRoute.subscription);
      expect(
        c.read(accountClientProvider(b.id))!.routeOverride,
        NetworkRoute.subscription,
      );
      expect(
        c.read(accountClientProvider(a.id))!.routeOverride,
        NetworkRoute.inherit,
      );
      expect(c.read(savedAccountProvider(a.id))!.proxyPrivate, isFalse);
      expect(Server.fromJson(updated.toJson()).displayName, 'Archive');
      expect(c.read(currentServerProvider)?.id, a.id);
      expect(c.read(tokensProvider), isEmpty);
      await open();
      final private = find.byKey(const Key('serverPrivate'));
      await t.ensureVisible(private);
      await t.tap(private);
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(c.read(savedAccountProvider(b.id)), isNull);
      c.read(showPrivateServersProvider.notifier).set(true);
      expect(c.read(savedAccountProvider(b.id))!.isPrivate, isTrue);
      t.view.physicalSize = const Size(360, 540);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await open();
      await t.enterText(host, 'https://bad.test:65536/');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text(labels.serverUrlInvalid).hitTestable(), findsOneWidget);
      expect(c.read(savedAccountProvider(b.id))!.url, b.url);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'returning login shows its saved exit before sending credentials',
    (tester) async {
      c
          .read(serversProvider.notifier)
          .put(
            b.copyWith(routeOverride: NetworkRoute.system, proxyPrivate: true),
          );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const FluentApp(
            locale: Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: ServerLoginForm(dialog: true),
          ),
        ),
      );
      final exit = find.byType(ServerExitField);
      final proxy = find.byKey(const Key('serverProxyPrivate'));
      NetworkRoute selected() => tester.widget<ServerExitField>(exit).value;
      bool? checked() => tester.widget<Checkbox>(proxy).checked;
      expect(selected(), NetworkRoute.inherit);
      expect(checked(), isFalse);
      await tester.enterText(find.byKey(const Key('serverHost')), '${b.url}/');
      await tester.enterText(
        find.byKey(const Key('serverUsername')),
        b.username,
      );
      await tester.pump();
      expect(selected(), NetworkRoute.system);
      expect(checked(), isTrue);
      await tester.ensureVisible(proxy);
      await tester.tap(proxy);
      await tester.pumpAndSettle();
      expect(checked(), isFalse);
      await tester.enterText(find.byKey(const Key('serverUsername')), 'other');
      await tester.pump();
      expect(selected(), NetworkRoute.inherit);
      expect(checked(), isFalse);
      await tester.enterText(
        find.byKey(const Key('serverUsername')),
        b.username,
      );
      await tester.pump();
      expect(checked(), isTrue);
      await tester.enterText(find.byKey(const Key('serverHost')), a.url);
      await tester.pump();
      expect(checked(), isFalse);
      expect(c.read(savedAccountProvider(b.id))!.proxyPrivate, isTrue);
    },
  );

  testWidgets(
    'non-default account route options fit the dialog and stay scoped',
    (t) async {
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: FluentApp(
            locale: const Locale('en'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: Builder(
              builder: (ctx) => Button(
                onPressed: () => manageServerRoutes(ctx, b),
                child: const Text('Open routes'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open routes'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Beta · b'), findsOneWidget);
      expect(c.read(currentServerProvider)?.id, a.id);
    },
  );

  testWidgets(
    'changes a note locally, then checks and submits a password only to that account',
    (tester) async {
      var status = 401;
      final adapter = StubHttpAdapter((_) => (status, {}));
      final scope = ProviderContainer(
        parent: c,
        overrides: [
          accountClientProvider.overrideWith((ref, id) {
            expect(id, b.id);
            return stubClient(adapter, server: b.url, userId: b.userId);
          }),
        ],
      );
      addTearDown(scope.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: FluentApp(
            locale: const Locale('en'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) => Column(
                children: [
                  Button(
                    onPressed: () => editServerNote(context, b),
                    child: const Text('Note editor'),
                  ),
                  Button(
                    onPressed: () => changeServerPassword(
                      context,
                      c.read(savedAccountProvider(b.id))!,
                    ),
                    child: const Text('Password editor'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Note editor'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('editServerNote')),
        '  Archive  ',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(c.read(savedAccountProvider(b.id))!.note, 'Archive');
      expect(c.read(savedAccountProvider(b.id))!.displayName, b.name);
      expect(c.read(currentServerProvider)!.id, a.id);
      tester.view.physicalSize = const Size(360, 450);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Password editor'));
      await tester.pumpAndSettle();
      final boxes = find.byType(PasswordBox);
      final submit = find.byKey(const Key('submitServerPassword'));
      expect(boxes, findsNWidgets(3));
      await tester.enterText(boxes.first, 'current-fixture');
      await tester.enterText(boxes.at(1), 'new-fixture');
      await tester.enterText(boxes.last, 'mismatch');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.textContaining('do not match').hitTestable(), findsOneWidget);
      expect(adapter.requests, isEmpty);
      await tester.enterText(boxes.last, 'new-fixture');
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Check your current password').hitTestable(),
        findsOneWidget,
      );
      expect(adapter.requests.single.path, '/Users/user/Password');
      expect(adapter.requests.single.data, {
        'CurrentPw': 'current-fixture',
        'NewPw': 'new-fixture',
      });
      status = 204;
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Server password changed.'), findsOneWidget);
      expect(boxes, findsNothing);
      expect(
        c.read(stateBoxProvider).get('servers'),
        isNot(contains('fixture')),
      );
      expect(c.read(currentServerProvider)!.id, a.id);
    },
  );

  test(
    'changed host authenticates without old token; failed, colliding and valid identities',
    () async {
      final store = c.read(serversProvider.notifier);
      await c.read(tokensProvider.notifier).put(b.id, 'old-fixture-token');
      final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => listener.close(force: true));
      publishCore('seal:fixture@127.0.0.1:${listener.port}');
      addTearDown(() => publishCore(null));
      bool fail = true;
      String serverId = 'A';
      final auth = <String?>[];
      listener.listen((request) async {
        await request.drain<void>();
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path.endsWith('AuthenticateByName')) {
          auth.add(request.headers.value('X-Emby-Token'));
          request.response.statusCode = fail ? 401 : 200;
          request.response.write(
            jsonEncode({
              'User': {
                'Id': 'user',
                'Name': 'verified',
                'PrimaryImageTag': 'avatar-tag',
              },
              'ServerId': serverId,
              'AccessToken': 'fresh-fixture-token',
            }),
          );
        } else {
          request.response.write(
            jsonEncode({
              'Id': serverId,
              'ServerName': 'Verified',
              'ProductName': 'Jellyfin Server',
            }),
          );
        }
        await request.response.close();
      });
      Future<Server> verify() => store.login(
        'http://new.test',
        'verified',
        'test-only',
        editing: b,
        alias: 'Archive',
        routeOverride: NetworkRoute.direct,
        makeCurrent: false,
      );
      await expectLater(verify(), throwsException);
      fail = false;
      await expectLater(verify(), throwsA(isA<ServerEditConflict>()));
      expect(c.read(savedAccountProvider(b.id))!.url, b.url);
      expect(c.read(tokensProvider)[b.id], 'old-fixture-token');
      serverId = 'C';
      final changed = await verify();
      expect(changed.id, 'C:user');
      expect(changed.primaryImageTag, 'avatar-tag');
      expect(changed.productName, 'Jellyfin Server');
      expect(changed.routes.single.url, 'http://new.test');
      expect(changed.routeOverride, NetworkRoute.direct);
      expect(c.read(savedAccountProvider(b.id)), isNull);
      expect(c.read(currentServerProvider)?.id, a.id);
      expect(c.read(tokensProvider).containsKey(b.id), isFalse);
      expect(auth, [null, null, null]);
      final previous = changed.copyWith(
        routes: const [
          ServerRoute(name: 'home', url: 'http://new.test'),
          ServerRoute(
            name: 'second',
            url: 'https://second.test',
            ignoreCertificateErrors: true,
          ),
        ],
        isPrivate: true,
        strmDirect: true,
        disableImagePreload: true,
      );
      store.put(previous);
      final replacement = await store.login(
        'http://updated.test',
        'verified',
        '',
        editing: previous,
        makeCurrent: false,
      );
      expect(replacement.routes.map((item) => item.name), ['home', 'second']);
      expect(replacement.url, 'http://updated.test');
      final added = await store.login(
        'http://third.test',
        'verified',
        '',
        editing: replacement,
        additionalRouteName: 'Third',
        makeCurrent: false,
      );
      expect(added.url, 'http://updated.test');
      expect(added.routes.map((item) => item.url), [
        'http://updated.test',
        'https://second.test',
        'http://third.test',
      ]);
      expect(added.ignoreCertificateErrors, isFalse);
      expect(added.copyWith(route: 1).ignoreCertificateErrors, isTrue);
      expect(
        added.strmDirect && added.disableImagePreload && added.isPrivate,
        isTrue,
      );
      await expectLater(
        store.login(
          'http://THIRD.test/',
          'verified',
          '',
          editing: added,
          additionalRouteName: 'Duplicate',
        ),
        throwsA(isA<ServerEditConflict>()),
      );
      expect(auth, [null, null, null, null, null]);
      expect(c.read(serversProvider).map((item) => item.id), [
        a.id,
        changed.id,
      ]);
    },
  );
}
