import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/library_prefs.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/core/widgets/section_rail.dart';
import 'package:sealplayer2/features/detail/detail_page.dart'
    show episodesProvider;
import 'package:sealplayer2/features/detail/detail_series.dart';

import 'support/fake_emby.dart';

const _server = Server(
  id: 's1:user-1',
  name: 'Home',
  username: 'me',
  userId: 'user-1',
  routes: [ServerRoute(name: '', url: 'http://example.test')],
);

final _series = BaseItem(
  id: 's1',
  name: 'Show',
  type: 'Series',
  childCount: 2,
  imageTags: const {'Primary': 'seriestag'},
);

Map<String, Object?> _items(List<Map<String, Object?>> items) => {
  'Items': items,
  'TotalRecordCount': items.length,
};

Map<String, Object?> _episode(int number, {bool image = true}) => {
  'Id': 'e$number',
  'Name': 'Episode $number',
  'CommunityRating': 8.2,
  'Type': 'Episode',
  'SeriesId': 's1',
  'SeriesName': 'Show',
  'SeasonId': 'sea1',
  'ParentIndexNumber': 1,
  'IndexNumber': number,
  'Overview': 'Episode $number overview',
  'RunTimeTicks': 18000000000,
  'UserData': {'PlaybackPositionTicks': 0},
  if (image) 'ImageTags': {'Primary': 'tag$number'},
};

Map<String, Object?> _resumeItem(int number, int ticks) => {
  ..._episode(number),
  'UserData': {'PlaybackPositionTicks': ticks, 'PlayedPercentage': 10.0},
};

const _seasons = [
  {
    'Id': 'sea1',
    'Name': 'Season 1',
    'Type': 'Season',
    'IndexNumber': 1,
    'UserData': {'UnplayedItemCount': 2},
  },
  {'Id': 'sea2', 'Name': 'Season 2', 'Type': 'Season', 'IndexNumber': 2},
];

const _seasonsWithSpecials = [
  {'Id': 'sea0', 'Name': 'Specials', 'Type': 'Season', 'IndexNumber': 0},
  {'Id': 'sea1', 'Name': 'Season 1', 'Type': 'Season', 'IndexNumber': 1},
];

EmbyClient _client({
  List<Map<String, Object?>> seasons = _seasons,
  Map<String, List<Map<String, Object?>>>? episodes,
  List<Map<String, Object?>> resume = const [],
  bool nextUp = true,
  StubHttpAdapter? adapter,
}) {
  final bySeason =
      episodes ??
      {
        'sea1': [for (var i = 1; i <= 12; i++) _episode(i, image: i != 8)],
        'sea2': <Map<String, Object?>>[],
      };
  return stubClient(
    adapter ??
        StubHttpAdapter((request) {
          final path = request.path;
          if (path.endsWith('/Shows/s1/Seasons')) return _items(seasons);
          if (path.endsWith('/Items/Resume')) return _items(resume);
          if (path.endsWith('/Shows/s1/Episodes')) {
            return _items(bySeason[request.queryParameters['SeasonId']] ?? []);
          }
          if (path.endsWith('/Shows/NextUp')) {
            return _items(nextUp ? [_episode(3)] : []);
          }
          if (path.endsWith('/Items/e3')) {
            return {
              ..._episode(3),
              'SeriesName': 'Show',
              'ParentIndexNumber': 1,
            };
          }
          return emptyItems();
        }),
  );
}

Widget _app(
  Widget child, {
  EmbyClient? client,
  Locale locale = const Locale('zh'),
}) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    prefHideCount.provider.overrideWithBuild((_, _) => prefHideCount.fallback),
    prefShowRating.provider.overrideWithBuild((_, _) => true),
    prefImageQuality.provider.overrideWithBuild(
      (_, _) => prefImageQuality.fallback,
    ),
    embyProvider.overrideWithValue(client ?? _client()),
    currentServerProvider.overrideWithValue(_server),
  ],
  child: FluentApp.router(
    locale: locale,
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      FluentLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => ScaffoldPage(
            content: CustomScrollView(
              scrollCacheExtent: const ScrollCacheExtent.viewport(1),
              slivers: [
                child is SeasonSiblingsRow
                    ? SliverToBoxAdapter(child: child)
                    : child,
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/item/:id',
          builder: (context, state) =>
              ScaffoldPage(content: Text('item ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/play/:id',
          builder: (context, state) => ScaffoldPage(
            content: Text(
              'play ${state.pathParameters['id']} ${state.uri.queryParameters['start']}',
            ),
          ),
        ),
      ],
    ),
  ),
);

// Cover requests in this fixture never resolve. Let provider updates, scrolling
// and the season transition complete without waiting for the looping shimmer.
Future<void> _advance(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  EmbyClient? client,
  Locale locale = const Locale('zh'),
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(child, client: client, locale: locale));
  if (settle) {
    await _advance(tester);
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _openSeason(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(ValueKey('season-$id')));
  await _advance(tester);
}

BoxDecoration _cardDecoration(WidgetTester tester, String id) {
  final container = tester.widget<AnimatedContainer>(
    find
        .descendant(
          of: find.byKey(ValueKey('rail-card-$id')),
          matching: find.byType(AnimatedContainer),
        )
        .first,
  );
  return container.decoration! as BoxDecoration;
}

bool _isSelected(WidgetTester tester, String id) =>
    (_cardDecoration(tester, id).border! as Border).top.color ==
    SealColors.accent;

void main() {
  test('artwork starts at the current episode and stays within one batch', () {
    final episodes = List.generate(
      1000,
      (index) => BaseItem(id: 'e$index', name: 'Episode $index'),
    );
    final batch = episodeArtworkBatch(episodes, 'e819').toList();
    expect(batch.take(3), [episodes[819], episodes[820], episodes[818]]);
    expect(batch, hasLength(24));
    expect(batch.toSet(), episodes.sublist(808, 832).toSet());
    expect(episodeArtworkBatch(episodes, 'e999'), episodes.reversed.take(24));
    expect(episodeArtworkBatch(episodes, null), episodes.take(24));
    expect(
      episodeArtworkBatch(episodes.sublist(0, 6), 'e2').toSet(),
      episodes.take(6).toSet(),
    );
  });

  testWidgets(
    'a long rail preloads offscreen cards around resume, then around the new viewport',
    (tester) async {
      final controller = SeriesDetailController();
      addTearDown(controller.dispose);
      await _pump(
        tester,
        ProviderScope(
          overrides: [
            episodesProvider((seriesId: 's1', seasonId: 'sea1')).overrideWith(
              (ref) async => [
                for (var number = 1; number <= 1000; number++)
                  BaseItem.fromJson(_episode(number)),
              ],
            ),
          ],
          child: SeriesDetail(series: _series, controller: controller),
        ),
        client: _client(resume: [_resumeItem(820, 1000000000)]),
      );
      final rail = find.byType(SectionRail);
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: rail, matching: find.byType(Scrollable)),
      );
      final images = find.descendant(
        of: rail,
        matching: find.byType(EmbyImage, skipOffstage: false),
        skipOffstage: false,
      );
      Iterable<String?> loaded() =>
          tester.widgetList<EmbyImage>(images).map((image) => image.itemId);
      expect(find.text('Episode 820').hitTestable(), findsOneWidget);
      expect(find.text('Episode 825').hitTestable(), findsNothing);
      expect(loaded(), contains('e825'));
      expect(loaded().length, lessThan(24));
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await _advance(tester);
      expect(loaded(), contains('e1000'));
      expect(loaded(), isNot(contains('e820')));
      expect(loaded().length, lessThan(24));
      await _openSeason(tester, 'sea1');
      final covers = find.byType(EmbyImage, skipOffstage: false);
      expect(covers.evaluate().length, lessThan(24));
      await tester.tap(find.byKey(const ValueKey('jump-episode')));
      await _advance(tester);
      await tester.enterText(
        find.byKey(const ValueKey('jump-episode-input')),
        '820',
      );
      await tester.tap(find.byKey(const ValueKey('jump-episode-go')));
      await _advance(tester);
      expect(find.text('820. Episode 820').hitTestable(), findsOneWidget);
      expect(covers.evaluate().length, lessThan(24));
    },
  );

  testWidgets(
    'overview shows the chosen season rail with the next-up episode selected',
    (tester) async {
      late final SeriesDetailController controller;
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
      );
      addTearDown(controller.dispose);

      expect(find.text('季 (2)'), findsOneWidget);
      expect(find.byKey(const ValueKey('season-sea1')), findsOneWidget);
      expect(find.byKey(const ValueKey('season-sea2')), findsOneWidget);
      expect(find.byKey(const ValueKey('next-up-image')), findsNothing);
      // With history but nothing in progress, the rail opens on the next-up episode.
      expect(controller.selection?.id, 'e3');
      expect(_isSelected(tester, 'e3'), isTrue);
      expect(_isSelected(tester, 'e1'), isFalse);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('rail-card-e3')),
          matching: find.text('S1:E3'),
        ),
        findsOneWidget,
      );
      expect(find.text('Episode 3'), findsOneWidget);
      final overview = tester.widget<Text>(find.text('Episode 3 overview'));
      expect(overview.maxLines, 2);
      expect(overview.overflow, TextOverflow.ellipsis);
      expect(find.textContaining('Show'), findsNothing);
    },
  );

  testWidgets(
    'a conflict between resume and next up starts on the most recently unfinished episode',
    (tester) async {
      late final SeriesDetailController controller;
      final client = _client(resume: [_resumeItem(5, 9000000000)]);
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
        client: client,
      );
      addTearDown(controller.dispose);

      expect(controller.selection?.id, 'e5');
      expect(controller.selection?.userData?.playbackPositionTicks, 9000000000);
      expect(_isSelected(tester, 'e5'), isTrue);
      expect(_isSelected(tester, 'e3'), isFalse);
    },
  );

  testWidgets(
    'without history it starts on the first regular episode and skips Specials',
    (tester) async {
      late final SeriesDetailController controller;
      final client = _client(
        seasons: _seasonsWithSpecials,
        episodes: {
          'sea0': [_episode(1)],
          'sea1': [for (var i = 1; i <= 3; i++) _episode(i)],
        },
        nextUp: false,
      );
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
        client: client,
      );
      addTearDown(controller.dispose);

      expect(controller.selection?.id, 'e1');
      expect(_isSelected(tester, 'e1'), isTrue);
      expect(find.byKey(const ValueKey('rail-episode-e1')), findsOneWidget);
      // The Specials season is still a card, but its episode is not the start.
      expect(find.byKey(const ValueKey('season-sea0')), findsOneWidget);
    },
  );

  testWidgets(
    'without a next episode the shared season request supplies and retries the first selection',
    (tester) async {
      var failEpisodes = true;
      final adapter = StubHttpAdapter((request) {
        if (request.path.endsWith('/Shows/s1/Seasons')) {
          return _items(_seasonsWithSpecials);
        }
        if (request.path.endsWith('/Items/Resume')) {
          return _items([]);
        }
        if (request.path.endsWith('/Shows/NextUp')) {
          return _items([]);
        }
        if (request.path.endsWith('/Shows/s1/Episodes')) {
          if (failEpisodes) return (503, {});
          return _items([_episode(0), _episode(1), _episode(2)]);
        }
        return emptyItems();
      });
      late final SeriesDetailController controller;
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
        client: _client(adapter: adapter),
      );
      addTearDown(controller.dispose);

      List<String?> requests() => adapter.requests
          .where((request) => request.path.endsWith('/Shows/s1/Episodes'))
          .map<String?>((request) => request.queryParameters['SeasonId'])
          .toList();
      expect(requests(), ['sea1']);
      expect(controller.selection, isNull);
      expect(find.text('重试'), findsOneWidget);

      failEpisodes = false;
      await tester.tap(find.text('重试'));
      await _advance(tester);
      expect(requests(), ['sea1', 'sea1']);
      expect(controller.selection?.id, 'e1');
    },
  );

  testWidgets(
    'clicking an episode selects it and the separate detail action opens the episode',
    (tester) async {
      late final SeriesDetailController controller;
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
      );
      addTearDown(controller.dispose);

      await tester.tap(find.byKey(const ValueKey('rail-episode-e1')));
      await _advance(tester);
      expect(controller.selection?.id, 'e1');
      expect(_isSelected(tester, 'e1'), isTrue);
      expect(find.text('item e1'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('episode-details-e1')));
      await _advance(tester);
      expect(find.text('item e1'), findsOneWidget);
    },
  );

  testWidgets('the selected episode exposes a separate play action', (
    tester,
  ) async {
    late final SeriesDetailController controller;
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
    );
    addTearDown(controller.dispose);

    expect(find.byKey(const ValueKey('episode-play-e3')), findsOneWidget);
    expect(_cardDecoration(tester, 'e3').color, SealColors.glassSelected);
    final rating = find.descendant(
      of: find.byKey(const ValueKey('rail-episode-e3')),
      matching: find.text('★ 8.2'),
    );
    final score = tester.widget<Text>(rating);
    final spans = (score.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.first.text, '★');
    expect(spans.first.style?.color, SealColors.ratingStar);
    expect(spans.last.text, ' 8.2');
    expect(spans.last.style?.color ?? score.style?.color, SealColors.textPrimary);
    final info = find.byKey(const ValueKey('episode-details-e3'));
    expect(tester.getRect(rating).overlaps(tester.getRect(info)), isFalse);
    await tester.tap(find.byKey(const ValueKey('rail-episode-e1')));
    await _advance(tester);
    expect(find.byKey(const ValueKey('episode-play-e1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('episode-play-e1')));
    await _advance(tester);
    expect(find.text('play e1 0'), findsOneWidget);
  });

  testWidgets('an offscreen selected episode is scrolled into view', (
    tester,
  ) async {
    late final SeriesDetailController controller;
    final client = _client(resume: [_resumeItem(11, 1000000000)]);
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
      client: client,
    );
    addTearDown(controller.dispose);

    expect(controller.selection?.id, 'e11');
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(SectionRail),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scrollable.position.pixels, greaterThan(0));
  });

  testWidgets(
    'an async episode update keeps the header selection a member of the list',
    (tester) async {
      late final SeriesDetailController controller;
      final gate = Completer<void>();
      final client = stubClient(
        StubHttpAdapter((request) {
          final path = request.path;
          if (path.endsWith('/Shows/s1/Seasons')) return _items(_seasons);
          if (path.endsWith('/Items/Resume')) {
            return _items([_resumeItem(5, 9000000000)]);
          }
          if (path.endsWith('/Shows/s1/Episodes')) {
            return gate.future.then(
              (_) => _items([_episode(1), _episode(2), _episode(4)]),
            );
          }
          if (path.endsWith('/Shows/NextUp')) return _items([_episode(3)]);
          return emptyItems();
        }),
      );
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
        client: client,
        settle: false,
      );
      addTearDown(controller.dispose);

      expect(controller.selection?.id, 'e5');
      gate.complete();
      await tester.pump();
      await _advance(tester);

      // Episode 5 vanished from the refresh, so both the header selection and the
      // highlighted card move to the first episode together.
      expect(controller.selection?.id, 'e1');
      expect(_isSelected(tester, 'e1'), isTrue);
      expect(find.byKey(const ValueKey('rail-episode-e5')), findsNothing);
    },
  );

  testWidgets(
    'a season drills in with its episode count, and back returns to the overview',
    (tester) async {
      late final SeriesDetailController controller;
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
      );
      addTearDown(controller.dispose);

      await _openSeason(tester, 'sea1');
      expect(find.text('12 集'), findsOneWidget);
      expect(find.text('1. Episode 1'), findsOneWidget);
      expect(find.byKey(const ValueKey('jump-episode')), findsOneWidget);
      expect(
        tester
            .widget<PopScope>(
              find.byWidgetPredicate((widget) => widget is PopScope),
            )
            .canPop,
        isFalse,
      );

      await tester.tap(find.text('返回季列表'));
      await _advance(tester);
      expect(find.byKey(const ValueKey('season-sea1')), findsOneWidget);
      expect(find.text('季 (2)'), findsOneWidget);
      expect(
        tester
            .widget<PopScope>(
              find.byWidgetPredicate((widget) => widget is PopScope),
            )
            .canPop,
        isTrue,
      );
    },
  );

  testWidgets('the controller handles system back before the page can pop', (
    tester,
  ) async {
    late final SeriesDetailController controller;
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
    );
    addTearDown(controller.dispose);

    expect(controller.back(), isFalse);
    await _openSeason(tester, 'sea2');
    expect(find.text('这一季还没有剧集。'), findsOneWidget);

    // System/route back closes the season first, not the page.
    await tester.binding.handlePopRoute();
    await _advance(tester);
    expect(find.text('季 (2)'), findsOneWidget);
    expect(find.byKey(const ValueKey('series-overview')), findsOneWidget);
    expect(controller.back(), isFalse);

    await _openSeason(tester, 'sea1');
    expect(controller.back(), isTrue);
    await _advance(tester);
    expect(find.text('季 (2)'), findsOneWidget);
  });

  testWidgets('an episode without artwork falls back to the series poster', (
    tester,
  ) async {
    late final SeriesDetailController controller;
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
    );
    addTearDown(controller.dispose);

    await _openSeason(tester, 'sea1');
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is EmbyImage &&
            widget.itemId == 's1' &&
            widget.tag == 'seriestag' &&
            widget.width == 480,
        skipOffstage: false,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'jumping to an episode number scrolls to it and highlights the row',
    (tester) async {
      late final SeriesDetailController controller;
      await _pump(
        tester,
        SeriesDetail(
          series: _series,
          controller: controller = SeriesDetailController(),
        ),
      );
      addTearDown(controller.dispose);

      await _openSeason(tester, 'sea1');
      final scrollable = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scrollable.position.pixels, 0);

      await tester.tap(find.byKey(const ValueKey('jump-episode')));
      await _advance(tester);
      await tester.enterText(
        find.byKey(const ValueKey('jump-episode-input')),
        '9',
      );
      await tester.tap(find.byKey(const ValueKey('jump-episode-go')));
      await _advance(tester);

      expect(scrollable.position.pixels, greaterThan(0));
      final highlighted = tester
          .widgetList<Container>(find.byType(Container))
          .where((container) {
            final decoration = container.decoration;
            return decoration is BoxDecoration &&
                decoration.border is Border &&
                (decoration.border! as Border).top.width == 2;
          })
          .toList();
      expect(highlighted, hasLength(1));
      expect(
        (highlighted.single.decoration! as BoxDecoration).border!.top.color,
        SealColors.accent,
      );
    },
  );

  testWidgets('a missing episode number says so', (tester) async {
    late final SeriesDetailController controller;
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
    );
    addTearDown(controller.dispose);

    await _openSeason(tester, 'sea1');
    await tester.tap(find.byKey(const ValueKey('jump-episode')));
    await _advance(tester);
    final input = find.byKey(const ValueKey('jump-episode-input'));
    await tester.enterText(input, 'abc');
    await tester.tap(find.byKey(const ValueKey('jump-episode-go')));
    await _advance(tester);
    expect(find.text('请输入有效的集数。'), findsOneWidget);
    await tester.enterText(input, '99');
    await tester.tap(find.byKey(const ValueKey('jump-episode-go')));
    await _advance(tester);
    expect(find.text('找不到第 99 集。'), findsOneWidget);
  });

  testWidgets('an empty season and an empty series both say so', (
    tester,
  ) async {
    late final SeriesDetailController controller;
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
    );
    addTearDown(controller.dispose);

    await _openSeason(tester, 'sea2');
    expect(find.text('这一季还没有剧集。'), findsOneWidget);
    expect(find.byKey(const ValueKey('jump-episode')), findsNothing);
  });

  testWidgets('a series without seasons says so', (tester) async {
    late final SeriesDetailController controller;
    final client = _client(seasons: [], nextUp: false);
    await _pump(
      tester,
      SeriesDetail(
        series: _series,
        controller: controller = SeriesDetailController(),
      ),
      client: client,
    );
    addTearDown(controller.dispose);

    expect(find.text('这部剧还没有季。'), findsOneWidget);
    expect(find.byType(MediaCard), findsNothing);
  });

  testWidgets(
    'the episode siblings rail lists the same season minus the current episode, paged',
    (tester) async {
      final episode = BaseItem.fromJson(_episode(3) as Map<String, dynamic>);
      await _pump(tester, SeasonSiblingsRow(episode: episode));

      expect(find.text('本季其他剧集'), findsOneWidget);
      expect(find.text('S1:E1'), findsOneWidget);
      expect(find.text('S1:E3'), findsNothing);
      expect(find.byType(MediaCard), findsWidgets);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is MediaCard && widget.item.id == 'e3',
        ),
        findsNothing,
      );
      final row = tester.widget<MediaRow>(find.byType(MediaRow));
      expect(row.pager, isTrue);
      expect(row.pagerAlways, isTrue);
      expect(row.wide, isTrue);
    },
  );
}
