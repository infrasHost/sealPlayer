import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/features/detail/detail_page.dart';

import 'support/fake_emby.dart';

void main() {
  testWidgets(
    'series Play follows the selected episode and its own resume position',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1300, 1000);
      addTearDown(tester.view.reset);
      final box = await Hive.openBox<Object?>(
        'series-page',
        bytes: Uint8List(0),
      );
      addTearDown(Hive.close);
      const series = {'Id': 'show', 'Name': 'Test show', 'Type': 'Series'};
      const resumeTicks = 1250000000;
      final seasons = [
        for (var s = 1; s <= 2; s++)
          {
            'Id': 's$s',
            'Name': 'Season $s',
            'IndexNumber': s,
            'Type': 'Season',
            'SeriesId': 'show',
          },
      ];
      final episodes = [
        for (var s = 1; s <= 2; s++)
          for (var e = 1; e <= 4; e++)
            {
              'Id': 's${s}e$e',
              'Name': 'Episode $s-$e',
              'SeriesId': 'show',
              'SeasonId': 's$s',
              'Type': 'Episode',
              'ParentIndexNumber': s,
              'IndexNumber': e,
              'RunTimeTicks': 18000000000,
              'UserData': {
                'PlaybackPositionTicks': s == 2 && e == 2 ? resumeTicks : 0,
                if (s == 2 && e == 2) 'LastPlayedDate': '2025-09-21T16:30:00Z',
              },
            },
      ];
      Map<String, Object?> page(Iterable<Object?> rows) => {
        'Items': rows.toList(),
        'TotalRecordCount': rows.length,
      };
      final client = stubClient(
        StubHttpAdapter((r) {
          if (r.path.endsWith('/Items/show')) return series;
          if (r.path.endsWith('/Shows/show/Seasons')) return page(seasons);
          if (r.path.endsWith('/Shows/NextUp')) return page([episodes[6]]);
          if (r.path.endsWith('/Resume')) return page([episodes[5]]);
          if (r.path.endsWith('/Shows/show/Episodes')) {
            final seasonId = r.queryParameters['SeasonId'];
            return page(
              episodes.where(
                (episode) =>
                    seasonId == null || episode['SeasonId'] == seasonId,
              ),
            );
          }
          if (r.queryParameters['Filters'] == 'IsResumable') {
            return page([episodes[5]]);
          }
          return emptyItems();
        }),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) =>
                const ScaffoldPage(content: DetailPage(itemId: 'show')),
          ),
          GoRoute(
            path: '/item/:id',
            builder: (context, state) =>
                Text('details ${state.pathParameters['id']}'),
          ),
          GoRoute(
            path: '/play/:id',
            builder: (context, state) => Text(
              'playing ${state.pathParameters['id']} at ${state.uri.queryParameters['start']}',
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          retry: (count, error) => null,
          overrides: [
            embyProvider.overrideWithValue(client),
            stateBoxProvider.overrideWithValue(box),
            cacheBoxProvider.overrideWithValue(box),
          ],
          child: FluentApp.router(
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final play = find.byKey(const ValueKey('series-play'));
      expect(find.text('播放： S2:E2 Episode 2-2'), findsOneWidget);
      final details = find.text('当集详情');
      for (final icon in [FluentIcons.heart, FluentIcons.circle_ring]) {
        expect(
          tester.getCenter(find.byIcon(icon)).dy,
          closeTo(tester.getCenter(details).dy, 1),
        );
      }
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.text('playing s2e2 at $resumeTicks'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      final other = find.textContaining('Episode 2-3').first;
      await tester.ensureVisible(other);
      await tester.tap(other);
      await tester.pumpAndSettle();
      expect(find.text('播放： S2:E3 Episode 2-3'), findsOneWidget);
      final season = find.byKey(const ValueKey('season-s2'));
      await tester.ensureVisible(season);
      await tester.pumpAndSettle();
      final viewport = find.byKey(const PageStorageKey('detail-show'));
      final bar = find.byType(MediaDetailBar);
      final scroll = Scrollable.of(tester.element(season)).position;
      final offset = scroll.pixels;
      final origin = tester.getTopLeft(viewport);
      final barRect = tester.getRect(bar);
      expect(offset, greaterThan(0));
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      for (final reduced in [false, true]) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: reduced);
        await tester.pump();
        await tester.tap(season);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final incoming = tester.getTopLeft(viewport).dx - origin.dx;
        expect(incoming, reduced ? isZero : isPositive);
        expect(tester.getRect(bar), barRect);
        expect(scroll.pixels, 0);
        if (reduced) {
          await tester.tap(find.byType(BackButton));
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final returning = tester.getTopLeft(viewport).dx - origin.dx;
        expect(returning, reduced ? isZero : isNegative);
        expect(tester.getRect(bar), barRect);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(viewport), origin);
        expect(scroll.pixels, offset);
        expect(find.text('播放： S2:E3 Episode 2-3'), findsOneWidget);
      }
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.ensureVisible(details);
      await tester.pumpAndSettle();
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(find.text('details s2e3'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(play);
      await tester.tap(play);
      await tester.pumpAndSettle();
      expect(find.text('playing s2e3 at 0'), findsOneWidget);
    },
  );
}
