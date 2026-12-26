import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/features/detail/detail_page.dart';

import 'support/fake_emby.dart';

const _server = Server(
  id: 's1:user-1',
  name: 'Home',
  username: 'me',
  userId: 'user-1',
  routes: [ServerRoute(name: '', url: 'http://example.test')],
);

final _preview = '${'剧' * 149}🎬';
final _episode = BaseItem.fromJson({
  'Id': 'e1',
  'Name': 'The Episode',
  'Type': 'Episode',
  'SeriesId': 'show-1',
  'SeriesName': 'Show',
  'SeasonId': 'sea1',
  'ParentIndexNumber': 1,
  'IndexNumber': 2,
  'ProductionYear': 2020,
  'CommunityRating': 8.2,
  'Taglines': ['Series tagline'],
  'Overview': '$_preview后续剧情',
  'RunTimeTicks': 25200000000,
  'ParentLogoItemId': 'show-1',
  'ParentLogoImageTag': 'parent-logo-tag',
});

EmbyClient _client() => stubClient(
  StubHttpAdapter((request) {
    final path = request.path;
    if (path.endsWith('/Items/e1/PlaybackInfo')) {
      return {'MediaSources': <Object?>[]};
    }
    if (path.endsWith('/Items/e1/Similar')) return emptyItems();
    if (path.endsWith('/Shows/show-1/Episodes')) return emptyItems();
    if (path.endsWith('/Shows/NextUp')) return emptyItems();
    if (path.endsWith('/Items/e1')) return _episode.toJson();
    return emptyItems();
  }),
);

void main() {
  late Box<Object?> state;

  setUp(
    () async =>
        state = await Hive.openBox<Object?>('state', bytes: Uint8List(0)),
  );
  tearDown(Hive.close);

  testWidgets('the episode heading uses the series logo and keeps the title', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          embyProvider.overrideWithValue(_client()),
          currentServerProvider.overrideWithValue(_server),
        ],
        child: FluentApp.router(
          locale: const Locale('en'),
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
                  padding: const EdgeInsets.only(
                    top: kPageDefaultVerticalPadding,
                  ),
                  content: DetailPage(itemId: 'e1', seed: _episode),
                ),
              ),
              GoRoute(
                path: '/item/:id',
                builder: (context, state) => Text('item ${state.pathParameters['id']}'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    final artwork = find.byWidgetPredicate(
      (widget) => widget is EmbyImage && widget.type == 'Logo',
    );
    final logo = tester.widget<EmbyImage>(artwork);
    expect(logo.itemId, 'show-1');
    expect(find.text('The Episode'), findsOneWidget);
    final meta = tester.widget<Text>(find.textContaining('★ 8.2')).textSpan!;
    final star = meta.getSpanForPosition(
      TextPosition(offset: meta.toPlainText().indexOf('★')),
    );
    expect(star?.style?.color, SealColors.ratingStar);
    expect(tester.getTopLeft(find.textContaining('S1:E2  ·  2020')).dx, greaterThan(tester.getTopLeft(find.text('The Episode')).dx));
    expect(logo.tag, 'parent-logo-tag');
    final back = find.text('Back to series home');
    expect(tester.getBottomLeft(back).dy, lessThan(tester.getTopLeft(artwork).dy));
    expect(tester.getSize(artwork).width, closeTo(336, 1));
    expect(tester.getBottomLeft(find.text('The Episode')).dy, lessThan(tester.getTopLeft(find.text('Series tagline')).dy));
    double? fontSize(String text) => tester.widget<RichText>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    ).text.style?.fontSize;
    expect(fontSize('The Episode'), fontSize('Series tagline'));
    expect(find.text('$_preview…'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text(_episode.overview!), findsOneWidget);
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('$_preview…'), findsOneWidget);
    expect(
      find.textContaining('S1:E2  ·  2020'),
      findsOneWidget,
    );
    tester.view.physicalSize = const Size(380, 900);
    await tester.pumpAndSettle();
    expect(tester.getSize(artwork).width, closeTo(380 - 2 * pageInset, 1));
    tester.widget<EmbyImage>(artwork).onError!();
    tester.binding.scheduleFrame();
    await tester.pumpAndSettle();
    expect(artwork, findsNothing);
    final titles = find.text('The Episode');
    expect(titles, findsNWidgets(2));
    final heading = FluentTheme.of(tester.element(titles.first)).typography.titleLarge;
    expect(tester.widget<Text>(titles.first).style?.fontSize, heading?.fontSize);
    expect(tester.getBottomLeft(titles.first).dy, lessThan(tester.getTopLeft(titles.last).dy));
    expect(tester.getSize(titles.last).height, tester.getSize(find.text('Series tagline')).height);
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('item show-1'), findsOneWidget);
  });
}
