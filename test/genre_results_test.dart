// A genre destination lists the current server's movies and series of that genre.
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/library/library_page.dart';

import 'support/fake_emby.dart';

const _movie = {'Id': 'm1', 'Name': 'Heat', 'Type': 'Movie', 'ProductionYear': 1995};

Map<String, Object?> _items(List<Object?> items) => {'Items': items, 'TotalRecordCount': items.length};

void main() {
  test('listPath carries a genre, without a library flag', () {
    final uri = Uri.parse(listPath(title: 'Action', genre: 'Action'));
    expect(uri.path, '/list');
    expect(uri.queryParameters['genre'], 'Action');
    expect(uri.queryParameters['library'], isNull);
  });

  testWidgets('the genre page asks for movies and series of that genre on the server', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    final cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
    addTearDown(Hive.close);
    final adapter = StubHttpAdapter((_) => _items([_movie]));

    await tester.pumpWidget(ProviderScope(
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        embyProvider.overrideWithValue(stubClient(adapter)),
      ],
      child: FluentApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const ItemListPage(title: 'Action', genre: 'Action'),
          ),
          GoRoute(path: '/item/:id', builder: (context, state) => const ScaffoldPage()),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Action'), findsOneWidget);
    expect(find.text('Heat'), findsOneWidget);

    final itemsRequest = adapter.requests.singleWhere((request) => request.path.endsWith('/Items'));
    expect(itemsRequest.queryParameters['Genres'], 'Action');
    expect(itemsRequest.queryParameters['IncludeItemTypes'], 'Movie,Series');
    expect(itemsRequest.queryParameters['Recursive'], 'true');
    expect(itemsRequest.queryParameters.containsKey('ParentId'), isFalse);
  });
}
