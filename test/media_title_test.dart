import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/core/widgets/media_title.dart';

import 'package:sealplayer2/core/storage/library_prefs.dart';

import 'support/fake_emby.dart';

const _server = Server(
  id: 's1:user-1',
  name: 'Home',
  username: 'me',
  userId: 'user-1',
  routes: [ServerRoute(name: '', url: 'http://example.test')],
);

Widget _app(Widget child, {EmbyClient? client, bool noClient = false}) =>
    ProviderScope(
      overrides: [
        prefImageQuality.provider.overrideWithBuild((_, _) => prefImageQuality.fallback),
        embyProvider.overrideWithValue(
          noClient
              ? null
              : client ?? stubClient(StubHttpAdapter((_) => emptyItems())),
        ),
        currentServerProvider.overrideWithValue(_server),
      ],
      child: FluentApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: ScaffoldPage(content: SingleChildScrollView(child: child)),
      ),
    );

Future<void> _pumpTitle(
  WidgetTester tester,
  BaseItem item, {
  List<String> meta = const ['2008', 'PG-13'],
  EmbyClient? client,
  bool noClient = false,
}) async {
  tester.view.physicalSize = const Size(900, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      MediaTitle(item: item, meta: meta),
      client: client,
      noClient: noClient,
    ),
  );
  await tester.pump();
}

BaseItem _movie({Map<String, String> tags = const {'Logo': 'logo-tag'}}) =>
    BaseItem(
      id: 'm1',
      name: 'Original',
      type: 'Movie',
      productionYear: 2008,
      imageTags: tags,
    );

void main() {
  testWidgets(
    'shows the logo, keeps the title before the metadata, and names the image',
    (tester) async {
      await _pumpTitle(tester, _movie());

      final logo = tester.widget<EmbyImage>(find.byType(EmbyImage));
      expect(logo.itemId, 'm1');
      expect(logo.tag, 'logo-tag');
      expect(logo.type, 'Logo');
      expect(logo.fit, BoxFit.contain);

      final boxes = tester.widgetList<ConstrainedBox>(
        find.ancestor(
          of: find.byType(EmbyImage),
          matching: find.byType(ConstrainedBox),
        ),
      );
      expect(boxes.map((box) => box.constraints.maxHeight), contains(72));
      expect(boxes.map((box) => box.constraints.maxWidth), contains(360));

      expect(find.text('Original  ·  2008  ·  PG-13'), findsOneWidget);
      final semantics = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == 'Original',
        ),
      );
      expect(semantics.properties.image, isTrue);
    },
  );

  testWidgets('falls back to one text heading when the logo fails', (
    tester,
  ) async {
    // No client makes the image fail immediately, without waiting on the network.
    await _pumpTitle(tester, _movie(), noClient: true);
    await tester.pump();

    expect(find.byType(EmbyImage), findsNothing);
    expect(find.text('Original'), findsOneWidget);
    expect(find.text('2008  ·  PG-13'), findsOneWidget);
    expect(find.text('Original  ·  2008  ·  PG-13'), findsNothing);
  });

  testWidgets('a failure from the previous item does not hide the next logo', (
    tester,
  ) async {
    await _pumpTitle(tester, _movie(), noClient: true);
    await tester.pump();
    expect(find.byType(EmbyImage), findsNothing);

    final next = BaseItem(
      id: 'm2',
      name: 'Next',
      type: 'Movie',
      productionYear: 2009,
      imageTags: const {'Logo': 'next-logo'},
    );
    await tester.pumpWidget(_app(MediaTitle(item: next, meta: const ['2009'])));
    await tester.pump();

    final logo = tester.widget<EmbyImage>(find.byType(EmbyImage));
    expect(logo.itemId, 'm2');
    expect(logo.tag, 'next-logo');
    expect(find.text('Next  ·  2009'), findsOneWidget);
  });

  testWidgets(
    'renders a plain heading without repeating the title when there is no logo',
    (tester) async {
      await _pumpTitle(tester, _movie(tags: const {}));

      expect(find.byType(EmbyImage), findsNothing);
      expect(find.text('Original'), findsOneWidget);
      expect(find.text('2008  ·  PG-13'), findsOneWidget);
    },
  );

  testWidgets('an episode uses the inherited parent logo', (tester) async {
    final episode = BaseItem.fromJson({
      'Id': 'e1',
      'Name': 'Episode',
      'Type': 'Episode',
      'SeriesId': 'show-1',
      'ParentLogoItemId': 'show-1',
      'ParentLogoImageTag': 'parent-logo-tag',
    });
    await _pumpTitle(tester, episode);

    final logo = tester.widget<EmbyImage>(find.byType(EmbyImage));
    expect(logo.itemId, 'show-1');
    expect(logo.tag, 'parent-logo-tag');
    expect(logo.type, 'Logo');
  });

  testWidgets('an episode without a parent id falls back to its series id', (
    tester,
  ) async {
    final episode = BaseItem.fromJson({
      'Id': 'e1',
      'Name': 'Episode',
      'Type': 'Episode',
      'SeriesId': 'show-1',
      'ParentLogoImageTag': 'parent-logo-tag',
    });
    await _pumpTitle(tester, episode);

    expect(tester.widget<EmbyImage>(find.byType(EmbyImage)).itemId, 'show-1');
  });

  testWidgets('an own logo wins over an inherited one', (tester) async {
    final episode = BaseItem.fromJson({
      'Id': 'e1',
      'Name': 'Episode',
      'Type': 'Episode',
      'SeriesId': 'show-1',
      'ImageTags': {'Logo': 'own-logo'},
      'ParentLogoItemId': 'show-1',
      'ParentLogoImageTag': 'parent-logo-tag',
    });
    await _pumpTitle(tester, episode);

    final logo = tester.widget<EmbyImage>(find.byType(EmbyImage));
    expect(logo.itemId, 'e1');
    expect(logo.tag, 'own-logo');
  });

  test('parent logo ids and tags survive a cache round trip', () {
    final episode = BaseItem.fromJson({
      'Id': 'e1',
      'Name': 'Episode',
      'Type': 'Episode',
      'ParentLogoItemId': 'show-1',
      'ParentLogoImageTag': 'parent-logo-tag',
    });
    final copy = BaseItem.fromJson(episode.toJson());

    expect(copy.parentLogoItemId, 'show-1');
    expect(copy.parentLogoImageTag, 'parent-logo-tag');
    expect(copy.logo, (itemId: 'show-1', tag: 'parent-logo-tag'));
  });

  test(
    'item queries request parent logo fields and ask for logo image types',
    () async {
      final adapter = StubHttpAdapter((request) {
        if (request.path.endsWith('/Items/m1')) {
          return {'Id': 'm1', 'Name': 'Movie', 'Type': 'Movie'};
        }
        return emptyItems();
      });
      final client = stubClient(adapter);

      await client.getItem('m1');
      await client.getItems();
      await client.getResumeItems();
      await client.getLatestItems();

      for (final request in adapter.requests) {
        expect(request.queryParameters['Fields'], contains('ParentLogoItemId'));
        expect(
          request.queryParameters['Fields'],
          contains('ParentLogoImageTag'),
        );
        expect(request.queryParameters['EnableImageTypes'], contains('Logo'));
      }
    },
  );
}
