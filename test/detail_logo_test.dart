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
                  content: SingleChildScrollView(
                    child: DetailPage(itemId: 'e1', seed: _episode),
                  ),
                ),
              ),
              GoRoute(
                path: '/item/:id',
                builder: (context, state) => const ScaffoldPage(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    final logo = tester.widget<EmbyImage>(
      find.byWidgetPredicate(
        (widget) => widget is EmbyImage && widget.type == 'Logo',
      ),
    );
    expect(logo.itemId, 'show-1');
    expect(find.text('The Episode'), findsOneWidget);
    expect(tester.getTopLeft(find.textContaining('S1:E2  ·  2020')).dx, greaterThan(tester.getTopLeft(find.text('The Episode')).dx));
    expect(logo.tag, 'parent-logo-tag');
    expect(
      find.textContaining('S1:E2  ·  2020'),
      findsOneWidget,
    );
  });
}
