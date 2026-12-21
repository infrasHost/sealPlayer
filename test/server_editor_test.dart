import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/media.dart' show BackButton;
import 'package:sealplayer2/features/servers/login_page.dart';
import 'package:sealplayer2/features/servers/server_address.dart'
    show ServerAddress;
import 'package:sealplayer2/features/servers/server_editor.dart';
import 'package:sealplayer2/features/servers/server_actions.dart';

import 'support/fake_emby.dart';

class _TestServers extends ServersNotifier {
  int attempts = 0;

  @override
  Future<Server> login(
    String url,
    String username,
    String password, {
    bool ignoreCertificateErrors = false,
    bool testOnly = false,
    bool makeCurrent = true,
    Server? editing,
    String? alias,
    String? note,
    bool? isPrivate,
    String? additionalRouteName,
    bool? proxyPrivate,
    NetworkRoute? routeOverride,
  }) async {
    expect(testOnly, isTrue);
    expect(url, 'http://media.test/one/two');
    attempts++;
    if (password == 'wrong') throw EmbyApiException('Denied', statusCode: 401);
    return state.first;
  }
}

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
      expect(address.port.text, '443');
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

  test('server address follows protocol defaults and keeps custom ports', () {
    final address = ServerAddress();
    addTearDown(address.dispose);
    expect(address.https, isTrue);
    expect(address.port.text, '443');
    address.host.text = 'emby.lan';
    address.hostChanged(address.host.text);
    expect(address.value.toString(), 'https://emby.lan');
    address.https = false;
    expect(address.port.text, '80');
    expect(address.value.toString(), 'http://emby.lan');
    address.https = true;
    expect(address.port.text, '443');
    address.port.text = '8096';
    address.https = false;
    expect(address.value.toString(), 'http://emby.lan:8096');
    address.host.text = 'http://[::1]/emby';
    address.hostChanged(address.host.text);
    expect(address.port.text, '80');
    address.https = true;
    expect(address.value.toString(), 'https://[::1]/emby');
    expect(address.port.text, '443');
  });

  test('server address keeps saved routes and splits typed URLs on blur', () {
    final address = ServerAddress('http://emby.lan:8096/emby///');
    addTearDown(address.dispose);
    expect(address.https, isFalse);
    expect(address.port.text, '8096');
    address.host.clear();
    address.hostChanged('');
    const typed = 'https://edge.test:8920/media///';
    for (final character in typed.split('')) {
      address.host.text += character;
      address.hostChanged(address.host.text);
    }
    expect(address.host.text, typed);
    address.split();
    expect(address.host.text, 'edge.test');
    expect(address.https, isTrue);
    expect(address.port.text, '8920');
    expect(address.path.text, '/media');
    address.https = false;
    expect(address.value.toString(), 'http://edge.test:8920/media');
    address.path.text = '/one/two///';
    expect(address.value.toString(), 'http://edge.test:8920/one/two');
    address.host.text = 'edge.test/';
    address.split();
    expect(address.host.text, 'edge.test');
    expect(address.path.text, isEmpty);
  });

  testWidgets(
    'setup keeps a failed test visible below navigation until input changes',
    (tester) async {
      tester.view.physicalSize = const Size(840, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const FluentApp(
            locale: Locale('en'),
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: ServerLoginForm(),
          ),
        ),
      );
      final host = find.byKey(const Key('serverHost'));
      final test = find.byKey(const Key('serverTest'));
      final error = find.byKey(const Key('serverTestError'));
      expect(tester.getTopLeft(host).dx, 16);
      await tester.tap(test);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(error.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(error).dy,
        greaterThan(tester.getBottomLeft(find.byType(BackButton)).dy),
      );
      expect(
        tester.getBottomLeft(error).dy,
        lessThan(tester.getTopLeft(test).dy),
      );
      await tester.enterText(host, 'media.test');
      await tester.pump();
      expect(error, findsNothing);
    },
  );

  testWidgets(
    'add server parses pasted routes and allows immediate retesting',
    (tester) async {
      tester.view.physicalSize = const Size(360, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final servers = _TestServers();
      final scope = ProviderContainer(
        parent: c,
        overrides: [serversProvider.overrideWith(() => servers)],
      );
      addTearDown(scope.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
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
      final host = find.byKey(const Key('serverHost'));
      final port = find.byKey(const Key('serverPort'));
      final path = find.byKey(const Key('serverPath'));
      final https = find.byKey(const Key('serverHttps'));
      final trust = find.byKey(const Key('serverTrust'));
      final action = find.byKey(const Key('serverTest'));
      final popup = find.byKey(const Key('serverTestError'));
      final labels = AppLocalizations.of(tester.element(host));
      String value(Finder field) =>
          tester.widget<TextBox>(field).controller!.text;
      Color? feedback() =>
          tester.widget<Button>(action).style?.backgroundColor?.resolve({});
      expect(tester.widget<Checkbox>(https).checked, isTrue);
      expect(value(port), '443');
      expect(tester.getRect(host).left, tester.getRect(path).left);
      expect(tester.getRect(host).right, tester.getRect(port).right);
      expect(tester.getCenter(port).dy, tester.getCenter(path).dy);
      expect(tester.getCenter(https).dy, tester.getCenter(trust).dy);
      final required = tester
          .widgetList<InfoLabel>(find.byType(InfoLabel))
          .map((field) => field.label)
          .whereType<TextSpan>()
          .where(
            (label) =>
                label.children?.any(
                  (span) => span.style?.color == SealColors.star,
                ) ??
                false,
          );
      expect(required.map((span) => span.text), [
        labels.loginServerUrl,
        labels.loginUsername,
        labels.loginPassword,
      ]);
      await tester.enterText(host, 'http://media.test/one/two///');
      await tester.pump();
      expect(value(host), 'media.test');
      expect(value(path), '/one/two');
      expect(value(port), '80');
      expect(tester.widget<Checkbox>(https).checked, isFalse);
      expect(tester.widget<Checkbox>(trust).onChanged, isNull);
      await tester.tap(https);
      await tester.pump();
      expect(value(port), '443');
      expect(tester.widget<Checkbox>(trust).onChanged, isNotNull);
      await tester.tap(https);
      await tester.enterText(path, '/one/two/');
      await tester.enterText(find.byKey(const Key('serverUsername')), 'alex');
      await tester.pumpAndSettle();
      expect(value(path), '/one/two');
      expect(find.text('Add').hitTestable(), findsOneWidget);
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      final initial = tester.getRect(action);
      await tester.tap(action);
      await tester.pump();
      expect(feedback(), SealColors.success);
      expect(
        find.descendant(
          of: action,
          matching: find.byIcon(FluentIcons.check_mark),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.tap(action);
      await tester.pump();
      expect(servers.attempts, 2);
      await tester.pump(const Duration(milliseconds: 1499));
      expect(feedback(), SealColors.success);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Test').hitTestable(), findsOneWidget);
      expect(feedback(), isNull);
      await tester.enterText(find.byType(PasswordBox), 'wrong');
      await tester.tap(action);
      await tester.pump();
      expect(feedback(), SealColors.star);
      expect(
        find.descendant(
          of: action,
          matching: find.byIcon(FluentIcons.chrome_close),
        ),
        findsOneWidget,
      );
      expect(find.text(labels.loginWrongCredentials), findsOneWidget);
      expect(tester.getRect(popup).bottom, lessThan(initial.top));
      expect(
        tester.getRect(popup).top,
        greaterThan(tester.getRect(find.text(labels.serverAdd)).bottom),
      );
      await tester.pump(const Duration(milliseconds: 25));
      expect(tester.getRect(action).left, isNot(initial.left));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(action), initial);
      await tester.tap(action);
      await tester.pump();
      expect(servers.attempts, 4);
      expect(popup, findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(popup, findsNothing);
      expect(find.text('Test').hitTestable(), findsOneWidget);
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
      String passwordLabel() => t
          .widget<InfoLabel>(
            find.ancestor(
              of: find.byType(PasswordBox),
              matching: find.byType(InfoLabel),
            ),
          )
          .label
          .toPlainText(includeSemanticsLabels: false);
      expect(find.text('Test').hitTestable(), findsOneWidget);
      expect(passwordLabel(), 'Password');
      expect(
        t.widget<PasswordBox>(find.byType(PasswordBox)).controller!.text,
        isEmpty,
      );
      await t.enterText(host, 'https://new.test:8443/new/path');
      await t.pump();
      expect(passwordLabel(), 'Password *');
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
      await t.enterText(host, '${b.url}///');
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
      expect(updated.url, b.url);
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
      bool focused(Finder box) => tester
          .widget<EditableText>(
            find.descendant(of: box, matching: find.byType(EditableText)),
          )
          .focusNode
          .hasFocus;
      expect(focused(boxes.first), isTrue);
      await tester.enterText(boxes.first, 'current-fixture');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(focused(boxes.at(1)), isTrue);
      await tester.enterText(boxes.at(1), 'new-fixture');
      await tester.enterText(boxes.last, 'mismatch');
      await tester.testTextInput.receiveAction(TextInputAction.done);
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
