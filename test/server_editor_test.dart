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
import 'package:sealplayer2/features/servers/server_editor.dart';
import 'package:sealplayer2/features/servers/server_actions.dart';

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
      final fields = find.descendant(
        of: find.byType(ContentDialog),
        matching: find.byType(TextBox),
      );
      expect(
        t.widget<PasswordBox>(find.byType(PasswordBox)).controller!.text,
        isEmpty,
      );
      await t.enterText(fields.at(1), 'https://new.test:8443/new/path');
      expect(t.widget<TextBox>(fields.at(2)).controller!.text, '8443');
      expect(t.widget<TextBox>(fields.at(3)).controller!.text, '/new/path');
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
      await t.ensureVisible(proxy);
      await t.tap(proxy);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(c.read(savedAccountProvider(b.id))!.ignoreCertificateErrors, isFalse);
      expect(c.read(savedAccountProvider(b.id))!.proxyPrivate, isFalse);
      expect(c.read(savedAccountProvider(b.id))!.routeOverride, NetworkRoute.inherit);
      await open();
      await selectExit(labels.netSubscription);
      await t.ensureVisible(proxy);
      await t.tap(proxy);
      await t.ensureVisible(fields.first);
      await t.enterText(fields.first, 'Archive');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.byType(ContentDialog), findsNothing);
      final updated = c.read(savedAccountProvider(b.id))!;
      expect(updated.name, 'Beta');
      expect(updated.proxyPrivate, isTrue);
      expect(updated.routeOverride, NetworkRoute.subscription);
      expect(c.read(accountClientProvider(b.id))!.routeOverride, NetworkRoute.subscription);
      expect(c.read(accountClientProvider(a.id))!.routeOverride, NetworkRoute.inherit);
      expect(c.read(savedAccountProvider(a.id))!.proxyPrivate, isFalse);
      expect(Server.fromJson(updated.toJson()).displayName, 'Archive');
      expect(c.read(currentServerProvider)?.id, a.id);
      expect(c.read(tokensProvider), isEmpty);
    },
  );

  testWidgets('returning login shows its saved exit before sending credentials', (tester) async {
    c.read(serversProvider.notifier).put(b.copyWith(routeOverride: NetworkRoute.system, proxyPrivate: true));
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
    await tester.enterText(find.byType(TextBox).first, '${b.url}/');
    await tester.enterText(find.byType(TextBox).at(1), b.username);
    await tester.pump();
    expect(selected(), NetworkRoute.system);
    expect(checked(), isTrue);
    await tester.ensureVisible(proxy);
    await tester.tap(proxy);
    await tester.pumpAndSettle();
    expect(checked(), isFalse);
    await tester.enterText(find.byType(TextBox).at(1), 'other');
    await tester.pump();
    expect(selected(), NetworkRoute.inherit);
    expect(checked(), isFalse);
    await tester.enterText(find.byType(TextBox).at(1), b.username);
    await tester.pump();
    expect(checked(), isTrue);
    await tester.enterText(find.byType(TextBox).first, a.url);
    await tester.pump();
    expect(checked(), isFalse);
    expect(c.read(savedAccountProvider(b.id))!.proxyPrivate, isTrue);
  });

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
              'User': {'Id': 'user', 'Name': 'verified'},
              'ServerId': serverId,
              'AccessToken': 'fresh-fixture-token',
            }),
          );
        } else {
          request.response.write(
            jsonEncode({'Id': serverId, 'ServerName': 'Verified'}),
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
      expect(changed.routes.single.url, 'http://new.test');
      expect(changed.routeOverride, NetworkRoute.direct);
      expect(c.read(savedAccountProvider(b.id)), isNull);
      expect(c.read(currentServerProvider)?.id, a.id);
      expect(c.read(tokensProvider).containsKey(b.id), isFalse);
      expect(auth, [null, null, null]);
    },
  );
}
