import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/danmaku_settings.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';
import 'package:sealplayer2/player/danmaku/dandanplay.dart';
import 'package:sealplayer2/player/danmaku/danmaku_overlay.dart';
import 'package:sealplayer2/player/danmaku/danmaku_stage.dart';

import 'support/fake_emby.dart';

void main() {
  late Box<Object?> state;
  setUp(
    () async =>
        state = await Hive.openBox<Object?>('state', bytes: Uint8List(0)),
  );
  tearDown(Hive.close);

  test(
    'exact matching posts the file digest, then falls back on a miss or an unsupported range',
    () async {
      var hit = true;
      final adapter = StubHttpAdapter(
        (r) => switch (r.path.split('/').last) {
          'match' => {
            'isMatched': hit,
            'matches': [
              {'episodeId': 99, 'animeTitle': 'Exact'},
            ],
          },
          'anime' => {
            'animes': [
              {'animeId': 7, 'animeTitle': 'Title'},
            ],
          },
          '7' => {
            'bangumi': {
              'episodes': [
                {'episodeId': 8, 'episodeNumber': '1'},
              ],
            },
          },
          _ => {
            'comments': [
              {'p': '8,1', 'm': 'ok'},
            ],
          },
        },
      );
      final loader = DanmakuLoader(state)
        ..client = DandanplayClient(
          appId: 'id',
          appSecret: 'secret',
          dio: Dio()..httpClientAdapter = adapter,
        );
      addTearDown(loader.dispose);
      final item = BaseItem(
        id: 'episode',
        name: 'A',
        type: 'Episode',
        indexNumber: 1,
      );
      var reads = 0;
      Future<({String hash, int size})?> prefix(CancelToken cancel) async {
        reads++;
        return (hash: 'a' * 32, size: 20000000);
      }

      await loader.load(item, fingerprint: prefix);
      expect(reads, 0);
      expect(loader.matched, 'Title');
      await state.put(prefDanmakuExact.key, true);
      adapter.requests.clear();
      await loader.load(item, fingerprint: prefix, seconds: 3600);
      expect(loader.matched, 'Exact');
      expect(adapter.requests.first.uri.path, '/api/v2/match');
      expect(adapter.requests.first.method, 'POST');
      expect(adapter.requests.first.data, {
        'fileName': 'A',
        'fileHash': 'a' * 32,
        'fileSize': 20000000,
        'videoDuration': 3600,
        'matchMode': 'hashOnly',
      });
      expect(adapter.requests.last.uri.path, '/api/v2/comment/99');
      expect(adapter.requests.length, 2);
      late CancelToken pending;
      final pendingMatch = loader.load(
        item,
        fingerprint: (cancel) async {
          pending = cancel;
          await cancel.whenCancel;
          return null;
        },
      );
      loader.clear();
      expect(pending.isCancelled, isTrue);
      await pendingMatch;
      expect(loader.status, DanmakuStatus.off);
      hit = false;
      await loader.load(item, fingerprint: prefix);
      expect(loader.matched, 'Title');
      await loader.load(item, fingerprint: (_) async => null);
      expect(loader.matched, 'Title');
      expect(
        adapter.requests.where((r) => r.uri.path.endsWith('/match')),
        hasLength(2),
      );
    },
  );

  test(
    'comment density smooths a peak and ignores out-of-range or absent comments',
    () {
      const comments = [
        DanmakuComment(time: 10, text: 'a'),
        DanmakuComment(time: 10, text: 'b'),
        DanmakuComment(time: 30, text: 'late'),
      ];
      final activity = danmakuDensity(comments, 20, offset: 2);
      expect(activity[8], 1);
      expect(activity[7], greaterThan(0));
      expect(activity[7], activity[9]);
      expect(activity.last, 0);
      expect(danmakuDensity(const [], 20), isEmpty);
      expect(danmakuDensity(comments, 0), isEmpty);
      expect(prefDanmakuHeat.read(state), isTrue);
    },
  );

  test('lane budgets and spacing are independent of the playback clock', () {
    expect(danmakuLineHeight(1, 5), 30);
    expect(danmakuLineHeight(2, 15), 65);
    final stage = DanmakuStage([
      for (final mode in DanmakuMode.values)
        for (var i = 0; i < 5; i++)
          DanmakuComment(time: 0, text: 'item', mode: mode),
      const DanmakuComment(time: 2, text: 'two'),
    ]);
    void frame(double time, {bool sync = true}) => stage.advance(
      time,
      width: 800,
      lanes: 3,
      playbackRate: 2,
      syncSpeed: sync,
      limits: const {
        DanmakuMode.scroll: 1,
        DanmakuMode.top: 2,
        DanmakuMode.bottom: 4,
      },
      speed: 100,
      maxOnScreen: 50,
      measure: (_) => 40,
    );
    frame(0);
    expect(stage.active.map((c) => c.lane), [0, 0, 1, 0, 1, 2]);
    frame(2, sync: false);
    expect(stage.animationTime, 1);
    expect(stage.active.last.comment.text, 'two');
    frame(4);
    expect(stage.animationTime, 3);
    frame(6);
    expect(stage.active.map((c) => c.comment.mode), [
      DanmakuMode.scroll,
      DanmakuMode.scroll,
    ]);
    frame(0);
    expect(stage.active, hasLength(6));
  });

  test(
    'blocking keeps literal symbols, regex quantifiers and skips invalid rules',
    () {
      final rules = splitDanmakuRules('a.b， /^hi{2,4}/, /[/\n spoiler');
      expect(rules, ['a.b', '/^hi{2,4}/', '/[/', 'spoiler']);
      expect(danmakuPatterns(rules).invalid, isTrue);
      final result = filterDanmaku(
        [
          for (final text in ['a.b', 'HiII', 'SPOILER', 'axb'])
            DanmakuComment(time: 1, text: text),
        ],
        (
          keywords: rules,
          blockScroll: false,
          blockTop: false,
          blockBottom: false,
          blockColored: false,
        ),
      );
      expect(result.single.text, 'axb');
    },
  );

  test(
    'sources reject malformed addresses and normalize repeated API prefixes',
    () {
      for (final address in [
        'no-scheme.test',
        'ftp://example.test',
        'https://a:b@host',
        'https://host?a=b',
        'https://host/#hash',
        'http://host:99999',
        'http://bad address',
      ]) {
        expect(danmakuUrl(address), isNull, reason: address);
      }
      expect(
        danmakuSources([
          {'url': ' http://127.0.0.1:5000/service/api/v2/ ', 'enabled': false},
          {'url': 'http://127.0.0.1:5000/service', 'enabled': true},
          null,
          ...prefDanmakuSources.fallback,
        ]),
        [
          (url: 'http://127.0.0.1:5000/service', enabled: false),
          (url: defaultDanmakuUrl, enabled: true),
        ],
      );
    },
  );

  test(
    'failed and empty sources fall through in order, only the official service is signed',
    () async {
      for (final convert in [0, 1, 2]) {
        final adapter = StubHttpAdapter(
          (req) => switch (req.uri.host) {
            'broken.test' => (503, {}),
            'empty.test' => {'comments': []},
            _ => {
              'comments': [
                {'p': '10,5', 'm': 'ok'},
              ],
            },
          },
        );
        final client = DandanplayClient(
          appId: 'id',
          appSecret: 'secret',
          chConvert: convert,
          sources: [
            'https://broken.test',
            'https://empty.test/prefix',
            defaultDanmakuUrl,
            'https://unused.test',
          ],
          dio: Dio()..httpClientAdapter = adapter,
        );
        expect((await client.comments(7)).single.text, 'ok');
        final requests = adapter.requests;
        expect(requests.map((r) => r.uri.host), [
          'broken.test',
          'empty.test',
          'api.dandanplay.net',
        ]);
        expect(requests[1].uri.path, '/prefix/api/v2/comment/7');
        expect(
          requests.map((r) => r.uri.queryParameters['chConvert']),
          everyElement('$convert'),
        );
        expect(requests.map((r) => r.headers.containsKey('X-Signature')), [
          false,
          false,
          true,
        ]);
        expect(requests.first.headers.containsKey('X-AppId'), isFalse);
      }
    },
  );

  test(
    'disabled matching bypasses both reads and writes, clearing preserves settings',
    () async {
      final adapter = StubHttpAdapter((request) {
        final path = request.uri.path;
        if (path.contains('/search/')) {
          return {
            'animes': [
              {'animeId': 1, 'animeTitle': 'Auto'},
            ],
          };
        }
        if (path.contains('/bangumi/')) {
          return {
            'bangumi': {
              'episodes': [
                {'episodeId': 8, 'episodeNumber': '1'},
              ],
            },
          };
        }
        return {
          'comments': [
            {'p': '0,1', 'm': 'ok'},
          ],
        };
      });
      final loader = DanmakuLoader(state, 'account');
      addTearDown(loader.dispose);
      final item = BaseItem(id: '1', name: 'Movie');
      loader.client = DandanplayClient(appId: '', appSecret: '', sources: []);
      await loader.load(item);
      expect(loader.status, DanmakuStatus.noSources);
      loader.client = DandanplayClient(appId: '', appSecret: '');
      await loader.load(item);
      expect(loader.status, DanmakuStatus.needsCredentials);
      loader.client = DandanplayClient(
        appId: '',
        appSecret: '',
        sources: [defaultDanmakuUrl, 'https://custom.test'],
        dio: Dio()..httpClientAdapter = adapter,
      );
      await loader.load(item);
      expect(loader.status, DanmakuStatus.loaded);
      await loader.choose((id: 2, title: 'Saved', type: ''));
      await loader.load(item);
      expect(loader.matched, 'Saved');
      await state.put(prefDanmakuRemember.key, false);
      await loader.load(item);
      expect(loader.matched, 'Auto');
      await loader.choose((id: 3, title: 'Temporary', type: ''));
      expect(loader.matched, 'Temporary');
      await state.put(prefDanmakuRemember.key, true);
      await loader.load(item);
      expect(loader.matched, 'Saved');
      await clearDanmakuMatches(state);
      expect(state.keys, [prefDanmakuRemember.key]);
      await loader.load(item);
      expect(loader.matched, 'Auto');
      expect(
        adapter.requests.map((r) => r.uri.host),
        everyElement('custom.test'),
      );
    },
  );

  testWidgets(
    'narrow settings show errors and persist source order, switches and removal',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(400, 640);
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(
        ProviderScope(
          overrides: [stateBoxProvider.overrideWithValue(state)],
          child: FluentApp(
            theme: sealTheme,
            locale: const Locale('zh'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              FluentLocalizations.delegate,
            ],
            home: const ScaffoldPage(
              content: SingleChildScrollView(
                padding: EdgeInsets.all(24),
                child: DanmakuSettings(),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final l = AppLocalizations.of(t.element(find.byType(DanmakuSettings)));
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      final keywords = find.byType(EditableText).first;
      await t.enterText(keywords, '/[/');
      await t.pumpAndSettle();
      expect(find.text(l.danmakuBadRegex), findsOneWidget);
      await t.enterText(keywords, 'ok');
      await t.pumpAndSettle();
      expect(find.text(l.danmakuBadRegex), findsNothing);
      Future<void> add(String text) async {
        await t.enterText(find.byType(EditableText).last, text);
        await tap(find.text(l.add));
      }

      await add('no-scheme');
      expect(find.text(l.danmakuSourceInvalid), findsOneWidget);
      await add(defaultDanmakuUrl);
      expect(find.text(l.danmakuSourceDuplicate), findsOneWidget);
      const custom = 'https://new.test';
      await add(custom);
      final row = find.byKey(const ValueKey(custom));
      List<DanmakuSource> sources() =>
          danmakuSources(prefDanmakuSources.read(state));
      expect(sources().last.url, custom);
      await tap(
        find.descendant(of: row, matching: find.byIcon(FluentIcons.up)),
      );
      expect(sources().first.url, custom);
      await tap(
        find.descendant(of: row, matching: find.byType(SettingsSwitch)),
      );
      expect(sources().first.enabled, isFalse);
      await tap(
        find.descendant(of: row, matching: find.byIcon(FluentIcons.delete)),
      );
      expect(sources().single.url, defaultDanmakuUrl);
      expect(t.takeException(), isNull);
    },
  );
}
