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

String _backdropId(WidgetTester tester) => tester
    .widget<EmbyImage>(
      find.descendant(
        of: find.byKey(const Key('homeHero')),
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
    List<Object?> resume = const [],
    StubHttpAdapter? stub,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    state.put('locale', locale);
    state.put('servers', '[$_serverJson]');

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
    for (final size in [const Size(480, 640), const Size(1280, 720)]) {
      testWidgets(
        'home keeps long $locale titles and controls clear of the dock at $size',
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
            expect(
              tester.getBottomLeft(viewport).dy,
              lessThan(tester.getTopLeft(dock).dy),
            );
            if (scale == 1) {
              expect(
                tester.getBottomLeft(label).dy,
                lessThanOrEqualTo(tester.getBottomLeft(viewport).dy),
              );
            }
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

  testWidgets('hero text keeps a dark scrim over light and dark art', (
    tester,
  ) async {
    await pumpHome(tester, [_movie]);
    final scrim = tester.widget<DecoratedBox>(
      find.byKey(const Key('heroTextScrim')),
    );
    final gradient =
        (scrim.decoration as BoxDecoration).gradient! as LinearGradient;
    Color over(Color art, Color veil) => Color.alphaBlend(veil, art);
    double luminance(Color color) => color.computeLuminance();
    double contrast(Color foreground, Color background) =>
        (luminance(foreground) + .05) / (luminance(background) + .05);
    for (final art in [Colors.white, Colors.black]) {
      for (final veil in gradient.colors) {
        final background = over(art, veil);
        expect(
          contrast(SealColors.textSecondary, background),
          greaterThan(4.5),
        );
        expect(contrast(SealColors.textPrimary, background), greaterThan(7));
      }
    }
    expect(find.text('Hero Movie  ·  2008').hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('heroDetails')).hitTestable(), findsOneWidget);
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

  for (final scale in [1.25, 1.5]) {
    testWidgets(
      'the home hero fades to transparent before the edge at $scale x',
      (tester) async {
        await pumpHome(tester, [_movie]);
        tester.view.devicePixelRatio = scale;
        tester.view.physicalSize = const Size(1400, 907);
        await _advance(tester);
        final hero = find.byKey(const Key('homeHero'));
        final layer = tester.renderObject<RenderRepaintBoundary>(
          find.ancestor(of: hero, matching: find.byType(RepaintBoundary)).first,
        );
        expect(layer.size, tester.getSize(hero));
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

  testWidgets('floating arrows reserve no space in the hero content', (
    tester,
  ) async {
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
    expect(tester.getRect(overview), bounds);
    await _hoverHero(tester);
    expect(_arrowOpacity(tester, 'heroNext'), 1);
    expect(tester.getRect(overview), bounds);
  });

  testWidgets('hero arrows show only while hovered or keyboard focused', (
    tester,
  ) async {
    await pumpHome(tester, [_movieN(1), _movieN(2)]);
    expect(_arrowOpacity(tester, 'heroPrev'), 0);
    expect(_arrowOpacity(tester, 'heroNext'), 0);

    final mouse = await _hoverHero(tester);
    final middle = tester.getCenter(find.byKey(const Key('homeHero'))).dy;
    for (final key in ['heroPrev', 'heroNext']) {
      expect(tester.getCenter(find.byKey(Key(key))).dy, closeTo(middle, 0.01));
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

  testWidgets('reduced motion stops rotation but leaves manual paging', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpHome(tester, [_movieN(1), _movieN(2)]);
    await tester.pump(const Duration(seconds: 9));
    expect(_backdropId(tester), 'm1');
    await _hoverHero(tester);
    await tester.tap(find.byKey(const Key('heroNext')));
    await _advance(tester);
    expect(_backdropId(tester), 'm2');
  });

  testWidgets('the hero still advances on its own', (tester) async {
    await pumpHome(tester, [_movieN(1), _movieN(2)]);
    expect(_backdropId(tester), 'm1');
    await tester.pump(const Duration(seconds: 8));
    await _advance(tester);
    expect(_backdropId(tester), 'm2');
  });
}
