import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'package:sealplayer2/core/widgets/skeleton.dart';
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:flutter/services.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/library/library_page.dart';
import 'support/fake_emby.dart';

Future<void> pumpLibrary(
  WidgetTester t,
  StubHttpAdapter adapter,
  Box<Object?> box,
) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const ItemListPage(
          parentId: 'vault',
          collectionType: 'movies',
          library: true,
          title: 'Vault',
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        embyProvider.overrideWithValue(stubClient(adapter)),
        cacheBoxProvider.overrideWithValue(box),
        stateBoxProvider.overrideWithValue(box),
      ],
      child: FluentApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ),
  );
  await t.pumpAndSettle();
}

Map<String, Object?> _movieItem() => {
  'Items': [
    {'Id': 'id', 'Name': 'Movie', 'Type': 'Movie'},
  ],
  'TotalRecordCount': 1,
};

void main() {
  testWidgets('remembered tabs are restored by library with their own sort order', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280,800);
    addTearDown(t.view.reset);
    final box = await Hive.openBox<Object?>('remember', bytes: Uint8List(0));
    addTearDown(Hive.close);
    await box.put('library.rememberTab', true);
    final adapter = StubHttpAdapter((_)=>_movieItem());
    await pumpLibrary(t, adapter, box);
    final resume = find.byKey(const ValueKey('library-tab-resume'));
    await t.tap(resume);
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
    await pumpLibrary(t,adapter,box);
    expect(t.getRect(find.byKey(const Key('libraryIndicator'))),t.getRect(resume).deflate(4));
    expect(adapter.requests.last.queryParameters['SortBy'],'DatePlayed');
  });
  testWidgets('English folders stay reachable and large tabs grow', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1060, 800);
    addTearDown(tester.view.reset);
    final box = await Hive.openBox<Object?>('tabSize', bytes: Uint8List(0));
    addTearDown(Hive.close);
    await pumpLibrary(tester, StubHttpAdapter((_) => _movieItem()), box);
    final last = find.byKey(const ValueKey('library-tab-folders'));
    expect(last.hitTestable(at: const Alignment(.97, 0)), findsOneWidget);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(2400, 1000);
    await tester.pumpAndSettle();
    expect(tester.getSize(last).height, greaterThan(browseChromeHeight));
    expect(last.hitTestable(), findsOneWidget);
  });

  testWidgets('library tabs slide and reverse on rapid taps', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);
    final box = await Hive.openBox<Object?>('tabMotion', bytes: Uint8List(0));
    addTearDown(Hive.close);
    await pumpLibrary(tester, StubHttpAdapter((_) => _movieItem()), box);
    final all = find.byKey(const ValueKey('library-tab-all'));
    final favorites = find.byKey(const ValueKey('library-tab-favorites'));
    final tabs = tester.getRect(all);
    final indicator = find.byKey(const Key('libraryIndicator'));
    expect(tester.getRect(indicator), tabs.deflate(4));
    final sort = find.byKey(const Key('librarySort'));
    final origin = tester.getTopLeft(sort);

    await tester.tap(favorites);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.getTopLeft(sort).dx, greaterThan(origin.dx));
    expect(tester.getRect(indicator).left, inExclusiveRange(
      tabs.left + 4, tester.getRect(favorites).left + 4,
    ));
    expect(tester.getRect(all), tabs);
    await tester.tap(all);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.getTopLeft(sort).dx, lessThan(origin.dx));
    await tester.pump(const Duration(milliseconds: 140));
    expect(tester.getTopLeft(sort), origin);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(favorites);
    await tester.pump();
    expect(tester.getTopLeft(sort), origin);
    await tester.pumpAndSettle();
    expect(tester.getRect(indicator), tester.getRect(favorites).deflate(4));
  });

  testWidgets(
    'all seven tabs and facet drilldowns stay in the selected library',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1280, 800);
      addTearDown(t.view.reset);
      // Facet artwork is deliberately never downloaded by this metadata fixture.
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final box = await Hive.openBox<Object?>('tabs', bytes: Uint8List(0));
      addTearDown(Hive.close);
      final adapter = StubHttpAdapter((req) {
        final name = req.path.endsWith('/Genres')
            ? 'Noir'
            : req.path.endsWith('/Tags')
            ? 'Night'
            : 'Movie';
        if (name != 'Movie') {
          return {
            'Items': [
              {
                'Id': 'facet-$name',
                'Name': name,
                'ImageTags': {'Primary': 'cover-$name'},
              },
              {'Id': 'bare', 'Name': 'Without cover'},
            ],
            'TotalRecordCount': 2,
          };
        }
        if (req.path.endsWith('/Years')) {
          return {
            'Items': [
              {'Id': 'y', 'Name': '2025'},
            ],
          };
        }
        return {
          'Items': [
            {'Id': 'id', 'Name': name, 'Type': 'Movie'},
          ],
          'TotalRecordCount': 40,
        };
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const ItemListPage(
              parentId: 'vault',
              collectionType: 'movies',
              library: true,
              title: 'Vault',
            ),
          ),
          GoRoute(
            path: '/list',
            builder: (_, state) {
              final q = state.uri.queryParameters;
              return ItemListPage(
                parentId: q['parentId'],
                genre: q['genre'],
                tag: q['tag'],
                collectionType: q['collectionType'],
                title: q['title']!,
              );
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            embyProvider.overrideWithValue(stubClient(adapter)),
            cacheBoxProvider.overrideWithValue(box),
            stateBoxProvider.overrideWithValue(box),
          ],
          child: FluentApp.router(
            routerConfig: router,
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tab(String name) async {
        final target = find.byKey(ValueKey('library-tab-$name'));
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pumpAndSettle();
      }

      expect(find.text('40 items'), findsOneWidget);
      final sort = find.byKey(const Key('librarySort'));
      final filter = find.byKey(const Key('libraryFilterToggle'));
      void checkHeights() {
        final tab = find.byKey(const ValueKey('library-tab-all'));
        expect(t.getSize(tab).height, browseChromeHeight);
        expect(t.getSize(sort).height, browseChromeHeight);
        expect(t.getSize(filter).height, browseChromeHeight);
      }

      Future<void> choose(Finder control, Object value) async {
        await t.tap(control);
        await t.pumpAndSettle();
        expect(
          t.getSize(find.byType(GlassMenu)).width,
          t.getSize(control).width,
        );
        final choice = find.byKey(ValueKey('choice-$value'));
        await t.ensureVisible(choice);
        await t.tap(choice);
        await t.pumpAndSettle();
      }

      checkHeights();
      expect(find.byKey(const ValueKey('filterOff')), findsOneWidget);
      await choose(sort, 'CriticRating');
      expect(adapter.requests.last.queryParameters['SortBy'], 'CriticRating');
      await choose(sort, 'CriticRating');
      expect(adapter.requests.last.queryParameters['SortOrder'], 'Ascending');
      await choose(sort, 'Random');
      expect(adapter.requests.last.queryParameters['RandomSeed'], isA<int>());
      await t.tap(filter);
      await t.pumpAndSettle();
      for (final key in ['libraryPlayed', 'libraryGenre', 'libraryYear']) {
        final chip = t.getRect(find.byKey(Key(key)));
        expect(chip.center.dy, closeTo(t.getCenter(filter).dy, 1));
        expect(chip.right, lessThan(t.getTopLeft(filter).dx));
      }
      expect(find.byKey(const ValueKey('filterOff')), findsOneWidget);
      await choose(find.byKey(const Key('libraryYear')), 2025);
      expect(adapter.requests.last.queryParameters['Years'], '2025');
      await t.tap(filter); await t.pumpAndSettle();
      expect(find.descendant(of: filter, matching: find.byIcon(FluentIcons.filter)), findsOneWidget);
      await t.tap(filter); await t.pumpAndSettle();
      await choose(find.byKey(const Key('libraryYear')), 0);
      expect(find.byKey(const ValueKey('filterOff')), findsOneWidget);
      await t.tap(sort);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(GlassMenu), findsNothing);
      await tab('resume');
      expect(adapter.requests.last.path, endsWith('/Items/Resume'));
      await tab('favorites');
      expect(adapter.requests.last.queryParameters['IsFavorite'], 'true');
      for (final (name, label, param) in [
        ('genres', 'Noir', 'Genres'),
        ('tags', 'Night', 'Tags'),
      ]) {
        final previous = adapter.requests.length;
        await tab(name);
        expect(
          adapter.requests.skip(previous).map((r) => r.path),
          [endsWith('/$param')],
          reason: 'Loading facet cards never queries movies for a collage',
        );
        final images = t.widgetList<EmbyImage>(find.byType(EmbyImage));
        final original = images.singleWhere(
          (image) => image.itemId == 'facet-$label',
        );
        expect(original.type, 'Primary');
        expect(original.tag, 'cover-$label');
        expect(
          images.singleWhere((image) => image.itemId == 'bare').tag,
          isNull,
        );
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(adapter.requests.last.queryParameters[param], label);
        router.pop();
        await t.pumpAndSettle();
      }
      await tab('collections');
      expect(
        adapter.requests.last.queryParameters['IncludeItemTypes'],
        'BoxSet',
      );
      await tab('folders');
      expect(adapter.requests.last.queryParameters['Recursive'], 'false');
      expect(
        adapter.requests.last.queryParameters.containsKey('IncludeItemTypes'),
        isFalse,
      );
      expect(
        adapter.requests.every((r) => r.queryParameters['ParentId'] == 'vault'),
        isTrue,
      );
      t.view.physicalSize = const Size(420, 720);
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const ValueKey('library-tab-all')));
      await tab('all');
      await t.tap(filter);
      await t.pumpAndSettle();
      checkHeights();
      expect(t.getCenter(filter).dy, closeTo(t.getCenter(sort).dy, 1));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 11));
      // The test binding fails on any unhandled layout or interaction exception.
    },
  );

  testWidgets(
    'cold wall reserves poster bounds; cached refresh keeps the title',
    (t) async {
      final box = await Hive.openBox<Object?>(
        'skeletonWall',
        bytes: Uint8List(0),
      );
      addTearDown(Hive.close);
      var response = Completer<Object?>();
      final adapter = StubHttpAdapter(
        (req) => req.path.endsWith('/Items') ? response.future : emptyItems(),
      );
      final scope = ProviderScope(
        overrides: [
          embyProvider.overrideWithValue(stubClient(adapter)),
          cacheBoxProvider.overrideWithValue(box),
          stateBoxProvider.overrideWithValue(box),
        ],
        child: FluentApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ItemListPage(
            title: 'Vault',
            parentId: 'vault',
            library: true,
          ),
        ),
      );
      await t.pumpWidget(scope);
      await t.pump(const Duration(milliseconds: 100));
      final rect = t.getRect(find.byType(SkeletonBox).first);
      expect(find.byKey(const Key('librarySort')), findsOneWidget);
      response.complete(_movieItem());
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(EmbyImage).first), rect);
      expect(find.text('Movie'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      response = Completer<Object?>();
      await t.pumpWidget(scope);
      await t.pump();
      expect(find.text('Movie'), findsOneWidget);
      expect(find.byType(SkeletonCard), findsNothing);
      response.complete(emptyItems());
      await t.pumpAndSettle();
      expect(find.byType(SkeletonCard), findsNothing);
      expect(find.text('Movie'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets('slow metadata still opens the full filter row at once', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 800);
    addTearDown(t.view.reset);
    final box = await Hive.openBox<Object?>('tabsSlow', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final genres = Completer<Object?>();
    final years = Completer<Object?>();
    final adapter = StubHttpAdapter((req) {
      if (req.path.endsWith('/Genres')) return genres.future;
      if (req.path.endsWith('/Years')) return years.future;
      return _movieItem();
    });

    await pumpLibrary(t, adapter, box);
    // Prefetched with the page, before the filter is ever opened.
    expect(adapter.requests.any((r) => r.path.endsWith('/Genres')), isTrue);
    expect(adapter.requests.any((r) => r.path.endsWith('/Years')), isTrue);

    final filter = find.byKey(const Key('libraryFilterToggle'));
    await t.ensureVisible(filter);
    await t.tap(filter);
    await t.pump();

    final played = find.byKey(const Key('libraryPlayed'));
    final genre = find.byKey(const Key('libraryGenre'));
    final year = find.byKey(const Key('libraryYear'));
    for (final chip in [played, genre, year]) {
      expect(chip, findsOneWidget);
      expect(t.getRect(chip).center.dy, closeTo(t.getCenter(filter).dy, 1));
      expect(t.getRect(chip).right, lessThan(t.getTopLeft(filter).dx));
    }
    // Missing metadata is disabled, not absent and not an empty menu.
    for (final chip in [genre, year]) {
      await t.tap(chip, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.byType(GlassMenu), findsNothing);
    }

    genres.complete({
      'Items': [
        {'Id': 'g', 'Name': 'Noir'},
      ],
      'TotalRecordCount': 1,
    });
    years.complete(emptyItems());
    await t.pumpAndSettle();
    // The late metadata fills the already complete row instead of moving it.
    expect(t.getRect(genre).center.dy, closeTo(t.getRect(played).center.dy, 1));
    await t.tap(genre);
    await t.pumpAndSettle();
    expect(find.byType(GlassMenu), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    // Empty years stay unavailable rather than opening an empty menu.
    await t.tap(year, warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.byType(GlassMenu), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed metadata leaves no empty targets and retry fills them', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 800);
    addTearDown(t.view.reset);
    final box = await Hive.openBox<Object?>('tabsFail', bytes: Uint8List(0));
    addTearDown(Hive.close);
    var failing = true;
    final adapter = StubHttpAdapter((req) {
      final metadata =
          req.path.endsWith('/Genres') || req.path.endsWith('/Years');
      if (failing && metadata) return (500, {'message': 'down'});
      if (req.path.endsWith('/Genres')) {
        return {
          'Items': [
            {'Id': 'g', 'Name': 'Noir'},
          ],
          'TotalRecordCount': 1,
        };
      }
      if (req.path.endsWith('/Years')) return emptyItems();
      return _movieItem();
    });

    await pumpLibrary(t, adapter, box);
    final filter = find.byKey(const Key('libraryFilterToggle'));
    await t.ensureVisible(filter);
    await t.tap(filter);
    await t.pump();

    final retry = find.byKey(const Key('libraryFilterRetry'));
    expect(retry, findsOneWidget);
    final genre = find.byKey(const Key('libraryGenre'));
    final year = find.byKey(const Key('libraryYear'));
    for (final chip in [genre, year]) {
      await t.tap(chip, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.byType(GlassMenu), findsNothing);
    }

    failing = false;
    final before = adapter.requests.length;
    await t.ensureVisible(retry);
    await t.tap(retry);
    await t.pumpAndSettle();
    expect(adapter.requests.length, greaterThan(before));
    await t.tap(genre);
    await t.pumpAndSettle();
    expect(find.byType(GlassMenu), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
