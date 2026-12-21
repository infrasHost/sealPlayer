import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/features/detail/detail_sections.dart';

import 'support/fake_emby.dart';

Widget _app(Widget child, {EmbyClient? client}) => ProviderScope(
  overrides: [
    embyProvider.overrideWithValue(
      client ?? stubClient(StubHttpAdapter((_) => emptyItems())),
    ),
  ],
  child: FluentApp.router(
    locale: const Locale('zh'),
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      FluentLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) =>
              ScaffoldPage(content: SingleChildScrollView(child: child)),
        ),
        GoRoute(
          path: '/item/:id',
          builder: (context, state) => const ScaffoldPage(),
        ),
        GoRoute(
          path: '/list',
          builder: (context, state) => const ScaffoldPage(),
        ),
        GoRoute(
          path: '/play/:id',
          builder: (context, state) => const ScaffoldPage(),
        ),
      ],
    ),
  ),
);

BaseItem _item({
  List<ChapterInfo> chapters = const [],
  List<Person> people = const [],
  UserItemData? userData,
}) => BaseItem(
  id: 'm1',
  name: 'Movie',
  type: 'Movie',
  chapters: chapters,
  people: people,
  userData: userData,
);

void main() {
  test('maskUrl keeps the origin only', () {
    expect(
      maskUrl(
        'https://user:secret@example.test:8096/Videos/1/stream.mp4?api_key=SECRET&MediaSourceId=x#t',
      ),
      'https://example.test:8096/••••••••',
    );
    expect(maskUrl('https://example.test'), 'https://example.test');
    expect(maskUrl('file:///C:/movie.mkv'), '••••••••••••');
    expect(maskUrl('not a url'), '••••••••••••');
  });

  test('only http(s) external links are safe', () {
    expect(isSafeExternalUrl('https://imdb.com/title/tt1'), isTrue);
    expect(isSafeExternalUrl('http://example.test'), isTrue);
    expect(isSafeExternalUrl('javascript:alert(1)'), isFalse);
    expect(isSafeExternalUrl('file:///C:/x'), isFalse);
    expect(isSafeExternalUrl('/relative'), isFalse);
  });

  testWidgets('remove button hides the item and reports it', (tester) async {
    final adapter = StubHttpAdapter((_) => emptyItems());
    var removed = false;
    await tester.pumpWidget(
      _app(
        RemoveFromContinueWatchingButton(
          item: _item(
            userData: const UserItemData(playbackPositionTicks: 50000000),
          ),
          onRemoved: () => removed = true,
        ),
        client: stubClient(adapter),
      ),
    );
    await tester.tap(find.text('从继续观看中移除'));
    await tester.pumpAndSettle();
    final request = adapter.requests.single;
    expect(request.path, contains('/Items/m1/HideFromResume'));
    expect(request.queryParameters['Hide'], 'true');
    expect(removed, isTrue);
    expect(find.text('已从继续观看中移除'), findsOneWidget);
  });

  testWidgets(
    'direct-link dialog masks, reveals, copies the full URL and closes',
    (tester) async {
      const url =
          'https://user:secret@example.test:8096/Videos/1/stream.mp4?api_key=SECRET&MediaSourceId=x';
      final copied = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copied.add(call.arguments['text'] as String);
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(_app(const DirectLinkButton(url: url)));
      await tester.tap(find.byType(IconButton));
      await tester.pumpAndSettle();

      String field() =>
          tester.widget<TextBox>(find.byType(TextBox)).controller!.text;
      expect(find.text('播放直链'), findsOneWidget);
      expect(field(), 'https://example.test:8096/••••••••');
      expect(field(), isNot(contains('SECRET')));
      expect(field(), isNot(contains('secret')));

      await tester.tap(find.text('显示'));
      await tester.pumpAndSettle();
      expect(field(), url);

      await tester.tap(find.byTooltip('复制'));
      await tester.pumpAndSettle();
      expect(copied, [url]);

      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      expect(find.byType(TextBox), findsNothing);
    },
  );

  testWidgets('large text fits narrow resume, chapter and person cards', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(520, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            SizedBox(
              width: 236,
              child: RemoveFromContinueWatchingButton(item: _item()),
            ),
            ChaptersSection(
              item: _item(
                chapters: [
                  const ChapterInfo(
                    startPositionTicks: 0,
                    name:
                        'An unusually long chapter title that needs two lines',
                  ),
                ],
              ),
            ),
            const PeopleSection(
              people: [
                Person(
                  id: 'p',
                  name: 'Actor',
                  role: 'Captain of the ship',
                  type: 'Actor',
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('chapter click reports its start ticks', (tester) async {
    int? started;
    await tester.pumpWidget(
      _app(
        ChaptersSection(
          item: _item(
            chapters: [
              const ChapterInfo(startPositionTicks: 750000000, name: 'Opening'),
              const ChapterInfo(startPositionTicks: 6000000000, name: 'Ending'),
            ],
          ),
          onStart: (ticks) => started = ticks,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Opening'), findsOneWidget);
    await tester.tap(find.text('Opening'));
    await tester.pumpAndSettle();
    expect(started, 750000000);
  });

  testWidgets('person click navigates by callback and shows the role', (
    tester,
  ) async {
    Person? tapped;
    await tester.pumpWidget(
      _app(
        PeopleSection(
          people: const [
            Person(id: 'p1', name: 'Ada', role: 'Captain', type: 'Actor'),
          ],
          onPersonTap: (person) => tapped = person,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Captain'), findsOneWidget);
    await tester.tap(find.text('Ada'));
    await tester.pumpAndSettle();
    expect(tapped?.id, 'p1');
  });

  testWidgets('studios render as names', (tester) async {
    await tester.pumpWidget(
      _app(const StudiosSection(studios: ['Acme', 'Globex'])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Acme'), findsOneWidget);
    expect(find.text('Globex'), findsOneWidget);
  });

  testWidgets('external links render only http(s) and call back', (
    tester,
  ) async {
    final opened = <String>[];
    await tester.pumpWidget(
      _app(
        ExternalLinksSection(
          links: const [
            ExternalUrl(name: 'IMDb', url: 'https://imdb.com/title/tt1'),
            ExternalUrl(name: 'Bad', url: 'javascript:alert(1)'),
          ],
          onOpen: (url) async => opened.add(url),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('IMDb'), findsOneWidget);
    expect(find.text('Bad'), findsNothing);
    await tester.tap(find.text('IMDb'));
    await tester.pumpAndSettle();
    expect(opened, ['https://imdb.com/title/tt1']);
  });
}
