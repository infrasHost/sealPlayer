import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/servers/server_editor.dart';

void main() {
  const server = Server(
    id: 'home:1',
    name: 'Home',
    username: 'alex',
    userId: '1',
    routes: [ServerRoute(name: '', url: 'https://home.test')],
  );

  for (final locale in ['zh', 'en']) {
    testWidgets(
      '360px $locale editor scopes trust, validates the address and saves without a password',
      (tester) async {
        tester.view.physicalSize = const Size(360, 540);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        FlutterSecureStorage.setMockInitialValues({});
        final box = await Hive.openBox<Object?>(
          'seerr_ui',
          bytes: Uint8List(0),
        );
        addTearDown(box.close);
        final root = ProviderContainer(
          overrides: [stateBoxProvider.overrideWithValue(box)],
        );
        addTearDown(root.dispose);
        await root.read(serversProvider.notifier).put(server);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: root,
            child: FluentApp(
              locale: Locale(locale),
              theme: sealTheme,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                FluentLocalizations.delegate,
              ],
              home: Builder(
                builder: (context) => Column(
                  children: [
                    for (final addRoute in [false, true])
                      Button(
                        onPressed: () => editServer(
                          context,
                          root.read(currentServerProvider)!,
                          addRoute: addRoute,
                        ),
                        child: Text(addRoute ? 'Route' : 'Edit'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        Future<void> tap(Finder item) async {
          await tester.ensureVisible(item);
          await tester.tap(item);
          await tester.pumpAndSettle();
        }

        await tap(find.text('Edit'));
        final address = find.byKey(const Key('serverSeerrUrl'));
        final trust = find.byKey(const Key('serverSeerrTrust'));
        final labels = AppLocalizations.of(
          tester.element(find.byType(PasswordBox)),
        );
        final details = find.textContaining(labels.serverDetailsStep);
        final submit = find.byKey(const Key('serverSubmit'));
        expect(address, findsNothing);
        await tap(details);
        expect(labels.localeName, startsWith(locale));
        expect(find.byIcon(FluentIcons.glimmer), findsNothing);
        for (final group in [
          labels.serverSettings,
          labels.serverServices,
          labels.serverNetwork,
        ]) {
          expect(find.text(group), findsOneWidget);
        }
        expect(find.text(labels.seerrConfigTitle), findsOneWidget);
        Future<void> enter(String text) async {
          await tester.ensureVisible(address);
          await tester.enterText(address, text);
          await tester.pumpAndSettle();
        }

        await enter('https://foo:password@host/');
        await tap(submit);
        expect(find.text(labels.seerrConfigInvalid), findsOneWidget);
        expect(root.read(currentServerProvider), same(server));
        await enter('https://requests.test:5055/media');
        await tap(trust);
        await tap(find.text(labels.certificatesConfirm));
        expect(tester.widget<Checkbox>(trust).checked, isTrue);
        await tap(find.text(labels.serverPreviousStep));
        expect(
          tester.widget<Checkbox>(find.byKey(const Key('serverTrust'))).checked,
          isFalse,
        );
        await tap(details);
        expect(tester.widget<Checkbox>(trust).checked, isTrue);
        await enter('https://requests.test:5055/other');
        expect(tester.widget<Checkbox>(trust).checked, isFalse);
        await enter('http://Requests.test:5055/other///');
        expect(tester.widget<Checkbox>(trust).onChanged, isNull);
        await tap(submit);
        expect(
          root.read(currentServerProvider)!.seerrUrl,
          'http://requests.test:5055/other',
        );
        expect(
          root.read(currentServerProvider)!.seerrIgnoreCertificateErrors,
          isFalse,
        );
        expect(find.byType(ContentDialog), findsNothing);
        await tap(find.text('Route'));
        expect(address, findsNothing);
        expect(trust, findsNothing);
        await tap(find.text(labels.back));
        // A backup contains the server, but no local authorization to sign in.
        const storage = FlutterSecureStorage();
        await storage.delete(key: 'seerr.bound.home:1');
        await tap(find.text('Edit'));
        await tester.enterText(find.byType(PasswordBox), 'entered');
        await tester.pumpAndSettle();
        await tap(details);
        // Saving a password must ask before forwarding it to a restored URL.
        await tester.tap(submit);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final target = find.byKey(const Key('seerrLoginTarget'));
        expect(
          tester.widget<Text>(target).data,
          contains('http://requests.test:5055/other'),
        );
        await tap(find.text(labels.cancel).last);
        expect(target, findsNothing);
        await tap(find.text(labels.serverPreviousStep));
        expect(
          tester.widget<PasswordBox>(find.byType(PasswordBox)).enabled,
          isTrue,
        );
        expect(await storage.readAll(), isEmpty);
        await tap(find.text(labels.cancel));
        expect(tester.takeException(), isNull);
      },
    );
  }
}
