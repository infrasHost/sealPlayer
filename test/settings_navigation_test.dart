import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart'
    show FontLoader, LogicalKeyboardKey, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'package:sealplayer2/player/player_prefs.dart';
import 'package:sealplayer2/features/settings/network_settings.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/seal_slider.dart';
import 'package:sealplayer2/core/widgets/windows_ime.dart';
import 'package:sealplayer2/features/backup/backup_settings.dart';
import 'package:sealplayer2/features/beacon/beacon.dart';
import 'package:sealplayer2/features/beacon/beacon_panel.dart';
import 'package:sealplayer2/features/settings/about_releases.dart';
import 'package:sealplayer2/features/settings/about_settings.dart';
import 'package:sealplayer2/features/settings/settings_page.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';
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

  Future<void> settings(
    WidgetTester t,
    String tab, {
    String support = 'build',
    Future<void> Function(String)? open,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => SettingsPage(initialCategory: tab),
        ),
      ],
    );
    addTearDown(router.dispose);
    await t.pumpWidget(
      ProviderScope(
        key: ValueKey(tab),
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          supportDirProvider.overrideWithValue(support),
          if (open != null) openFolderProvider.overrideWithValue(open),
        ],
        child: FluentApp.router(
          theme: sealTheme,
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
    await t.pumpAndSettle();
  }

  testWidgets(
    'folder actions create custom screenshots and default playback storage before opening',
    (t) async {
      final root = Directory.systemTemp.createTempSync('seal-folders-');
      addTearDown(() => root.deleteSync(recursive: true));
      final opened = <String>[];
      Future<void> open(String target) async {
        expect(Directory(target).existsSync(), isTrue);
        opened.add(target);
      }

      final shots = path.join(root.path, 'my screenshots');
      await state.put(prefScreenshotDir.key, shots);
      for (final tab in ['operations', 'cache']) {
        await settings(t, tab, support: root.path, open: open);
        expect(find.text('Browse…'), findsOneWidget);
        final button = find.text('Open folder');
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.runAsync(() async {
          await t.tap(button);
          for (
            var n = 0;
            n < 100 && opened.length < (tab == 'operations' ? 1 : 2);
            n++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 5));
          }
        });
        await t.pumpAndSettle();
      }
      expect(opened, [
        shots,
        path.join(root.path, 'cache', 'SealPlayer-Playback'),
      ]);
      final directory = find.descendant(
        of: find.byType(PrefBox),
        matching: find.byType(EditableText),
      );
      await t.enterText(directory, 'relative');
      await t.pumpAndSettle();
      await t.tap(find.text('Open folder'));
      await t.pumpAndSettle();
      expect(find.textContaining('Check the path'), findsOneWidget);
      expect(opened, hasLength(2));
      await t.enterText(directory, root.path);
      await t.pumpAndSettle();
      expect(find.textContaining('Check the path'), findsNothing);
      expect(
        t.widget<OpenFolderButton>(find.byType(OpenFolderButton)).directory,
        path.join(root.path, 'SealPlayer-Playback'),
      );
    },
  );

  testWidgets('credential changes wait for Save or Enter and can be removed', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    const storage = FlutterSecureStorage();
    for (final tab in ['danmaku', 'subtitles']) {
      await settings(t, tab);
      expect(find.byType(SecretBox), findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final row = find.byType(SecretBox).at(i);
        final key = 'secret.${t.widget<SecretBox>(row).secret.key}';
        final input = find.descendant(
          of: row,
          matching: find.byType(EditableText),
        );
        final button = find.descendant(of: row, matching: find.text('Save'));
        await t.ensureVisible(row);
        await t.enterText(input, ' value ');
        await t.pumpAndSettle();
        expect(find.text('Unsaved changes'), findsOneWidget);
        expect(await storage.read(key: key), isNull);
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
        expect(await storage.read(key: key), 'value');
        expect(
          find.descendant(of: row, matching: find.text('Saved')),
          findsOneWidget,
        );
        await t.enterText(input, '');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
        expect(await storage.read(key: key), isNull);
        expect(
          find.descendant(
            of: row,
            matching: find.byIcon(FluentIcons.completed),
          ),
          findsOneWidget,
        );
      }
    }
  });

  testWidgets(
    'startup routes, all settings categories, legacy links and grouped narrow choices',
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
          availableUpdateProvider.overrideWith((_) async => null),
          currentReleaseProvider.overrideWith((_) async => null),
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
        'offline': '离线下载',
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
        if (entry.key == 'about') {
          expect(find.text(entry.value), findsOneWidget);
          expect(find.byType(AboutSettings), findsOneWidget);
        } else {
          expect(
            find.text(entry.value),
            findsAtLeastNWidgets(2),
            reason: entry.key,
          );
        }
        expect(t.takeException(), isNull, reason: entry.key);
      }
      await t.tap(find.text('关于 Seal Player').first);
      await t.pumpAndSettle();
      const groups = ['通用', '播放器', '关于'];
      expect(
        find.byType(GlassMenuRow),
        findsNWidgets(labels.length + groups.length),
      );
      for (final group in groups) {
        expect(
          find.descendant(
            of: find.byType(GlassMenu),
            matching: find.text(group),
          ),
          findsOneWidget,
        );
      }
      final downloads = find.descendant(
        of: find.byType(GlassMenu),
        matching: find.text('离线下载'),
      );
      await t.ensureVisible(downloads);
      await t.pumpAndSettle();
      await t.tap(downloads);
      await t.pumpAndSettle();
      expect(find.text('下载保存目录'), findsOneWidget);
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
          availableUpdateProvider.overrideWith((_) async => null),
          currentReleaseProvider.overrideWith((_) async => null),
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
        'offline',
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
      'settings navigation has distinct labels and single-line icon rows: ${locale.languageCode}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 1080);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await (FontLoader(
          'MiSans',
        )..addFont(rootBundle.load('assets/fonts/MiSans-Regular.ttf'))).load();
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) =>
                  const SettingsPage(initialCategory: 'about'),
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
              mpvVersionProvider.overrideWith((_) async => 'mpv v0.42.0'),
              availableUpdateProvider.overrideWith((_) async => null),
              currentReleaseProvider.overrideWith((_) async => null),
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
        final nav = find.byType(ListView);
        final items = find.descendant(
          of: nav,
          matching: find.byType(HoverButton),
        );
        final labels = AppLocalizations.of(tester.element(nav));
        final arb =
            jsonDecode(
                  File(
                    'lib/core/l10n/app_${locale.languageCode}.arb',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>;
        final captions = {
          labels.settingsOperations: arb['settingsNavOperations'],
          labels.settingsWatchSync: arb['settingsNavWatchSync'],
          labels.settingsBackup: arb['settingsNavBackup'],
          labels.settingsPlayback: arb['settingsNavPlayback'],
          labels.settingsPlayCache: arb['settingsNavPlayCache'],
          labels.settingsAboutPlayer: arb['settingsNavAbout'],
        };
        for (final scale in [1.0, 1.25, 1.5]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await tester.pumpAndSettle();
          expect(tester.getSize(nav).width, 240);
          expect(items, findsNWidgets(13));
          for (var i = 0; i < 13; i++) {
            final item = items.at(i);
            final caption = find.descendant(
              of: item,
              matching: find.byType(Text),
            );
            final glyph = find.descendant(
              of: item,
              matching: find.byType(Icon),
            );
            final text = tester.widget<Text>(caption);
            final icon = tester.widget<Icon>(glyph);
            final hint = tester.widget<Tooltip>(
              find.ancestor(of: item, matching: find.byType(Tooltip)),
            );
            final name = hint.message!;
            final selected = i == 12;
            if (selected) expect(name, labels.settingsAboutPlayer);
            expect(text.semanticsLabel, name);
            expect(text.data, captions[name] ?? name);
            expect(icon.size, 14);
            expect(
              icon.color,
              selected ? Colors.white : SealColors.textSecondary,
            );
            expect(
              tester.getTopLeft(caption).dx - tester.getTopRight(glyph).dx,
              SealSpace.sm,
            );
            expect(text.maxLines, 1);
            expect(text.overflow, TextOverflow.ellipsis);
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: caption, matching: find.byType(RichText)),
            );
            expect(paragraph.size.height, lessThanOrEqualTo(21 * scale));
            if (scale <= 1.25) {
              expect(paragraph.didExceedMaxLines, isFalse, reason: text.data);
            }
          }
        }
        final manager = FocusManager.instance;
        final strategy = manager.highlightStrategy;
        manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
        addTearDown(() => manager.highlightStrategy = strategy);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(items.first));
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pumpAndSettle();
        Finder tooltip(String name) => find.byWidgetPredicate(
          (widget) => widget is Text && widget.textSpan?.toPlainText() == name,
        );
        expect(tooltip(labels.settingsGeneral), findsOneWidget);
        final first = find.descendant(
          of: items.first,
          matching: find.byType(Icon),
        );
        expect(tester.widget<Icon>(first).color, Colors.white);
        await mouse.moveTo(tester.getCenter(items.at(7)));
        await tester.pump(const Duration(milliseconds: 1200));
        await tester.pumpAndSettle();
        expect(tooltip(labels.settingsOperations), findsOneWidget);
        await mouse.removePointer();
        await tester.pumpAndSettle();
        expect(tooltip(labels.settingsOperations), findsNothing);
        final focus = tester.widget<FocusableActionDetector>(
          find.descendant(
            of: items.at(7),
            matching: find.byType(FocusableActionDetector),
          ),
        );
        focus.focusNode!.requestFocus();
        await tester.pumpAndSettle();
        expect(tooltip(labels.settingsOperations), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(tooltip(labels.settingsOperations), findsNothing);
        expect(tooltip(labels.settingsPlayback), findsOneWidget);
        await tester.tap(items.at(8));
        await tester.pumpAndSettle();
        expect(find.byType(AboutSettings), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
