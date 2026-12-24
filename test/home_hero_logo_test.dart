import 'dart:convert';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/core/widgets/media_title.dart';
import 'package:sealplayer2/features/home/home_page.dart';

import 'support/fake_emby.dart';

const _serverJson =
    '{"id":"s1:user-1","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}],"route":0}';

const _movie = {
  'Id': 'm1',
  'Name': 'Hero Movie',
  'Type': 'Movie',
  'ProductionYear': 2008,
  'ImageTags': {'Primary': 'poster', 'Logo': 'hero-logo'},
  'BackdropImageTags': ['backdrop'],
};

Map<String, Object?> _items(List<Object?> items) => {
  'Items': items,
  'TotalRecordCount': items.length,
};

Map<String, Object?> _movieN(int n) => {
  'Id': 'm$n',
  'Name': 'Hero Movie $n',
  'Type': 'Movie',
  'ProductionYear': 2008,
  'BackdropImageTags': ['backdrop$n'],
};

final _artwork = find.byKey(const Key('homeHeroArtwork'));
final _hero = find.byKey(const Key('homeHero'));

double _artOpacity(WidgetTester tester) =>
    tester.element(_artwork).findAncestorWidgetOfExactType<Opacity>()!.opacity;

double _opacity(WidgetTester tester, String key) =>
    tester.widget<Opacity>(find.byKey(Key(key))).opacity;

String _backdropId(WidgetTester tester) => tester
    .widget<EmbyImage>(
      find.descendant(
        of: _artwork,
        matching: find.byWidgetPredicate(
          (widget) => widget is EmbyImage && widget.type == 'Backdrop',
        ),
      ),
    )
    .itemId!;

double _arrowOpacity(WidgetTester tester, String key) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byKey(Key(key)),
        matching: find.byType(AnimatedOpacity),
      ),
    )
    .opacity;

FocusNode _focusNode(WidgetTester tester, Key key) => tester
    .widget<FocusableActionDetector>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(FocusableActionDetector),
      ),
    )
    .focusNode!;

Future<TestGesture> _hoverHero(WidgetTester tester) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: Offset.zero);
  addTearDown(gesture.removePointer);
  await tester.pump();
  await gesture.moveTo(tester.getCenter(find.byKey(const Key('homeHero'))));
  await tester.pump();
  return gesture;
}

// Image requests are intentionally pending. Advance finite navigation and hover
// transitions without waiting for the repeating image placeholder to settle.
Future<void> _advance(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;

  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  Future<void> pumpHome(
    WidgetTester tester,
    List<Object?> items, {
    Size size = const Size(1400, 900),
    String locale = 'en',
    bool disableImagePreload = false,
    List<Object?> resume = const [],
    StubHttpAdapter? stub,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    state.put('locale', locale);
    final server = Server.fromJson(
      jsonDecode(_serverJson) as Map<String, dynamic>,
    );
    state.put(
      'servers',
      jsonEncode([server.copyWith(disableImagePreload: disableImagePreload)]),
    );

    final adapter =
        stub ??
        StubHttpAdapter((request) {
          final path = request.path;
          if (path.endsWith('/Views')) {
            return _items([
              {
                'Id': 'v1',
                'Name': 'Films',
                'Type': 'CollectionFolder',
                'CollectionType': 'movies',
              },
            ]);
          }
          if (path.endsWith('/Items/Resume')) return _items(resume);
          if (path.endsWith('/Items/Latest')) return [];
          if (path.endsWith('/Items')) return _items(items);
          return _items([]);
        });

    await tester.pumpWidget(
      ProviderScope(
        retry: (count, error) => null,
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          cacheBoxProvider.overrideWithValue(cache),
          deviceIdProvider.overrideWithValue('test-device'),
          embyProvider.overrideWithValue(stubClient(adapter)),
        ],
        child: const SealApp(),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets(
    'home latest rows retry only that row and distinguish saved, missing, and empty data',
    (tester) async {
      final latestKey = 's1:user-1|latest|v1';
      final requests = <String>[];
      var failing = true;
      final adapter = StubHttpAdapter((request) {
        final path = request.path;
        requests.add(path);
        if (path.endsWith('/Views')) {
          return _items([
            {
              'Id': 'v1',
              'Name': 'Films',
              'Type': 'CollectionFolder',
              'CollectionType': 'movies',
            },
          ]);
        }
        if (path.endsWith('/Items/Resume')) return _items([]);
        if (path.endsWith('/Items/Latest')) {
          return failing ? (503, {}) : _items([]);
        }
        if (path.endsWith('/Items')) return _items([]);
        return _items([]);
      });

      await pumpHome(tester, [], stub: adapter);
      await _advance(tester);
      expect(find.text('Latest · Films'), findsOneWidget);
      expect(find.byType(InfoBar), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await _advance(tester);
      expect(
        requests.where((path) => path.endsWith('/Items/Latest')),
        hasLength(2),
      );
      expect(
        requests.where((path) => path.endsWith('/Items/Resume')),
        hasLength(1),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await cache.put(
        latestKey,
        jsonEncode([BaseItem.fromJson(_movieN(1)).toJson()]),
      );
      failing = true;
      requests.clear();
      await pumpHome(tester, [], stub: adapter);
      await _advance(tester);
      expect(find.text('Hero Movie 1'), findsOneWidget);
      expect(find.text('Showing saved items'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await _advance(tester);
      expect(
        requests.where((path) => path.endsWith('/Items/Latest')),
        hasLength(2),
      );
      expect(
        requests.where((path) => path.endsWith('/Items/Resume')),
        hasLength(1),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await cache.clear();
      failing = false;
      requests.clear();
      await pumpHome(tester, [], stub: adapter);
      expect(find.text('Latest · Films'), findsNothing);
      expect(find.byType(InfoBar), findsNothing);
      expect(
        requests.where((path) => path.endsWith('/Items/Latest')),
        hasLength(1),
      );
    },
  );

  for (final locale in ['zh', 'en']) {
    for (final size in [
      const Size(480, 640),
      const Size(1280, 720),
      const Size(1920, 1080),
    ]) {
      testWidgets(
        'home previews half a cover with long $locale titles at $size',
        (tester) async {
          await (FontLoader('MiSans')
                ..addFont(rootBundle.load('assets/fonts/MiSans-Regular.ttf')))
              .load();
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final title =
              ((locale == 'zh'
                          ? '漫长的归途与那场从未结束的旅行'
                          : 'The long journey back home ') *
                      3)
                  .trim();
          await pumpHome(
            tester,
            [
              {
                ..._movieN(1),
                'Name': title,
                'Overview': title * 3,
                'CommunityRating': 8.36,
                'Genres': ['Drama', 'Adventure', 'Mystery'],
              },
              _movieN(2),
            ],
            size: size,
            locale: locale,
            resume: [
              for (final number in [1, 2])
                {
                  'Id': 'ep$number',
                  'Type': 'Episode',
                  'Name': title,
                  'SeriesName': title,
                  'IndexNumber': number,
                },
            ],
          );
          final dock = find.ancestor(
            of: find.byKey(const ValueKey(AppDestination.home)),
            matching: find.byType(WindowGlass),
          );
          final details = find.byKey(const Key('heroDetails'));
          final label = find.text('E2 $title');
          final cover = find.descendant(
            of: find.byType(MediaCard).first,
            matching: find.byType(EmbyImage),
          );
          final viewport = find
              .descendant(
                of: find.byType(HomePage),
                matching: find.byType(ListView),
              )
              .first;
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(of: viewport, matching: find.byType(Scrollable))
                .first,
          );
          for (final scale in [1.0, 1.25, 1.5]) {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            await _advance(tester);
            expect(tester.takeException(), isNull);
            expect(details.hitTestable(), findsOneWidget);
            expect(tester.getBottomLeft(viewport).dy, size.height);
            expect(tester.getCenter(cover).dy, closeTo(size.height, 2));
            await tester.ensureVisible(label);
            await _advance(tester);
            expect(
              tester.getBottomLeft(label).dy,
              lessThan(tester.getTopLeft(dock).dy),
            );
            scroll.position.jumpTo(0);
            await _advance(tester);
          }
        },
      );
    }
  }

  testWidgets('wheel over a cover glides vertically and reverses immediately', (
    tester,
  ) async {
    await pumpHome(tester, [_movie], resume: List.generate(12, _movieN));
    await _advance(tester);
    final card = find.byType(MediaCard).first;
    final context = tester.element(card);
    final page = Scrollable.of(context, axis: Axis.vertical).position;
    final rail = Scrollable.of(context, axis: Axis.horizontal).position;
    final point = tester.getTopLeft(card) + const Offset(50, 24);
    Future<void> wheel(double delta) => tester.sendEventToBinding(
      PointerScrollEvent(position: point, scrollDelta: Offset(0, delta)),
    );

    await wheel(80);
    expect(page.pixels, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(page.pixels, inExclusiveRange(0, 80));
    for (var tick = 0; tick < 3; tick++) {
      final before = page.pixels;
      await wheel(40);
      await tester.pump(const Duration(milliseconds: 16));
      expect(page.pixels, greaterThan(before));
    }
    await tester.pump(const Duration(milliseconds: 200));
    expect(page.pixels, 200);
    expect(rail.pixels, 0);

    await wheel(-120);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final turningPoint = page.pixels;
    await wheel(40);
    await tester.pump(const Duration(milliseconds: 16));
    expect(page.pixels, greaterThan(turningPoint));
    await tester.pump(const Duration(milliseconds: 200));
    expect(page.pixels, closeTo(turningPoint + 40, 0.001));
    expect(page.isScrollingNotifier.value, isFalse);
  });

  testWidgets(
    'the dock floats over scrolling covers and leaves the last row accessible',
    (tester) async {
      await pumpHome(
        tester,
        [_movie],
        size: const Size(1280, 720),
        resume: [for (var index = 1; index <= 4; index++) _movieN(index)],
      );
      await _advance(tester);
      final library = find.byKey(const ValueKey(AppDestination.library));
      final dock = find.ancestor(
        of: library,
        matching: find.byType(WindowGlass),
      );
      final dockRect = tester.getRect(dock);
      final cards = find.byType(MediaCard);
      final underDock = tester.getRect(cards.at(2));
      expect(underDock.contains(tester.getCenter(library)), isTrue);
      expect(library.hitTestable(), findsOneWidget);
      final leftCard = tester.getRect(cards.first);
      final atDockHeight = Alignment(
        0,
        (dockRect.center.dy - leftCard.center.dy) * 2 / leftCard.height,
      );
      expect(cards.first.hitTestable(at: atDockHeight), findsOneWidget);
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(HomePage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await _advance(tester);
      expect(tester.getRect(dock), dockRect);
      expect(
        tester.getBottomLeft(find.text('Films')).dy,
        lessThan(dockRect.top),
      );
      expect(find.text('Films').hitTestable(), findsOneWidget);
      await tester.tap(library);
      await _advance(tester);
      expect(
        tester
            .getBottomLeft(find.byKey(const PageStorageKey('libraryAccounts')))
            .dy,
        720,
      );
    },
  );

  testWidgets(
    'the hero requests the community rating and shows a gold star before the year',
    (tester) async {
      final adapter = StubHttpAdapter((request) {
        if (request.path.endsWith('/Items')) {
          return _items([
            {..._movie, 'CommunityRating': 8.36},
          ]);
        }
        return emptyItems();
      });
      await pumpHome(tester, [], stub: adapter);
      final request = adapter.requests.singleWhere(
        (request) => request.path.endsWith('/Items'),
      );
      expect(request.queryParameters['Fields'], contains('CommunityRating'));

      const meta = 'Hero Movie  ·  ★ 8.4  ·  2008';
      final span = tester.widget<Text>(find.text(meta)).textSpan!;
      final star = span.getSpanForPosition(
        TextPosition(offset: meta.indexOf('★')),
      );
      expect(star?.style?.color, SealColors.ratingStar);
    },
  );

  testWidgets(
    'the hero uses the logo and still shows the title before the year',
    (tester) async {
      await pumpHome(tester, [_movie]);

      final logo = find.byWidgetPredicate(
        (widget) => widget is EmbyImage && widget.type == 'Logo',
      );
      expect(logo, findsOneWidget);
      expect(tester.widget<EmbyImage>(logo).itemId, 'm1');
      expect(tester.widget<EmbyImage>(logo).tag, 'hero-logo');
      expect(find.text('Hero Movie  ·  2008'), findsOneWidget);
    },
  );

  testWidgets('hero text has no panel and keeps a soft shadow', (tester) async {
    await pumpHome(tester, [
      {..._movie, 'Overview': 'A clear overview.'},
    ]);
    final scrim = tester.widget<DecoratedBox>(
      find.byKey(const Key('heroTextScrim')),
    );
    expect((scrim.decoration as BoxDecoration).color, isNull);
    expect((scrim.decoration as BoxDecoration).gradient, isNull);
    final title = tester.widget<MediaTitle>(find.byType(MediaTitle));
    expect(title.style!.shadows, isNotEmpty);
    expect(title.metaStyle.shadows, isNotEmpty);
    final overview = tester.widget<Text>(find.text('A clear overview.'));
    expect(overview.style!.shadows, isNotEmpty);
    expect(find.text('Hero Movie  ·  2008').hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('heroDetails')).hitTestable(), findsOneWidget);
  });

  testWidgets('disabling preloading only requests the displayed hero', (
    tester,
  ) async {
    await pumpHome(tester, [
      _movieN(61),
      _movieN(62),
    ], disableImagePreload: true);
    expect(_backdropId(tester), 'm61');
    for (final index in [61, 62]) {
      final image = ResizeImage(
        CachedNetworkImageProvider(
          '',
          cacheKey: 's1:user-1/m$index/Backdrop/backdrop$index/1920',
        ),
        width: 1920,
      );
      final key = await image.obtainKey(ImageConfiguration.empty);
      expect(tester.binding.imageCache.containsKey(key), index == 61);
    }
  });

  testWidgets('the next hero backdrop and logo are requested before paging', (
    tester,
  ) async {
    await pumpHome(tester, [
      _movieN(1),
      {
        ..._movieN(2),
        'ImageTags': {'Logo': 'next-logo'},
      },
    ]);
    expect(_backdropId(tester), 'm1');
    for (final (type, tag, width) in [
      ('Backdrop', 'backdrop2', 1920),
      ('Logo', 'next-logo', 840),
    ]) {
      final image = ResizeImage(
        CachedNetworkImageProvider(
          '',
          cacheKey: 's1:user-1/m2/$type/$tag/$width',
        ),
        width: width,
      );
      final key = await image.obtainKey(ImageConfiguration.empty);
      expect(tester.binding.imageCache.containsKey(key), isTrue, reason: type);
    }
  });

  Future<ScrollPosition> pumpScrollableHero(WidgetTester t) async {
    await pumpHome(
      t,
      [_movieN(1), _movieN(2)],
      size: const Size(1280, 480),
      resume: [_movieN(3)],
    );
    await _advance(t);
    return Scrollable.of(t.element(_hero)).position;
  }

  Future<void> checkEdgeFade(
    WidgetTester t,
    ScrollPosition page,
    List<String> sides,
    double start,
    double end,
  ) async {
    final edge = 'homeEdge${sides.first}';
    final samples = <double>[];
    for (var step = 0; step <= 10; step++) {
      page.jumpTo(start + (end - start) * step / 10);
      await t.pump();
      final opacity = _opacity(t, edge);
      for (final side in sides.skip(1)) {
        expect(_opacity(t, 'homeEdge$side'), opacity);
      }
      if (step > 0) {
        // Bound each step, with a gentler start and finish.
        final limit = step == 1 || step == 10 ? .02 : .075;
        expect(
          opacity - samples.last,
          inExclusiveRange(0, limit),
          reason: '$edge at step $step',
        );
      }
      samples.add(opacity);
    }
    expect(samples.first, 0);
    expect(samples[5], closeTo(.25, .001));
    expect(samples.last, .5);

    // Reversing lands on the same value immediately, with no settling animation.
    page.jumpTo((start + end) / 2);
    await t.pump();
    expect(_opacity(t, edge), samples[5]);
    await _advance(t);
    expect(_opacity(t, edge), samples[5]);
  }

  testWidgets('wheel and taps pass through the fading home layers', (t) async {
    final page = await pumpScrollableHero(t);
    final height = t.getSize(_hero).height;
    final half = Curves.easeOutCubic.transform(.5);
    final foreground = find.byKey(
      const Key('homeHeroForeground'),
      skipOffstage: false,
    );
    final top = t.getTopLeft(foreground).dy;
    final ignore = t
        .element(_artwork)
        .findAncestorWidgetOfExactType<IgnorePointer>();
    expect(ignore!.ignoring, isTrue);
    expect(_artOpacity(t), 1);
    await t.sendEventToBinding(
      PointerScrollEvent(
        position: t.getCenter(find.byKey(const Key('homeEdgeLeft'))),
        scrollDelta: Offset(0, height * .46),
      ),
    );
    await _advance(t);
    expect(page.pixels, closeTo(height * .46, .01));
    expect(t.getTopLeft(_artwork).dy, closeTo(-page.pixels * .45, .01));
    expect(t.getTopLeft(foreground).dy, closeTo(top - page.pixels, .01));
    expect(_artOpacity(t), closeTo(1 - half, .001));

    Future<void> scrollTo(double y) async {
      page.jumpTo(y);
      await t.pump();
    }

    await scrollTo(height * .55);
    expect(t.widget<Opacity>(foreground).opacity, 1);
    await scrollTo(height * .775);
    expect(
      t.widget<Opacity>(foreground).opacity,
      closeTo(1 - .75 * half, .001),
    );
    await scrollTo(height * .92);
    expect(_artOpacity(t), 0);

    // Place the second pagination dot under the top gradient.
    final next = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'Hero Movie 2',
    );
    await scrollTo(page.pixels + t.getCenter(next).dy - 8);
    final edge = t.getRect(find.byKey(const Key('homeEdgeTop')));
    expect(edge.contains(t.getCenter(next)), isTrue);
    await t.tap(next);
    await _advance(t);
    expect(_backdropId(t), 'm2');

    await scrollTo(height);
    expect(t.widget<Opacity>(foreground).opacity, closeTo(.25, .001));
  });

  const sides = ['Left', 'Top', 'Right'];
  testWidgets('home edges follow scroll smoothly up to half opacity', (t) async {
    final page = await pumpScrollableHero(t);
    final height = t.getSize(_hero).height;
    await checkEdgeFade(t, page, sides, height * .5, height);
    final end = page.maxScrollExtent;
    await checkEdgeFade(t, page, ['Bottom'], end - 200, end);
  });

  testWidgets('home edge insets and fades work without a hero', (t) async {
    await pumpHome(t, [], size: const Size(1280, 480), resume: [_movieN(3)]);
    await _advance(t);
    expect(_hero, findsNothing);
    expect(_artwork, findsNothing);
    for (final (width, inset) in [(1280.0, 24.0), (480.0, 16.0)]) {
      t.view.physicalSize = Size(width, 480);
      await _advance(t);
      for (final side in ['Left', 'Top', 'Right', 'Bottom']) {
        final edge = find.byKey(Key('homeEdge$side'));
        final size = t.getSize(edge);
        final horizontal = side == 'Top' || side == 'Bottom';
        expect(horizontal ? size.height : size.width, inset);
        final ignore = t
            .element(edge)
            .findAncestorWidgetOfExactType<IgnorePointer>();
        expect(ignore!.ignoring, isTrue);
      }
    }
    final card = t.element(find.byType(MediaCard).first);
    final page = Scrollable.of(card, axis: Axis.vertical).position;
    await checkEdgeFade(t, page, sides, 0, 96);
    final end = page.maxScrollExtent;
    await checkEdgeFade(t, page, ['Bottom'], end - 200, end);

    // A short page must still start clear, even inside the bottom fade range.
    t.view.physicalSize = Size(480, 480 + end - 40);
    await _advance(t);
    expect(page.maxScrollExtent, closeTo(40, .001));
    await checkEdgeFade(t, page, ['Bottom'], 0, page.maxScrollExtent);
    t.view.physicalSize = Size(480, 480 + end + 1);
    await _advance(t);
    expect(page.maxScrollExtent, 0);
    expect(_opacity(t, 'homeEdgeBottom'), 0);
  });

  for (final scale in [1.25, 1.5]) {
    testWidgets(
      'the home hero fades to transparent before the edge at $scale x',
      (tester) async {
        await pumpHome(tester, [_movie]);
        tester.view.devicePixelRatio = scale;
        tester.view.physicalSize = const Size(1400, 907);
        await _advance(tester);
        final layer = tester.renderObject<RenderRepaintBoundary>(_artwork);
        expect(layer.size, tester.getSize(_hero));
        final image = (await tester.runAsync(
          () => layer.toImage(pixelRatio: scale),
        ))!;
        addTearDown(image.dispose);
        final pixels = (await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        int alpha(int row) => pixels.getUint8((row * image.width + 10) * 4 + 3);
        expect(alpha(image.height ~/ 2), greaterThan(0));
        for (var row = image.height - 4; row < image.height; row++) {
          expect(alpha(row), 0, reason: 'row $row');
        }
      },
    );
  }

  testWidgets('hero arrows switch items and wrap both ways', (tester) async {
    await pumpHome(tester, [_movieN(1), _movieN(2), _movieN(3)]);
    await _hoverHero(tester);

    Future<void> tap(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await _advance(tester);
    }

    expect(_backdropId(tester), 'm1');
    await tap('heroNext');
    expect(_backdropId(tester), 'm2');
    await tap('heroNext');
    expect(_backdropId(tester), 'm3');
    await tap('heroNext');
    expect(_backdropId(tester), 'm1');
    await tap('heroPrev');
    expect(_backdropId(tester), 'm3');
  });

  testWidgets(
    'library and favorites use the last visible hero behind both toolbars',
    (t) async {
      await pumpHome(t, [_movieN(1), _movieN(2)]);
      await _hoverHero(t);
      await t.tap(find.byKey(const Key('heroNext')));
      await _advance(t);
      for (final tab in ['Library', 'Favorites']) {
        await t.tap(find.text(tab).last);
        await _advance(t);
        final back = find.byType(HomeBackdrop);
        expect(t.getRect(back), const Rect.fromLTWH(0, 0, 1400, 900));
        expect(
          t
              .widget<EmbyImage>(
                find.descendant(of: back, matching: find.byType(EmbyImage)),
              )
              .itemId,
          'm2',
        );
        expect(
          find.text(tab),
          findsOneWidget,
          reason: 'only the dock has the tab name',
        );
      }
    },
  );

  testWidgets(
    'one hero uses the page inset and hovering arrows keeps the text still',
    (tester) async {
      final movie = {..._movieN(1), 'Overview': 'Overview text ' * 40};
      await pumpHome(tester, [movie]);
      tester.view.physicalSize = const Size(720, 900);
      await _advance(tester);
      final overview = find.text(movie['Overview']! as String);
      final bounds = tester.getRect(overview);
      await tester.pumpWidget(const SizedBox());
      await cache.clear();
      await pumpHome(tester, [movie, _movieN(2)]);
      tester.view.physicalSize = const Size(720, 900);
      await _advance(tester);
      final withArrows = tester.getRect(overview);
      expect(bounds.left, 24);
      expect(withArrows.left, bounds.left + 48);
      await _hoverHero(tester);
      expect(_arrowOpacity(tester, 'heroNext'), 1);
      expect(tester.getRect(overview), withArrows);
    },
  );

  testWidgets('hero arrows show only while hovered or keyboard focused', (
    tester,
  ) async {
    await pumpHome(tester, [_movieN(1), _movieN(2)]);
    expect(_arrowOpacity(tester, 'heroPrev'), 0);
    expect(_arrowOpacity(tester, 'heroNext'), 0);

    final mouse = await _hoverHero(tester);
    final middle = tester.getCenter(find.byKey(const Key('homeHero'))).dy;
    for (final key in ['heroPrev', 'heroNext']) {
      final arrow = find.byKey(Key(key));
      expect(tester.getCenter(arrow).dy, closeTo(middle, 0.01));
      final glass = find.descendant(
        of: arrow,
        matching: find.byType(WindowGlass),
      );
      expect(tester.widget<WindowGlass>(glass).blur, isTrue);
      expect(tester.getSize(glass), const Size.square(48));
    }
    expect(_arrowOpacity(tester, 'heroPrev'), 1);
    expect(_arrowOpacity(tester, 'heroNext'), 1);
    final nextButton = find.descendant(
      of: find.byKey(const Key('heroNext')),
      matching: find.byType(IconButton),
    );
    expect(tester.getSize(nextButton), const Size.square(48));
    expect(
      tester.getSize(
        find.descendant(
          of: nextButton,
          matching: find.byIcon(FluentIcons.chevron_right),
        ),
      ),
      const Size.square(24),
    );

    await mouse.moveTo(
      tester.getBottomLeft(find.byKey(const Key('homeHero'))) +
          const Offset(4, 6),
    );
    await tester.pump();
    expect(_arrowOpacity(tester, 'heroPrev'), 0);

    expect(find.byKey(const Key('heroPlay')), findsNothing);
    _focusNode(tester, const Key('heroDetails')).requestFocus();
    await tester.pump();
    expect(_arrowOpacity(tester, 'heroPrev'), 1);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(_focusNode(tester, const Key('heroPrev')).hasFocus, isTrue);

    _focusNode(tester, const Key('heroDetails')).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focusNode(tester, const Key('heroNext')).hasFocus, isTrue);
  });

  testWidgets('a single hero item shows no arrows', (tester) async {
    await pumpHome(tester, [_movieN(1)]);
    await _hoverHero(tester);
    expect(find.byKey(const Key('heroPrev')), findsNothing);
    expect(find.byKey(const Key('heroNext')), findsNothing);
  });

  testWidgets('reduced motion keeps manual paging and fades without parallax', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final page = await pumpScrollableHero(tester);
    await tester.pump(const Duration(seconds: 9));
    expect(_backdropId(tester), 'm1');
    await _hoverHero(tester);
    await tester.tap(find.byKey(const Key('heroNext')));
    await _advance(tester);
    expect(_backdropId(tester), 'm2');
    page.jumpTo(tester.getSize(_hero).height * .46);
    await tester.pump();
    expect(tester.getTopLeft(_artwork).dy, 0);
    final half = Curves.easeOutCubic.transform(.5);
    expect(_artOpacity(tester), closeTo(1 - half, .001));
  });

  testWidgets('hero rotation restarts 8s after reentry', (tester) async {
    final page = await pumpScrollableHero(tester);
    await tester.pump(const Duration(seconds: 4));
    page.jumpTo(tester.getSize(_hero).height);
    await tester.pump();
    await tester.pump(const Duration(seconds: 8));
    await _advance(tester);
    expect(_backdropId(tester), 'm1');
    page.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 7999));
    expect(_backdropId(tester), 'm1');
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.widget<MediaTitle>(find.byType(MediaTitle)).item.id, 'm2');
  });
}
