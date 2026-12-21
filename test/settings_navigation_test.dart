import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/widgets/seal_slider.dart';
import 'package:sealplayer2/core/widgets/windows_ime.dart';
import 'package:sealplayer2/features/backup/backup_settings.dart';
import 'package:sealplayer2/features/beacon/beacon.dart';
import 'package:sealplayer2/features/beacon/beacon_panel.dart';
import 'package:sealplayer2/features/settings/settings_page.dart';
import 'package:sealplayer2/features/trakt/trakt_settings.dart';
import 'package:sealplayer2/player/watch_sync.dart';

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;
  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  testWidgets('backup and Trakt actions wrap with large English text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(520, 400);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          supportDirProvider.overrideWithValue('build'),
        ],
        child: FluentApp(
          theme: sealTheme,
          locale: const Locale('en'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          home: const ScaffoldPage(
            content: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Column(children: [TraktSettings(), BackupSettings()]),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PasswordImeScope), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'watch together settings save and reset service and sync preferences',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1200, 1000);
      addTearDown(t.view.reset);
      Future<void> open() async {
        final router = GoRouter(
          initialLocation: '/settings?tab=beacon',
          routes: [
            GoRoute(
              path: '/settings',
              builder: (_, route) => SettingsPage(
                initialCategory: route.uri.queryParameters['tab'],
              ),
            ),
          ],
        );
        addTearDown(router.dispose);
        await t.pumpWidget(
          ProviderScope(
            overrides: [stateBoxProvider.overrideWithValue(state)],
            child: FluentApp.router(
              theme: sealTheme,
              locale: const Locale('en'),
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                FluentLocalizations.delegate,
              ],
              routerConfig: router,
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await open();
      expect(find.byType(BeaconPanel), findsNothing);
      expect(find.text('Join room'), findsNothing);
      expect(find.text('Create room'), findsNothing);
      expect(find.text('Signed out'), findsOneWidget);
      expect(find.text('Account and service'), findsOneWidget);
      expect(find.text('Sync settings'), findsOneWidget);
      expect(find.text('https://beacon.cat.us.com'), findsOneWidget);
      expect(find.text('pkgbui7voox3r2acgeoy3'), findsOneWidget);
      expect(find.text('Allowed difference · 5 seconds'), findsOneWidget);
      final fields = find.byType(EditableText);
      expect(fields, findsNWidgets(2));
      await t.enterText(fields.first, 'https://custom.test/path');
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.byType(InfoBar), findsOneWidget);
      await t.enterText(fields.first, ' https://custom.test/ ');
      await t.enterText(fields.last, ' player ');
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.byType(InfoBar), findsNothing);
      expect(find.text('https://custom.test'), findsOneWidget);
      await t.tap(find.byType(SealSlider));
      await t.pumpAndSettle();
      expect(state.get(prefSyncTolerance.key), 8);
      for (final (label, mode) in [
        ('Jump to match', SyncMode.jump),
        ('Sync play and pause only', SyncMode.playPause),
      ]) {
        await t.ensureVisible(find.text(label));
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(state.get(prefSyncMode.key), mode.name);
      }
      await t.pumpWidget(const SizedBox());
      await open();
      expect(find.text('https://custom.test'), findsOneWidget);
      expect(find.text('player'), findsOneWidget);
      expect(find.text('Allowed difference · 8 seconds'), findsOneWidget);
      expect(
        t
            .widget<RadioGroup<SyncMode>>(find.byType(RadioGroup<SyncMode>))
            .groupValue,
        SyncMode.playPause,
      );
      await t.tap(find.text('Restore defaults'));
      await t.pumpAndSettle();
      expect(find.text('https://beacon.cat.us.com'), findsOneWidget);
      expect(find.text('pkgbui7voox3r2acgeoy3'), findsOneWidget);
      final context = t.element(find.byType(BeaconSettings));
      final beacon = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(beaconProvider);
      expect(beacon.service, defaultBeaconService);
      t.view.physicalSize = const Size(400, 540);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
    },
  );

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    testWidgets(
      'settings navigation labels are distinct: ${locale.languageCode}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 900);
        addTearDown(tester.view.reset);
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const SettingsPage(),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              stateBoxProvider.overrideWithValue(state),
              cacheBoxProvider.overrideWithValue(cache),
              supportDirProvider.overrideWithValue('build'),
            ],
            child: FluentApp.router(
              theme: sealTheme,
              locale: locale,
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                FluentLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(locale.languageCode == 'zh' ? '应用' : 'App'),
          findsOneWidget,
        );
        expect(
          find.text(
            locale.languageCode == 'zh' ? '播放体验' : 'Playback experience',
          ),
          findsOneWidget,
        );
        expect(
          find.text(locale.languageCode == 'zh' ? '关于' : 'About'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
