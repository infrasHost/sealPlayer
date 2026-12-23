import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/emby/emby_client.dart';
import 'package:sealplayer2/core/emby/models/enums.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/account_scope.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/widgets/media.dart'
    show SectionTitle, MediaCard;
import 'package:sealplayer2/features/detail/detail_page.dart';
import 'package:sealplayer2/features/detail/detail_playback.dart';
import 'package:sealplayer2/features/search/search_page.dart';
import 'package:sealplayer2/features/servers/server_dialog.dart';
import 'package:sealplayer2/features/servers/server_picker.dart';
import 'package:sealplayer2/player/playback_reporter.dart';
import 'package:sealplayer2/player/playback_session.dart';
import 'package:sealplayer2/player/ui/player_page.dart';
import 'support/fake_emby.dart';

class _SignInServers extends ServersNotifier {
  @override
  Future<void> reauthenticate(Server server, String password) async {
    if (password != 'correct') {
      throw EmbyApiException('Denied', statusCode: 403);
    }
    await ref.read(tokensProvider.notifier).put(server.id, 'recovered');
  }
}

void main() {
  late ProviderContainer root;
  late Map<String, StubHttpAdapter> adapters;
  late Box<Object?> cache;
  final delayed = Completer<Object?>();
  var offline = false;
  Map<String, Object?> page(List<Object?> items) => {
    'Items': items,
    'TotalRecordCount': items.length,
  };
  setUp(() async {
    final state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
    final servers = [
      for (final id in ['a', 'b'])
        Server(
          id: id,
          name: 'Shared',
          username: id,
          userId: id,
          routes: const [
            ServerRoute(name: 'primary', url: 'http://host.test'),
            ServerRoute(name: 'alternate', url: 'http://alt.test'),
          ],
        ),
    ];
    await state.putAll({
      'locale': 'en',
      'servers': jsonEncode(servers.map((s) => s.toJson()).toList()),
      'currentServer': 'a',
    });
    offline = false;
    adapters = {
      for (final id in ['a', 'b'])
        id: StubHttpAdapter((r) {
          final term = r.queryParameters['SearchTerm'];
          final movie = {'Id': 'same', 'Name': '$id result', 'Type': 'Movie'};
          if (r.path.endsWith('/Views')) {
            return offline && id == 'b'
                ? (503, {})
                : page([
                    {
                      'Id': 'lib',
                      'Name': 'Movies',
                      'CollectionType': 'movies',
                      'Type': 'CollectionFolder',
                    },
                  ]);
          }
          if (term == 'slow' && id == 'b') return delayed.future;
          if (term != null &&
              r.queryParameters['IncludeItemTypes'] != 'Person') {
            return page([movie]);
          }
          if (r.path.endsWith('/Items/same')) {
            return {...movie, 'Overview': 'source $id'};
          }
          if (r.path.endsWith('/Latest')) return [];
          return emptyItems();
        }),
    };
    root = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        serversProvider.overrideWith(_SignInServers.new),
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        supportDirProvider.overrideWithValue('build'),
        deviceIdProvider.overrideWithValue('fixture'),
        accountClientProvider.overrideWith((ref, id) {
          final server = ref.watch(savedAccountProvider(id));
          return server == null
              ? null
              : stubClient(
                  adapters['$id:${server.route}'] ?? adapters[id]!,
                  server: server.url,
                  userId: id,
                  token:
                      ref.watch(tokensProvider.select((all) => all[id])) ??
                      'fixture-$id',
                );
        }),
      ],
    );
  });
  tearDown(() async {
    root.dispose();
    await Hive.close();
  });
  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(1400, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      UncontrolledProviderScope(container: root, child: const SealApp()),
    );
    await t.pumpAndSettle();
  }

  testWidgets('library and favorites scroll behind both floating bars', (
    tester,
  ) async {
    adapters['a'] = StubHttpAdapter((request) {
      if (request.path.endsWith('/Latest')) return [];
      if (request.path.endsWith('/Items')) {
        return page([
          for (final kind in ['Movie', 'Series', 'BoxSet'])
            {'Id': kind, 'Type': kind, 'Name': 'Pinned $kind'},
        ]);
      }
      return emptyItems();
    });
    await pump(tester);
    final router = root.read(routerProvider);
    for (final width in [360.0, 500.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 540);
      final top = width < 500 ? 114.0 : 66.0;
      final inset = width < 500 ? 16.0 : 24.0;
      for (final path in ['/library', '/favorites']) {
        router.go(path);
        await tester.pumpAndSettle();
        final list = find.byKey(
          PageStorageKey(
            path == '/library' ? 'libraryAccounts' : 'searchResults',
          ),
        );
        expect(tester.getRect(list), Rect.fromLTWH(0, 0, width, 540));
        expect(
          tester.widget<ListView>(list).padding,
          EdgeInsets.only(top: top, bottom: 108),
        );
        final title = find
            .descendant(of: list, matching: find.byType(SectionTitle))
            .first;
        expect(tester.getTopLeft(title).dy, top);
        final text = find
            .descendant(of: title, matching: find.byType(Text))
            .first;
        expect(tester.getTopLeft(text).dx, inset);
        if (path == '/favorites') {
          expect(tester.getTopLeft(find.byType(MediaCard).first).dx, inset);
          final scroll = tester.state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          );
          scroll.position.jumpTo(70);
          await tester.pump();
          expect(tester.getTopLeft(text).dy, lessThan(top));
          scroll.position.jumpTo(0);
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('switching accounts drops old favorites on the first frame', (
    tester,
  ) async {
    final pending = Completer<Object?>();
    adapters['a'] = StubHttpAdapter(
      (request) => request.path.endsWith('/Items')
          ? page([
              {'Id': 'fav', 'Type': 'Movie', 'Name': 'Only on A'},
            ])
          : request.path.endsWith('/Latest')
          ? []
          : emptyItems(),
    );
    adapters['b'] = StubHttpAdapter((_) => pending.future);
    await pump(tester);
    await tester.tap(find.text('Favorites').last);
    await tester.pumpAndSettle();
    expect(find.text('Only on A'), findsOneWidget);
    final picker = tester.widget<ServerPicker>(find.byType(ServerPicker));
    picker.onSelect(root.read(savedAccountProvider('b'))!);
    await tester.pump();
    expect(root.read(currentServerProvider)?.id, 'b');
    expect(find.text('Only on A'), findsNothing);
    pending.complete(emptyItems());
    await tester.pumpAndSettle();
  });

  for (final change in ['hide', 'replace', 'remove']) {
    testWidgets('$change does not forward search text to the next account', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      await pump(tester);
      final field = find.byKey(const Key('browseSearch'));
      await tester.enterText(field, 'first');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.text('a result'), findsOneWidget);
      await tester.enterText(field, 'pending');
      final store = root.read(serversProvider.notifier);
      switch (change) {
        case 'hide':
          store.put(
            root.read(currentServerProvider)!.copyWith(isPrivate: true),
          );
        case 'replace':
          final replacement = root.read(savedAccountProvider('b'))!;
          await root
              .read(stateBoxProvider)
              .put('servers', jsonEncode([replacement.toJson()]));
          root.invalidate(serversProvider);
        case 'remove':
          await store.remove('a');
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(root.read(currentServerProvider)?.id, 'b');
      expect(root.read(searchTermProvider), isEmpty);
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
      expect(find.byKey(const Key('serverPicker')), findsOneWidget);
      expect(
        adapters['b']!.requests.any(
          (request) => request.queryParameters.containsKey('SearchTerm'),
        ),
        isFalse,
      );
      await tester.enterText(field, 'fresh');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(find.text('b result'), findsOneWidget);
    });
  }

  testWidgets('hidden accounts can be shown from home, library and favorites', (
    tester,
  ) async {
    final store = root.read(serversProvider.notifier);
    for (final server in root.read(serversProvider)) {
      store.put(server.copyWith(isPrivate: true));
    }
    await pump(tester);
    expect(root.read(currentServerProvider), isNull);
    expect(adapters.values.expand((adapter) => adapter.requests), isEmpty);
    for (final path in ['/home', '/library', '/favorites']) {
      root.read(routerProvider).go(path);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('revealPrivateServers')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('revealPrivateServers')));
    await tester.pumpAndSettle();
    expect(root.read(visibleServersProvider), hasLength(2));
    expect(find.byKey(const Key('revealPrivateServers')), findsNothing);
  });

  testWidgets(
    'a covered search drops its scope and term when its account hides',
    (tester) async {
      await pump(tester);
      final field = find.byKey(const Key('browseSearch'));
      await tester.tap(find.byKey(const Key('searchScope')));
      await tester.enterText(field, 'both');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      await tester.tap(find.text('b result'));
      await tester.pumpAndSettle();
      expect(find.text('source b'), findsOneWidget);
      final account = root.read(currentServerProvider)!;
      adapters['b']!.requests.clear();
      root
          .read(serversProvider.notifier)
          .put(account.copyWith(isPrivate: true));
      await tester.pumpAndSettle();
      expect(find.text('source b'), findsOneWidget);
      root.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
      expect(root.read(searchAllProvider), isFalse);
      expect(
        adapters['b']!.requests.any(
          (request) => request.queryParameters.containsKey('SearchTerm'),
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'manual server switch cancels a pending search before navigation',
    (tester) async {
      await pump(tester);
      final field = find.byKey(const Key('browseSearch'));
      await tester.enterText(field, 'pending');
      final picker = tester.widget<ServerPicker>(find.byType(ServerPicker));
      picker.onSelect(root.read(savedAccountProvider('b'))!);
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      expect(root.read(currentServerProvider)?.id, 'b');
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
      expect(find.byType(SearchPage), findsNothing);
      expect(
        adapters.values
            .expand((adapter) => adapter.requests)
            .any(
              (request) => request.queryParameters.containsKey('SearchTerm'),
            ),
        isFalse,
      );
    },
  );

  testWidgets(
    'only explicit all-search queries B; stale replies lose; details and favorite stay on B',
    (t) async {
      await pump(t);
      final field = find.byKey(const Key('browseSearch'));
      await t.enterText(field, 'slow');
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      expect(adapters['b']!.requests, isEmpty);
      final toggle = find.byKey(const Key('searchScope'));
      String? scopeHint() => t
          .widget<Tooltip>(
            find.ancestor(of: toggle, matching: find.byType(Tooltip)).first,
          )
          .message;
      expect(
        scopeHint(),
        'Searching this server. Click to search all servers.',
      );
      await t.tap(toggle);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('a')),
          matching: find.text('a result'),
        ),
        findsOneWidget,
      );
      expect(
        adapters['b']!.requests.where(
          (r) => r.queryParameters['SearchTerm'] == 'slow',
        ),
        isNotEmpty,
      );
      expect(find.byKey(const Key('searchLoading')), findsOneWidget);
      await t.enterText(field, 'next');
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('searchLoading')), findsNothing);
      delayed.complete(
        page([
          {'Id': 'old', 'Name': 'stale B', 'Type': 'Movie'},
        ]),
      );
      await t.pumpAndSettle();
      expect(find.text('stale B'), findsNothing);
      await t.tap(find.text('b result'));
      await t.pumpAndSettle();
      expect(find.text('source b'), findsOneWidget);
      expect(find.text('Shared · b'), findsNothing);
      await t.tap(find.byIcon(FluentIcons.heart).last);
      await t.pumpAndSettle();
      expect(
        adapters['b']!.requests.any(
          (r) => r.path.contains('/Users/b/FavoriteItems/same'),
        ),
        isTrue,
      );
      expect(
        adapters['a']!.requests.any(
          (r) => r.path.endsWith('/FavoriteItems/same'),
        ),
        isFalse,
      );
      root.read(routerProvider).pop();
      await t.pumpAndSettle();
      expect(t.widget<TextBox>(field).controller!.text, 'next');
      expect(root.read(searchAllProvider), isTrue);
      expect(
        scopeHint(),
        'Searching all servers. Click to search this server.',
      );
      await t.tap(toggle);
      await t.pumpAndSettle();
      expect(root.read(searchAllProvider), isFalse);
      expect(t.widget<TextBox>(field).controller!.text, 'next');
      expect(find.text('b result'), findsNothing);
      expect(find.byKey(const Key('serverPicker')), findsNothing);
      await t.tap(find.bySemanticsLabel('Back').first);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('serverPicker')), findsOneWidget);
      expect(root.read(searchAllProvider), isFalse);
      expect(root.read(currentServerProvider)?.id, 'a');
    },
  );
  testWidgets(
    'cached/offline B cannot blank the A row; retry and navigation target B',
    (t) async {
      await cache.put(
        'b|views',
        jsonEncode([
          {'Id': 'lib', 'Name': 'B cached library', 'Type': 'CollectionFolder'},
        ]),
      );
      offline = true;
      await pump(t);
      await t.tap(find.text('Library').last);
      await t.pumpAndSettle();
      expect(find.text('Movies'), findsOneWidget);
      expect(find.text('B cached library'), findsOneWidget);
      expect(find.text('Showing saved libraries'), findsOneWidget);
      final previous = adapters['a']!.requests.length;
      offline = false;
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text('Movies'), findsNWidgets(2));
      expect(adapters['a']!.requests.length, previous);
      await t.tap(find.text('Movies').last);
      await t.pumpAndSettle();
      expect(find.text('Shared · b'), findsNothing);
      expect(
        adapters['b']!.requests.any(
          (r) => r.queryParameters['ParentId'] == 'lib',
        ),
        isTrue,
      );
      expect(root.read(currentServerProvider)?.id, 'a');
    },
  );
  testWidgets('missing token offers sign-in without querying any account', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await root.read(tokensProvider.notifier).put('a', '');
    await pump(tester);
    expect(adapters.values.expand((adapter) => adapter.requests), isEmpty);
    await tester.tap(find.byKey(const ValueKey('signInAgain:a')));
    await tester.pumpAndSettle();
    expect(find.text('Shared · a'), findsWidgets);
    expect(find.byType(PasswordBox), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(root.read(tokensProvider), {'a': ''});
    expect(find.text('Sign in again'), findsOneWidget);
    expect(adapters.values.expand((adapter) => adapter.requests), isEmpty);
  });

  testWidgets('cached home shows one sign-in action for an expired account', (
    tester,
  ) async {
    await cache.put(
      'a|views',
      jsonEncode([
        {'Id': 'lib', 'Name': 'A saved library', 'Type': 'CollectionFolder'},
      ]),
    );
    adapters['a'] = StubHttpAdapter((_) => (401, {}));
    await pump(tester);
    expect(find.text('A saved library'), findsOneWidget);
    expect(find.text('Sign in again'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(adapters['b']!.requests, isEmpty);
  });

  testWidgets('a forbidden library leaves the sign-in alone', (tester) async {
    adapters['b'] = StubHttpAdapter((_) => (403, {}));
    await pump(tester);
    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Access denied. Check your account permissions.'),
      findsOneWidget,
    );
    expect(find.text('Sign in again'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    expect(root.read(tokensProvider), isEmpty);
  });

  testWidgets('an expired library without a cache can sign in directly', (
    tester,
  ) async {
    adapters['b'] = StubHttpAdapter((_) => (401, {}));
    await pump(tester);
    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('Sign in again'), findsOneWidget);
    expect(find.text('Switch route'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('signInAgain:b')));
    await tester.pumpAndSettle();
    expect(find.byType(PasswordBox), findsOneWidget);
    await root
        .read(serversProvider.notifier)
        .put(root.read(savedAccountProvider('b'))!.copyWith(isPrivate: true));
    await tester.pumpAndSettle();
    expect(find.byType(PasswordBox), findsNothing);
    expect(find.text('Shared · b'), findsNothing);
    expect(find.byKey(const Key('submitSignInAgain')), findsNothing);
  });

  testWidgets('signing in from a cached row only refreshes that account', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    await cache.put(
      'b|views',
      jsonEncode([
        {'Id': 'lib', 'Name': 'B saved library', 'Type': 'CollectionFolder'},
      ]),
    );
    adapters['b'] = StubHttpAdapter((request) {
      if (request.headers['X-Emby-Token'] != 'recovered') return (401, {});
      return page([
        {'Id': 'lib', 'Name': 'B live library', 'Type': 'CollectionFolder'},
      ]);
    });
    await pump(tester);
    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    expect(find.text('B saved library'), findsOneWidget);
    expect(find.text('Movies'), findsOneWidget);
    final previous = adapters['a']!.requests.length;
    await tester.tap(find.byKey(const ValueKey('signInAgain:b')));
    await tester.pumpAndSettle();
    final dialog = find.byType(ServerDialog);
    expect(
      find.descendant(of: dialog, matching: find.text('Shared · b')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Shared · a')),
      findsNothing,
    );
    final submit = find.byKey(const Key('submitSignInAgain'));
    await tester.enterText(find.byType(PasswordBox), 'wrong');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Wrong username or password.'), findsOneWidget);
    expect(root.read(tokensProvider), isEmpty);
    expect(adapters['b']!.requests, hasLength(1));
    await tester.enterText(find.byType(PasswordBox), 'correct');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('B live library'), findsOneWidget);
    expect(find.text('Sign in again'), findsNothing);
    expect(root.read(currentServerProvider)?.id, 'a');
    expect(root.read(tokensProvider), {'b': 'recovered'});
    expect(adapters['a']!.requests, hasLength(previous));
    expect(adapters['b']!.requests, hasLength(2));
  });

  void mockVideoWindow(WidgetTester tester) {
    const host = MethodChannel('sealplayer/video_host');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      host,
      (call) async => throw PlatformException(code: 'no-window'),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        host,
        null,
      ),
    );
  }

  testWidgets(
    'player error switches only the playing account once, closing without a change does nothing',
    (tester) async {
      mockVideoWindow(tester);
      final alternate = adapters['b:1'] = StubHttpAdapter(
        (request) => (503, {}),
      );
      final primary = adapters['b'] = StubHttpAdapter((request) {
        if (request.path.endsWith('/PlaybackInfo')) {
          return {
            'MediaSources': [
              {'Id': 'source', 'Container': 'mkv'},
            ],
          };
        }
        return {'Id': 'same', 'Name': 'Movie', 'Type': 'Movie'};
      });
      await pump(tester);
      final router = root.read(routerProvider);
      router.push('/play/same?account=b');
      await tester.pumpAndSettle();
      expect(primary.requests.map((request) => request.path), [
        '/Users/b/Items/same',
        '/Items/same/PlaybackInfo',
      ]);
      for (final change in [false, true]) {
        await tester.tap(find.text('Switch route'));
        await tester.pumpAndSettle();
        if (change) {
          await tester.tap(find.textContaining('alternate').first);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Close').last);
        await tester.pumpAndSettle();
        expect(primary.requests, hasLength(2));
        expect(alternate.requests, hasLength(change ? 1 : 0));
      }
      expect(alternate.requests.single.path, '/Users/b/Items/same');
      expect(root.read(currentServerProvider)?.id, 'a');
      expect(root.read(currentServerProvider)?.route, 0);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(alternate.requests, hasLength(2));
      expect(primary.requests, hasLength(2));
      router.pop();
      await tester.pumpAndSettle();
    },
  );

  for (final manual in [false, true]) {
    testWidgets(
      'returning from playback refreshes ${manual ? 'a manual selection' : 'the next episode'} on B only',
      (tester) async {
        mockVideoWindow(tester);
        const ticks = 7890000000;
        var completed = false;
        Map<String, Object?> episode(int number) => {
          'Id': 'e$number',
          'Name': 'Episode $number',
          'Type': 'Episode',
          'SeriesId': 'show',
          'SeasonId': 'season',
          'IndexNumber': number,
          'ParentIndexNumber': 1,
          'UserData': {
            'Played': number == 2 && completed,
            'PlaybackPositionTicks': number == 2 && !completed ? ticks : 0,
          },
        };
        adapters['b'] = StubHttpAdapter((request) {
          final path = request.path;
          if (path.endsWith('/Items/show')) {
            return {'Id': 'show', 'Name': 'Show', 'Type': 'Series'};
          }
          if (path.endsWith('/Seasons')) {
            return page([
              {'Id': 'season', 'Name': 'Season 1', 'IndexNumber': 1},
            ]);
          }
          if (path.endsWith('/Resume')) {
            return page(completed ? [] : [episode(2)]);
          }
          if (path.endsWith('/NextUp')) return page([episode(3)]);
          if (path.endsWith('/Episodes')) {
            return page([episode(1), episode(2), episode(3)]);
          }
          if (path.endsWith('/Items/e2')) return episode(2);
          if (path.endsWith('/Items/e3')) return episode(3);
          if (path.endsWith('/PlaybackInfo')) {
            return {
              'MediaSources': [
                {'Id': 'source', 'Container': 'mkv'},
              ],
            };
          }
          return emptyItems();
        });
        await pump(tester);
        final router = root.read(routerProvider);
        router.push('/item/show?account=b');
        await tester.pumpAndSettle();
        final originalRequests = adapters['a']!.requests.length;
        if (manual) {
          await tester.tap(find.byKey(const Key('rail-episode-e2')));
          await tester.pumpAndSettle();
        }
        Future<PlayerPage> play() async {
          await tester.tap(find.byKey(const Key('series-play')));
          await tester.pumpAndSettle();
          return tester.widget<PlayerPage>(find.byType(PlayerPage));
        }

        final before = await play();
        expect((before.itemId, before.startTicks), ('e2', ticks));
        expect(PlaybackSession.active!.accountId, 'b');
        expect(PlaybackSession.active!.openedItems.single, (
          id: 'e2',
          seriesId: 'show',
          seasonId: 'season',
        ));
        completed = true;
        final previous = adapters['b']!.requests.length;
        router.pop();
        await tester.pumpAndSettle();
        expect(PlaybackSession.active, isNull);
        final refresh = adapters['b']!.requests
            .skip(previous)
            .map((request) => request.path)
            .toList();
        expect(refresh, contains('/Users/b/Items/Resume'));
        expect(refresh, contains('/Shows/show/Episodes'));
        final after = await play();
        router.pop();
        await tester.pumpAndSettle();
        expect((after.itemId, after.startTicks), (manual ? 'e2' : 'e3', 0));
        expect(adapters['a']!.requests, hasLength(originalRequests));
      },
    );
  }

  testWidgets(
    'the episode series link preserves same-account overview and replaces search routes',
    (tester) async {
      final series = {
        'Id': 'show',
        'Name': 'Show',
        'Type': 'Series',
        'BackdropImageTags': ['series'],
        'ImageTags': {'Primary': 'series'},
      };
      final episode = {
        'Id': 'episode',
        'Name': 'Episode',
        'Type': 'Episode',
        'SeriesId': 'show',
        'SeriesName': 'Show',
        'SeasonId': 'season',
        'ParentIndexNumber': 1,
        'IndexNumber': 1,
        'ImageTags': {'Primary': 'episode'},
      };
      adapters['b'] = StubHttpAdapter((request) {
        final path = request.path;
        if (path.endsWith('/Items/show')) return series;
        if (path.endsWith('/Items/episode')) return episode;
        if (path.endsWith('/Seasons')) {
          return page([
            {
              'Id': 'season',
              'Name': 'Season 1',
              'Type': 'Season',
              'IndexNumber': 1,
            },
          ]);
        }
        if (path.endsWith('/Resume') || path.endsWith('/NextUp')) {
          return page([]);
        }
        if (path.endsWith('/Episodes')) {
          return page([episode]);
        }
        return emptyItems();
      });
      mockVideoWindow(tester);
      await pump(tester);
      final router = root.read(routerProvider);

      router.push('/item/show?account=b');
      for (var index = 0; index < 8; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('rail-episode-episode')), findsOneWidget);
      await tester.tap(find.byKey(const Key('episode-details-episode')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        GoRouterState.of(
          tester.element(find.byType(DetailPage).last),
        ).uri.queryParameters['returnToSeries'],
        'show',
      );
      await tester.tap(find.text('Back to series home'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<DetailPage>(find.byType(DetailPage)).itemId, 'show');
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/item/show',
      );
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('serverPicker')), findsOneWidget);

      router.push('/search');
      for (var index = 0; index < 8; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      router.push('/item/episode?account=b');
      for (var index = 0; index < 8; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Back to series home'), findsOneWidget);
      await tester.tap(find.text('Back to series home'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<DetailPage>(find.byType(DetailPage)).itemId, 'show');
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/search',
      );
      expect(find.byKey(const Key('browseSearch')), findsOneWidget);
    },
  );

  testWidgets(
    'expired favorites, search, live TV and details offer the right login',
    (t) async {
      adapters['a'] = StubHttpAdapter(
        (r) => r.path.endsWith('/Views') ? emptyItems() : (401, {}),
      );
      await pump(t);
      final router = root.read(routerProvider);
      for (final path in [
        '/favorites',
        '/search',
        '/live',
        '/item/same?account=a',
      ]) {
        if (path == '/search') {
          root.read(searchTermProvider.notifier).state = 'movie';
        }
        router.go(path);
        await t.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('signInAgain:a')),
          findsOneWidget,
          reason: path,
        );
      }
    },
  );

  testWidgets('removed account route never falls back to default credentials', (
    t,
  ) async {
    await pump(t);
    final previous = adapters['a']!.requests.length;
    root.read(routerProvider).push('/item/same?account=removed');
    await t.pumpAndSettle();
    expect(
      find.text('This server account is no longer available.'),
      findsOneWidget,
    );
    expect(adapters['a']!.requests.length, previous);
    root.read(routerProvider).go('/play/same?account=removed');
    await t.pumpAndSettle();
    await t.tap(find.text('Back'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('browseSearch')), findsOneWidget);
  });
  test(
    'identical item IDs keep source selection, alternate route and progress separate',
    () async {
      final a = root.listen(accountContainerProvider('a'), (_, _) {}).read();
      final b = root.listen(accountContainerProvider('b'), (_, _) {}).read();
      expect((await b.read(itemProvider('same').future)).name, 'b result');
      expect((await a.read(itemProvider('same').future)).name, 'a result');
      b
          .read(detailSelectionProvider('same').notifier)
          .chooseSource('b-version');
      expect(a.read(detailSelectionProvider('same')).sourceId, isNull);
      b
          .read(serversProvider.notifier)
          .put(b.read(currentServerProvider)!.copyWith(route: 1));
      expect(b.read(embyProvider)!.serverUrl, 'http://alt.test');
      expect(a.read(embyProvider)!.serverUrl, 'http://host.test');
      final report = PlaybackReporter(
        b.read(embyProvider)!,
        itemId: 'same',
        mediaSourceId: 'b-version',
        playSessionId: 'fixture',
        playMethod: PlayMethod.directPlay,
        read: () => (
          position: 23.0,
          paused: false,
          muted: false,
          volume: 100,
          speed: 1.0,
          audioIndex: null,
          subtitleIndex: null,
        ),
      );
      await report.tick();
      await report.stopped();
      expect(
        adapters['b']!.requests.any(
          (r) =>
              r.path.endsWith('/Playing/Stopped') &&
              r.headers['X-Emby-Token'] == 'fixture-b',
        ),
        isTrue,
      );
      expect(
        adapters['a']!.requests.any(
          (r) => r.path.contains('/Sessions/Playing'),
        ),
        isFalse,
      );
      expect(root.read(currentServerProvider)?.id, 'a');
    },
  );
}
