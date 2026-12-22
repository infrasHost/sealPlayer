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
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_page.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'package:sealplayer2/features/offline/offline_widgets.dart';
import 'package:sealplayer2/features/settings/network_setup.dart';

import 'support/fake_emby.dart';

void main() {
  late Box<Object?> state, cache;
  late Directory root;
  late ProviderContainer container;
  late StubResponse respond;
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
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        stateBoxProvider.overrideWithValue(state),
        cacheBoxProvider.overrideWithValue(cache),
        deviceIdProvider.overrideWithValue('test-device'),
        supportDirProvider.overrideWithValue(root.path),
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
    DownloadStatus status = DownloadStatus.completed,
  }) async {
    final row = OfflineRecord.create(
      root: root.path,
      serverId: server,
      serverName: 'Server $server',
      item: item,
      source: MediaSourceInfo(id: 's', container: 'mp4'),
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
      // The manager was initialized in the real IO zone to read both manifests.
      await tester.runAsync(() => state.flush());
      await tester.pumpAndSettle();
      expect(state.containsKey(movie!.key), isFalse);
      expect(container.read(offlineProvider).containsKey(movie.id), isFalse);
      expect(find.text('Storm'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
