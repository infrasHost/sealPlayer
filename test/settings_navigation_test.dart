import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'package:sealplayer2/player/player_prefs.dart';
import 'package:sealplayer2/features/settings/network_settings.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/widgets/seal_slider.dart';
import 'package:sealplayer2/core/widgets/windows_ime.dart';
import 'package:sealplayer2/features/backup/backup_settings.dart';
import 'package:sealplayer2/features/beacon/beacon.dart';
import 'package:sealplayer2/features/beacon/beacon_panel.dart';
import 'package:sealplayer2/features/settings/settings_page.dart';
import 'package:sealplayer2/features/trakt/trakt.dart';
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

  testWidgets(
    'startup routes, twelve categories, legacy links and grouped narrow choices',
    (t) async {
      await state.putAll({
        'startPage': 'favorites',
        'servers':
            '[{"id":"s","name":"Home","username":"me","userId":"1","routes":[{"name":"","url":"http://test.invalid"}]}]',
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1200, 1024);
      addTearDown(t.view.reset);
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          supportDirProvider.overrideWithValue('build'),
          deviceIdProvider.overrideWithValue('device'),
          embyProvider.overrideWithValue(null),
          audioDevicesProvider.overrideWith((_) async => []),
          mpvVersionProvider.overrideWith((_) async => 'test'),
        ],
      );
      addTearDown(container.dispose);
      final router = container.read(routerProvider);
      expect(router.routeInformationProvider.value.uri.path, '/favorites');
      router.go('/settings?tab=network&section=2');
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp.router(
            routerConfig: router,
            theme: sealTheme,
            locale: const Locale('zh'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.widget<NetworkSettings>(find.byType(NetworkSettings)).initialTab,
        2,
      );
      const labels = {
        'general': '常规',
        'library': '媒体库',
        'network': '网络',
        'beacon': '一起看',
        'trakt': '观影记录同步',
        'backup': '备份与还原',
        'operations': '操作与截图',
        'playback': '播放配置',
        'cache': '播放缓存',
        'subtitles': '字幕',
        'danmaku': '弹幕',
        'about': '关于 Seal Player',
      };
      for (final label in labels.values) {
        expect(find.text(label), findsWidgets);
      }
      t.view.physicalSize = const Size(400, 640);
      for (final entry in labels.entries) {
        router.go('/settings?tab=${entry.key}');
        await t.pumpAndSettle();
        expect(
          find.text(entry.value),
          findsAtLeastNWidgets(2),
          reason: entry.key,
        );
        expect(t.takeException(), isNull, reason: entry.key);
      }
      await t.tap(find.text('关于 Seal Player').first);
      await t.pumpAndSettle();
      expect(find.byType(GlassMenuRow), findsNWidgets(15));
      for (final group in ['通用', '播放器', '关于']) {
        expect(
          find.descendant(
            of: find.byType(GlassMenu),
            matching: find.text(group),
          ),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets('English setting pages fit compact windows with enlarged text', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await state.put(prefSecondary.key, true);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, route) => SettingsPage(
            key: ValueKey(route.uri),
            initialCategory: route.uri.queryParameters['tab'],
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          supportDirProvider.overrideWithValue('build'),
          audioDevicesProvider.overrideWith((_) async => []),
          mpvVersionProvider.overrideWith((_) async => 'test'),
        ],
        child: FluentApp.router(
          routerConfig: router,
          theme: sealTheme,
          locale: const Locale('en'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    for (final width in [360.0, 720.0]) {
      t.view.physicalSize = Size(width, 620);
      for (final tab in [
        'general',
        'library',
        'operations',
        'playback',
        'cache',
        'subtitles',
        'danmaku',
        'about',
        'trakt',
      ]) {
        router.go('/?tab=$tab');
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$tab at $width');
      }
    }
  });

  testWidgets('WeTrakr card and every control follow the build ID', (t) async {
    for (final id in ['', 'configured']) {
      await t.pumpWidget(
        ProviderScope(
          key: ValueKey(id),
          overrides: [
            stateBoxProvider.overrideWithValue(state),
            weTrakr.buildId.overrideWithValue(id),
          ],
          child: FluentApp(
            theme: sealTheme,
            locale: const Locale('en'),
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: const ScaffoldPage(
              content: SingleChildScrollView(child: TraktSettings()),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final card = find.byKey(const ValueKey('wetrakr'));
      expect(card, findsOneWidget);
      expect(
        find.textContaining('registration is pending'),
        id.isEmpty ? findsOneWidget : findsNothing,
      );
      T control<T extends Widget>() =>
          t.widget<T>(find.descendant(of: card, matching: find.byType(T)));
      expect(control<ToggleSwitch>().onChanged == null, id.isEmpty);
      expect(control<Button>().onPressed == null, id.isEmpty);
      expect(control<FilledButton>().onPressed == null, id.isEmpty);
    }
  });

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
          find.text(locale.languageCode == 'zh' ? '通用' : 'General'),
          findsOneWidget,
        );
        expect(
          find.text(locale.languageCode == 'zh' ? '播放器' : 'Player'),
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
