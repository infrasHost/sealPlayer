import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'support/fake_emby.dart';

void main() {
  test(
    'returning drive restores metadata and the latest indexed progress',
    () async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>('offline', path: root.path);
      final row =
          OfflineRecord.create(
            root: root.path,
            serverId: 'a',
            serverName: 'A',
            item: BaseItem(
              id: 'film',
              name: 'Film',
              chapters: [
                const ChapterInfo(startPositionTicks: 10, name: 'Intro'),
              ],
            ),
            source: MediaSourceInfo(
              id: 's',
              size: 1,
              mediaStreams: [
                MediaStream.fromJson({
                  'Index': 2,
                  'Type': 'Subtitle',
                  'IsExternal': true,
                  'Language': 'en',
                }),
              ],
            ),
          ).copyWith(
            status: DownloadStatus.completed,
            bytes: 1,
            subtitles: {2: 'subtitles/sub_2_en.srt'},
          );
      await box.put(row.key, jsonEncode(row.toJson(index: true)));
      final container = ProviderContainer(
        overrides: [stateBoxProvider.overrideWithValue(box)],
      );
      addTearDown(() async {
        container.dispose();
        await box.close();
        await root.delete(recursive: true);
      });
      final manager = container.read(offlineProvider.notifier);
      await manager.ready;
      final missing = container.read(offlineProvider)[row.id]!;
      expect(missing.status, DownloadStatus.missing);
      await manager.progress(row.id, 45, false);
      expect(await row.manifest.exists(), isFalse);
      await row.save();
      await row.movie.writeAsBytes([1]);
      await manager.checkFiles();
      final restored = container.read(offlineProvider)[row.id]!;
      expect(restored.status, DownloadStatus.completed);
      expect(restored.localPositionTicks, 45);
      expect(restored.pending, isTrue);
      final previousDownload = OfflineRecord.decode(
        jsonEncode({
          ...row.toJson(index: true),
          'createdAt': '2000-01-01T00:00:00Z',
        }),
      );
      for (final stale in [
        missing,
        row.copyWith(status: DownloadStatus.downloading),
        previousDownload,
      ]) {
        await manager.remove(row.id, confirmed: stale);
        expect(container.read(offlineProvider)[row.id], same(restored));
        expect(box.containsKey(row.key), isTrue);
        expect(await row.movie.exists(), isTrue);
      }
      await manager.progress(row.id, 50, false);
      final saved = await row.load();
      expect(saved.localPositionTicks, 50);
      expect(saved.item.chapters.single.name, 'Intro');
      expect(saved.subtitles, row.subtitles);
      expect(saved.source.subtitleStreams.single.language, 'en');
      await manager.remove(row.id, confirmed: restored);
      expect(await row.movie.exists(), isFalse);
    },
  );

  test(
    'concurrent tasks reserve each other’s space and close before deletion',
    () async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>('offline', path: root.path);
      final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      publishCore('seal:test@127.0.0.1:${proxy.port}');
      final connected = Completer<void>();
      proxy.listen((request) {
        if (!connected.isCompleted) connected.complete();
        request.response.contentLength = 1024;
        request.response.write('partial response');
        unawaited(request.response.flush());
      });
      final source = MediaSourceInfo(id: 's', container: 'mp4', size: 1024);
      final client = stubClient(
        StubHttpAdapter(
          (_) => {
            'MediaSources': [source.toJson()],
          },
        ),
      );
      await box.put(prefDownloadSlots.key, 2);
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          accountClientProvider('a').overrideWithValue(client),
          diskProbeProvider.overrideWithValue(
            (_) async => const DiskSpace((512 << 20) + 1024),
          ),
        ],
      );
      final manager = container.read(offlineProvider.notifier);
      addTearDown(() async {
        await manager.pauseAll();
        container.dispose();
        client.close();
        publishCore(null);
        await proxy.close(force: true);
        await box.close();
        await root.delete(recursive: true);
      });
      OfflineRecord task(String id) => OfflineRecord.create(
        root: root.path,
        serverId: 'a',
        serverName: 'A',
        item: BaseItem(id: id, name: 'Title'),
        source: source,
      );
      final first = task('one'), second = task('two');
      final failed = Completer<OfflineRecord>();
      container.listen(offlineProvider, (_, rows) {
        final row = rows[second.id];
        if (!failed.isCompleted && row?.status == DownloadStatus.failed) {
          failed.complete(row);
        }
      });
      await manager.enqueue(first);
      await connected.future.timeout(const Duration(seconds: 5));
      final running = container.read(offlineProvider)[first.id]!;
      await manager.enqueue(second);
      expect(
        (await failed.future.timeout(const Duration(seconds: 5))).error,
        DownloadError.space,
      );
      await manager.pauseAll();
      expect(
        container.read(offlineProvider)[first.id]!.status,
        DownloadStatus.paused,
      );
      expect((await first.load()).bytes, await first.part.length());
      await manager.remove(first.id, confirmed: running);
      expect(await Directory(first.dir).exists(), isFalse);
      expect(box.containsKey(first.key), isFalse);
    },
  );

  for (final newer in [false, true]) {
    test(
      'restart, retry and deduplicate progress with newer remote = $newer',
      () async {
        final root = await Directory.systemTemp.createTemp();
        final box = await Hive.openBox<Object?>('offline', path: root.path);
        final row =
            OfflineRecord.create(
              root: root.path,
              serverId: 'a',
              serverName: 'A',
              item: BaseItem(id: 'x', name: 'X'),
              source: MediaSourceInfo(id: 's'),
            ).copyWith(
              status: DownloadStatus.completed,
              bytes: 1,
              expectedBytes: 1,
            );
        await row.save();
        await row.movie.writeAsBytes([1]);
        await box.put(row.key, jsonEncode(row.toJson(index: true)));
        var tries = 0, posts = 0;
        final client = stubClient(
          StubHttpAdapter((req) {
            if (req.method == 'GET') {
              if (++tries == 1) return (503, {});
              return {
                'Id': 'x',
                'Name': 'X',
                'UserData': {
                  'LastPlayedDate': newer
                      ? '2100-01-01T00:00:00Z'
                      : '2000-01-01T00:00:00Z',
                },
              };
            }
            expect(req.data['PositionTicks'], 1234);
            posts++;
            return {};
          }),
        );
        ProviderContainer open() => ProviderContainer(
          overrides: [
            stateBoxProvider.overrideWithValue(box),
            accountClientProvider('a').overrideWithValue(client),
          ],
        );
        var container = open();
        addTearDown(() async {
          container.dispose();
          client.close();
          publishCore(null);
          await box.close();
          await root.delete(recursive: true);
        });
        var manager = container.read(offlineProvider.notifier);
        await manager.ready;
        await manager.progress(row.id, 1234, false);
        container.dispose();
        container = open();
        manager = container.read(offlineProvider.notifier);
        await manager.ready;
        await manager.sync();
        expect(container.read(offlineProvider)[row.id]!.pending, isTrue);
        publishCore('seal:test@127.0.0.1:4555');
        await manager.sync();
        expect((await row.load()).pending, isTrue);
        await Future.wait([manager.sync(), manager.sync()]);
        await manager.sync();
        expect(tries, 2);
        expect(posts, newer ? 0 : 1);
        expect((await row.load()).pending, isFalse);
        expect(container.read(offlineProvider)[row.id]!.pending, isFalse);
        await row.movie.writeAsBytes([1, 2]);
        await manager.checkFiles();
        expect(
          container.read(offlineProvider)[row.id]!.status,
          DownloadStatus.missing,
        );
        await row.movie.writeAsBytes([1]);
        await manager.checkFiles();
        expect(
          container.read(offlineProvider)[row.id]!.status,
          DownloadStatus.completed,
        );
        await row.movie.delete();
        await manager.checkFiles();
        expect(
          container.read(offlineProvider)[row.id]!.status,
          DownloadStatus.missing,
        );
        await manager.remove(row.id);
        expect(box.containsKey(row.key), isFalse);
      },
    );
  }
}
