import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/detail/detail_playback.dart';
import 'package:sealplayer2/features/offline/offline_controls.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_page.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'package:sealplayer2/features/offline/offline_widgets.dart';
import 'package:sealplayer2/features/settings/network_setup.dart';
import 'package:sealplayer2/player/player_prefs.dart';

import 'support/fake_emby.dart';

class _Queue extends OfflineManager {
  final added = <OfflineRecord>[];

  void publish(OfflineRecord row) => state = {...state, row.id: row};

  @override
  Future<void> enqueue(OfflineRecord row) async => added.add(row);
}

void main() {
  late Box<Object?> state, cache;
  late Directory root;
  late ProviderContainer container;
  late StubResponse respond;
  late _Queue queue;
  var free = 8 << 30;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('seal-library-');
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
    free = 8 << 30;
    await state.putAll({
      'servers': jsonEncode([
        for (final id in ['A', 'B'])
          Server(
            id: id,
            name: 'Server $id',
            username: 'viewer',
            userId: 'u',
            routes: const [ServerRoute(name: '', url: 'http://example.test')],
          ).toJson(),
      ]),
      'locale': 'zh',
      prefDownloadDir.key: root.path,
      'home.hideLibraries': true,
      'home.hideResume': true,
      'home.hideHero': true,
    });
    respond = (_) => emptyItems();
    queue = _Queue();
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        deviceIdProvider.overrideWithValue('test-device'),
        supportDirProvider.overrideWithValue(root.path),
        offlineProvider.overrideWith(() => queue),
        diskProbeProvider.overrideWithValue((_) async => DiskSpace(free)),
        accountClientProvider.overrideWith(
          (ref, id) => stubClient(StubHttpAdapter((req) => respond(req))),
        ),
      ],
    );
  });
  tearDown(() async {
    container.dispose();
    await Hive.close();
    await root.delete(recursive: true);
  });
  Future<OfflineRecord> seed(
    BaseItem item, {
    String server = 'A',
    String sourceId = 's',
    DownloadStatus status = DownloadStatus.completed,
  }) async {
    final row = OfflineRecord.create(
      root: root.path,
      serverId: server,
      serverName: 'Server $server',
      item: item,
      source: MediaSourceInfo(id: sourceId, container: 'mp4'),
    ).copyWith(status: status, bytes: 2);
    await row.save();
    if (row.done) await row.movie.writeAsBytes([1, 2]);
    await state.put(row.key, jsonEncode(row.toJson(index: true)));
    return row;
  }

  Future<void> launch(WidgetTester tester, {NetworkBoot? boot}) async {
    tester.view.physicalSize = const Size(600, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: boot == null
            ? const SealApp()
            : NetworkGate(boot: boot, child: const SealApp()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDetails(WidgetTester tester, String id) async {
    await launch(tester);
    tester.view.physicalSize = const Size(1280, 950);
    container.read(routerProvider).go(itemPath(id));
    await tester.pumpAndSettle();
  }

  final download = find.byKey(const Key('detailDownload'));
  final start = find.byKey(const Key('startDownload'));
  final version = find.byKey(const Key('offlineVersion'));
  testWidgets('download settings apply immediately and preserve old paths', (
    tester,
  ) async {
    final movie = await tester.runAsync(() async {
      final row = await seed(BaseItem(id: 'a', name: 'Film', type: 'Movie'));
      await container.read(offlineProvider.notifier).ready;
      return row;
    });
    await launch(tester);
    container.read(routerProvider).go('/settings?tab=offline');
    await tester.pumpAndSettle();
    expect(find.text('浏览…'), findsOneWidget);
    expect(find.text('打开文件夹'), findsOneWidget);
    expect(find.text('每次询问'), findsOneWidget);
    expect(container.read(prefDownloadSlots.provider), 1);
    expect(container.read(prefDownloadSubtitles.provider), isTrue);
    expect(find.byType(NumberBox<int>), findsNothing);
    final newFolder = Directory.fromUri(root.uri.resolve('other')).path;
    await tester.enterText(find.byType(TextBox), newFolder);
    await tester.pumpAndSettle();
    expect(container.read(downloadRootProvider), newFolder);
    expect(container.read(offlineProvider)[movie!.id]!.dir, movie.dir);
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    expect(state.get(prefDownloadSlots.key), 3);
    await tester.tap(find.text('限制下载速度'));
    await tester.pumpAndSettle();
    expect(state.get(prefDownloadLimit.key), isTrue);
    final field = find.byType(NumberBox<int>);
    expect(tester.widget<NumberBox<int>>(field).value, 5);
    await tester.enterText(field, '12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(state.get(prefDownloadRate.key), 12);
    await tester.ensureVisible(find.text('默认同时下载外挂字幕'));
    await tester.tap(find.text('默认同时下载外挂字幕'));
    await tester.pumpAndSettle();
    expect(state.get(prefDownloadSubtitles.key), isFalse);
    await tester.ensureVisible(find.text('每次询问'));
    await tester.tap(find.text('每次询问'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('暂停下载并退出').last);
    await tester.pumpAndSettle();
    expect(state.get(prefDownloadClose.key), 'exit');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('detail version, space check and completed and paused actions', (
    tester,
  ) async {
    final film = BaseItem(id: 'film', name: 'Storm', type: 'Movie');
    respond = (r) {
      if (r.path.endsWith('/Items/film')) return film.toJson();
      if (r.path.endsWith('/Items/film/PlaybackInfo')) {
        return {
          'MediaSources': [
            {'Id': 's', 'Name': 'Local', 'Container': 'mp4'},
            {'Id': 'half', 'Name': 'Paused', 'Container': 'mp4'},
            {
              'Id': 'hd',
              'Name': 'HD',
              'Container': 'mp4',
              'Size': 1 << 30,
              'MediaStreams': [
                {
                  'Type': 'Subtitle',
                  'Index': 1,
                  'IsExternal': true,
                  'DisplayLanguage': '简体中文',
                },
                {'Type': 'Subtitle', 'Index': 2},
              ],
            },
            {'Id': 'big', 'Name': '4K', 'Container': 'mp4', 'Size': 8 << 30},
          ],
        };
      }
      return emptyItems();
    };
    await tester.runAsync(() async {
      await seed(film);
      await seed(film, sourceId: 'half', status: DownloadStatus.paused);
      await container.read(offlineProvider.notifier).ready;
    });
    await openDetails(tester, film.id);
    final select = container.read(detailSelectionProvider(film.id).notifier);
    expect(find.text('离线播放'), findsOneWidget);
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(find.text('删除本地文件'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '离线播放'), findsOneWidget);
    await tester.tap(
      find.widgetWithIcon(OfflineIconButton, FluentIcons.chrome_close),
    );
    await tester.pumpAndSettle();
    select.chooseSource('hd');
    await tester.pumpAndSettle();
    expect(find.text('离线播放'), findsNothing);
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(find.text('离线下载 · Storm'), findsOneWidget);
    expect(
      tester.widget<OfflineDialog>(find.byType(OfflineDialog)).maxWidth,
      480,
    );
    expect(
      tester.widget<RadioGroup<MediaSourceInfo>>(version).groupValue?.id,
      'hd',
    );
    expect(
      find.descendant(
        of: version,
        matching: find.byType(RadioButton<MediaSourceInfo>),
      ),
      findsNWidgets(4),
    );
    final subtitles = find.text('同时下载外挂字幕 (1) · 简体中文');
    expect(subtitles, findsOneWidget);
    expect(find.text('开始下载 (1.0 GB)'), findsOneWidget);
    expect(find.byTooltip(root.path), findsOneWidget);
    expect(find.text('暂时未知'), findsNothing);
    expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
    tester.view.physicalSize = const Size(400, 600);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(
      find.descendant(of: version, matching: find.text('4K · MP4')),
    );
    await tester.pumpAndSettle();
    expect(find.text('开始下载 (8.0 GB)'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('剩余 8.0 GB')).style?.color,
      offlineDanger,
    );
    expect(find.textContaining('空间不足'), findsOneWidget);
    expect(tester.widget<FilledButton>(start).onPressed, isNull);
    await tester.tap(find.text('取消'));
    tester.view.physicalSize = const Size(1280, 950);
    await tester.pumpAndSettle();
    select.chooseSource('half');
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: download, matching: find.byType(ProgressRing)),
      findsOneWidget,
    );
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(find.byType(OfflinePage), findsOneWidget);
    expect(find.textContaining('已暂停'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'season and series downloads skip existing episodes and apply version rules',
    (tester) async {
      final show = BaseItem(id: 'show', name: 'Clouds', type: 'Series');
      BaseItem episode(int n) => BaseItem.fromJson({
        'Id': 'e$n',
        'Name': 'Episode $n',
        'Type': 'Episode',
        'SeriesId': 'show',
        'SeriesName': 'Clouds',
        'IndexNumber': n,
        'SeasonId': n < 5 ? 'one' : 'two',
        'ParentIndexNumber': n < 5 ? 1 : 2,
        'RunTimeTicks': 24 * 60 * 10000000,
        'UserData': {'Played': n == 4, if (n == 3) 'PlayedPercentage': 45},
      });
      var fail = true;
      respond = (r) {
        final path = r.path;
        if (path.endsWith('/Items/show')) return show.toJson();
        if (path.endsWith('/Shows/show/Seasons')) {
          return {
            'Items': [
              {
                'Id': 'one',
                'Name': 'Spring',
                'Type': 'Season',
                'IndexNumber': 1,
              },
              {
                'Id': 'two',
                'Name': 'Autumn',
                'Type': 'Season',
                'IndexNumber': 2,
                'ChildCount': 1,
              },
            ],
          };
        }
        if (path.endsWith('/Shows/show/Episodes')) {
          return {
            'Items': [
              for (final n
                  in r.queryParameters['SeasonId'] == 'two'
                      ? [5]
                      : [1, 2, 3, 4])
                episode(n).toJson(),
            ],
          };
        }
        if (path.endsWith('/PlaybackInfo')) {
          if (fail && path.endsWith('/e3/PlaybackInfo')) return (503, {});
          return {
            'MediaSources': [
              {'Id': 'large', 'Name': '4K', 'Size': 5 << 30},
              {'Id': 'small', 'Name': 'HD', 'Size': 1 << 30},
            ],
          };
        }
        if (path.contains('/Items/e')) {
          return episode(int.parse(path.split('/Items/e').last)).toJson();
        }
        return emptyItems();
      };
      await tester.runAsync(() async {
        await state.put(prefVersionRules.key, 'HD');
        await seed(episode(1));
        await seed(episode(2), status: DownloadStatus.paused);
        await container.read(offlineProvider.notifier).ready;
      });
      await openDetails(tester, show.id);
      await tester.tap(download);
      await tester.pumpAndSettle();
      Checkbox check(int n) =>
          tester.widget<Checkbox>(find.byKey(ValueKey('offlineEpisode-e$n')));
      final spring = find.widgetWithText(ToggleButton, 'Spring (4 集)');
      final autumn = find.widgetWithText(ToggleButton, 'Autumn (1 集)');
      expect(find.text('批量离线下载 · Clouds'), findsOneWidget);
      expect(
        tester.widget<OfflineDialog>(find.byType(OfflineDialog)).maxWidth,
        580,
      );
      expect(tester.widget<ToggleButton>(spring).checked, isTrue);
      expect(tester.widget<ToggleButton>(autumn).checked, isFalse);
      for (final label in ['已离线', '已暂停', '观看至 45%', '已看']) {
        expect(find.widgetWithText(OfflineBadge, label), findsOneWidget);
      }
      expect(find.text('暂时未知'), findsNothing);
      expect(find.text('清空'), findsNothing);
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
      expect(check(1).checked, isTrue);
      expect(check(1).onChanged, isNull);
      expect(check(2).onChanged, isNull);
      await tester.tap(find.text('仅选未看'));
      await tester.pumpAndSettle();
      expect(check(3).checked, isTrue);
      expect(check(4).checked, isFalse);
      expect(find.text('已选 1 集'), findsOneWidget);
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
      fail = false;
      await tester.tap(find.text('重试').last);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
      expect(find.text('24 分钟 · 1.00 GB'), findsOneWidget);
      await tester.tap(find.text('全选可下'));
      await tester.pumpAndSettle();
      expect(find.text('已选 2 集 · 约 2.00 GB'), findsOneWidget);
      await tester.tap(find.text('仅选未看'));
      await tester.pumpAndSettle();
      expect(check(3).checked, isTrue);
      expect(check(4).checked, isFalse);
      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(check(3).checked, isFalse);
      tester.view.physicalSize = const Size(400, 600);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('仅选未看'));
      await tester.pumpAndSettle();
      await tester.tap(autumn);
      await tester.pumpAndSettle();
      expect(tester.widget<ToggleButton>(spring).checked, isFalse);
      expect(tester.widget<ToggleButton>(autumn).checked, isTrue);
      expect(find.widgetWithText(OfflineBadge, '未看'), findsOneWidget);
      await tester.tap(find.text('全选可下'));
      await tester.pumpAndSettle();
      expect(find.text('已选 2 集 · 约 2.00 GB'), findsOneWidget);
      expect(find.text('加入下载队列 (2 集)'), findsOneWidget);
      await tester.tap(find.text('同时下载外挂字幕'));
      await tester.pumpAndSettle();
      await tester.tap(start);
      tester.view.physicalSize = const Size(1280, 950);
      await tester.pumpAndSettle();
      expect(queue.added.map((e) => e.item.id), ['e3', 'e5']);
      expect(queue.added.map((e) => e.source.id), everyElement('small'));
      expect(
        queue.added.every((e) => !e.withSubtitles && e.withArtwork),
        isTrue,
      );
      final season = find.byKey(const ValueKey('season-two'));
      await tester.ensureVisible(season);
      await tester.pumpAndSettle();
      await tester.tap(season);
      await tester.pumpAndSettle();
      final entry = find.byKey(const ValueKey('download-season'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(check(5).checked, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('flyout tracks active, queued, paused and local copies', (
    tester,
  ) async {
    final movie = await tester.runAsync(() async {
      final row = await seed(
        BaseItem(id: 'local', name: 'Weather', type: 'Movie'),
      );
      await container.read(offlineProvider.notifier).ready;
      return row;
    });
    await launch(tester);
    final active =
        OfflineRecord.create(
          root: root.path,
          serverId: 'A',
          serverName: 'Server A',
          item: BaseItem(id: 'storm', name: 'Storm', type: 'Movie'),
          source: MediaSourceInfo.fromJson({
            'Id': 's',
            'Size': 1024 << 20,
            'MediaStreams': [
              {'Type': 'Video', 'Codec': 'hevc', 'Height': 1080},
            ],
          }),
        ).copyWith(
          status: DownloadStatus.downloading,
          bytes: 512 << 20,
          speed: 4 << 20,
        );
    final waiting = active.copyWith(
      item: BaseItem(id: 'rain', name: 'Rain'),
      status: DownloadStatus.queued,
      bytes: 0,
      expectedBytes: 256 << 20,
    );
    queue.publish(movie!.copyWith(progressUpdatedAt: DateTime.utc(2026)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offlineAlert')), findsOneWidget);
    queue
      ..publish(active)
      ..publish(waiting);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('offlineAlert')), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('offlineRing'))),
      const Size.square(40),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('offlineCount')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byType(OfflineButton));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OfflineBadge, '↓ 4.0 MB/s'), findsOneWidget);
    expect(find.text('剩余约 3 分 12 秒'), findsOneWidget);
    expect(find.text('正在下载 (2)'), findsOneWidget);
    expect(find.text('排队 #1'), findsOneWidget);
    expect(find.text('1080p HEVC · 512.0 MB / 1.0 GB (50%)'), findsOneWidget);
    expect(find.byType(DownloadTaskCard), findsNWidgets(2));
    expect(tester.getSize(find.byType(OfflineProgress)).height, 4);
    expect(find.text('最近已下载（可断网播放）'), findsOneWidget);
    expect(find.text('Weather'), findsOneWidget);
    expect(tester.getSize(find.byType(OfflinePoster)), const Size(34, 48));
    expect(find.widgetWithText(FilledButton, '播放'), findsOneWidget);
    queue.publish(waiting.copyWith(expectedBytes: 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('剩余约'), findsNothing);
    queue.publish(active.copyWith(status: DownloadStatus.paused));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OfflineBadge, '已暂停'), findsOneWidget);
    expect(find.textContaining('MB/s'), findsNothing);
    // Fluent dismisses the popup on a window resize.
    tester.view.physicalSize = const Size(360, 500);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(OfflineButton));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OfflineBadge, '已暂停'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'offline cold start, flyout, filters, season expansion and missing-file cleanup',
    (tester) async {
      final movie = await tester.runAsync(() async {
        final row = await seed(
          BaseItem(id: 'film', name: 'Storm', type: 'Movie'),
        );
        await seed(
          BaseItem(
            id: 'e1',
            name: 'Rain',
            type: 'Episode',
            seriesName: 'Clouds',
            seriesId: 'c',
            seasonId: 'one',
            seasonName: 'Season One',
            parentIndexNumber: 1,
            indexNumber: 1,
          ),
          server: 'B',
        );
        await container.read(offlineProvider.notifier).ready;
        return row;
      });
      final boot = NetworkBoot(state, () async => null, (_) async {}, root)
        ..phase = BootPhase.failed;
      addTearDown(boot.shutdown);
      await launch(tester, boot: boot);
      expect(container.read(routerProvider.exists), isFalse);
      await tester.tap(find.text('进入离线模式'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(OfflineButton));
      await tester.pumpAndSettle();
      expect(find.byType(OfflinePanel), findsOneWidget);
      expect(find.text('Storm'), findsOneWidget);
      await tester.tap(find.byKey(const Key('openOffline')));
      await tester.pumpAndSettle();
      expect(find.byType(OfflinePage), findsOneWidget);
      expect(container.read(routerProvider).state.uri.path, offlinePath);
      await tester.tap(find.text('Clouds'));
      await tester.pumpAndSettle();
      expect(find.text('Season One'), findsOneWidget);
      expect(find.textContaining('Rain'), findsOneWidget);
      final search = find.byKey(const Key('offlineSearch'));
      await tester.enterText(search, 'stor');
      await tester.pumpAndSettle();
      expect(find.text('Clouds'), findsNothing);
      expect(find.text('Storm'), findsOneWidget);
      await tester.enterText(search, '');
      await tester.tap(find.byKey(const Key('offlineServer')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Server A').last);
      await tester.pumpAndSettle();
      expect(find.text('Clouds'), findsNothing);
      await tester.runAsync(() async {
        await movie!.movie.delete();
        await container.read(offlineProvider.notifier).checkFiles();
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('本地文件缺失'), findsOneWidget);
      await tester.tap(find.byIcon(FluentIcons.delete));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '清理记录'));
      await tester.pumpAndSettle();
      // Restoration and outstanding writes each cross back into the real IO zone.
      await tester.runAsync(() => queue.ready);
      await tester.pumpAndSettle();
      await tester.runAsync(() => state.flush());
      await tester.pumpAndSettle();
      expect(state.containsKey(movie!.key), isFalse);
      expect(container.read(offlineProvider).containsKey(movie.id), isFalse);
      expect(find.text('Storm'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
