import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/features/servers/library_stats.dart';

import 'support/fake_emby.dart';

const _server = Server(
  id: 'demo:user',
  name: 'Library',
  username: 'Tester',
  userId: 'user',
  routes: [ServerRoute(name: '', url: 'https://media.test')],
);

Future<void> _open(WidgetTester tester, StubHttpAdapter adapter) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        savedAccountProvider.overrideWith(
          (ref, id) => id == _server.id ? _server : null,
        ),
        accountClientProvider.overrideWith((ref, id) {
          expect(id, _server.id);
          return stubClient(
            adapter,
            userId: _server.userId,
            server: _server.url,
          );
        }),
      ],
      child: FluentApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Button(
            onPressed: () => showLibraryStats(context, _server),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

String? _number(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key('libraryStats.$key'))).data;

void main() {
  testWidgets(
    'late results from replaced credentials cannot overwrite a refreshed account',
    (tester) async {
      final pending = Completer<Object>();
      var updated = false;
      final adapter = StubHttpAdapter((request) {
        if (request.path == '/Items/Counts') {
          return {'MovieCount': updated ? 0 : 2};
        }
        return pending.future;
      });
      await _open(tester, adapter);
      expect(_number(tester, 'Movie.count'), '2');
      updated = true;
      ProviderScope.containerOf(
        tester.element(find.byType(FluentApp)),
        listen: false,
      ).invalidate(accountClientProvider(_server.id));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(3));
      expect(_number(tester, 'Movie.count'), '0');
      pending.complete({
        'Items': [
          {
            'Id': 'old',
            'Type': 'Movie',
            'MediaSources': [
              {'Id': 'source'},
            ],
          },
        ],
        'TotalRecordCount': 2,
      });
      await tester.pumpAndSettle();
      expect(_number(tester, 'Movie.versions'), '0');
      expect(adapter.requests, hasLength(3));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'shows account counts first, deduplicates sources and leaves unknown series versions blank',
    (tester) async {
      final first = Completer<Object>();
      final adapter = StubHttpAdapter((request) {
        if (request.path == '/Items/Counts') {
          return {'MovieCount': 2, 'SeriesCount': 1, 'EpisodeCount': 0};
        }
        final query = request.queryParameters;
        if (query['IncludeItemTypes'] == 'Series') {
          return {
            'Items': [
              {'Id': 's1', 'Type': 'Series', 'ChildCount': 27},
            ],
            'TotalRecordCount': 1,
          };
        }
        if (query['StartIndex'] == 0) return first.future;
        return {
          'Items': [
            {
              'Id': 'm1',
              'Type': 'Movie',
              'MediaSources': [
                {'Id': 'first'},
              ],
            },
            {
              'Id': 'm2',
              'Type': 'Movie',
              'MediaSources': [
                {'Id': 'first'},
              ],
            },
          ],
          'TotalRecordCount': 3,
        };
      });
      await _open(tester, adapter);
      expect(adapter.requests.first.queryParameters['UserId'], 'user');
      expect(_number(tester, 'Movie.count'), '2');
      expect(_number(tester, 'Series.count'), '1');
      expect(_number(tester, 'Movie.versions'), '—');
      expect(adapter.requests.last.queryParameters['Fields'], 'MediaSources');
      first.complete({
        'Items': [
          {
            'Id': 'm1',
            'Type': 'Movie',
            'MediaSources': [
              {'Id': 'first'},
              {'Id': 'first'},
              {'Id': 'second'},
            ],
          },
        ],
        'TotalRecordCount': 3,
      });
      await tester.pumpAndSettle();
      expect(adapter.requests[2].queryParameters['StartIndex'], 1);
      expect(_number(tester, 'Movie.versions'), '3');
      expect(_number(tester, 'Series.versions'), '—');
      expect(_number(tester, 'Episode.versions'), '0');
      expect(adapter.requests, hasLength(4));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(4));
      await tester.tap(find.byKey(const Key('refreshLibraryStats')));
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(8));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a failed page preserves other counts and closing stops pagination',
    (tester) async {
      tester.view.physicalSize = const Size(360, 470);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final next = Completer<Object>();
      final adapter = StubHttpAdapter((request) {
        if (request.path == '/Items/Counts') {
          return {'MovieCount': 2, 'EpisodeCount': 4};
        }
        if (request.queryParameters['IncludeItemTypes'] == 'Movie') {
          return (500, {});
        }
        return next.future;
      });
      await _open(tester, adapter);
      expect(adapter.requests, hasLength(3));
      expect(_number(tester, 'Episode.count'), '4');
      expect(_number(tester, 'Movie.versions'), '—');
      expect(_number(tester, 'Series.count'), '—');
      expect(find.byType(InfoBar), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      next.complete({
        'Items': [
          {
            'Id': 'ep1',
            'Type': 'Episode',
            'MediaSources': [
              {'Id': 'version1'},
            ],
          },
        ],
        'TotalRecordCount': 4,
      });
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(3));
      expect(tester.takeException(), isNull);
    },
  );
}
