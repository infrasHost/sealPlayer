import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/beacon/beacon.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';

import 'support/fake_emby.dart';

void main() {
  test(
    'legacy identity is verified once on demand and survives restart',
    () async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>('offline', path: root.path);
      const account = Server(
        id: 'local',
        name: 'A',
        userId: 'u',
        username: 'viewer',
        routes: [ServerRoute(name: '', url: 'http://example.test')],
      );
      final row = OfflineRecord.create(
        root: root.path,
        serverId: account.id,
        serverName: account.name,
        item: BaseItem(id: 'film', name: 'Film'),
        source: MediaSourceInfo(id: 'cut'),
      ).copyWith(status: DownloadStatus.completed);
      await row.save();
      await row.movie.writeAsBytes([1]);
      await box.put('servers', jsonEncode([account.toJson()]));
      await box.put(row.key, jsonEncode(row.toJson(index: true)));
      var version = 'other';
      final api = StubHttpAdapter((request) {
        if (request.path.endsWith('/Public')) return {'ServerId': 'native'};
        if (request.path.endsWith('/Users/u')) {
          return {'Id': 'u', 'ServerId': 'native'};
        }
        if (request.path.endsWith('/PlaybackInfo')) {
          return {
            'MediaSources': [
              {'Id': version},
            ],
          };
        }
        return {'Id': 'film', 'RunTimeTicks': 60000000};
      });
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          accountClientProvider.overrideWith(
            (_, _) => stubClient(api, userId: 'u'),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await box.close();
        await root.delete(recursive: true);
      });
      final manager = container.read(offlineProvider.notifier);
      await manager.ready;
      expect(api.requests, isEmpty);
      await expectLater(
        manager.roomDownload(account.id, media: null, selected: row),
        throwsA(isA<BeaconError>()),
      );
      expect((await row.load()).nativeId, isNull);
      version = 'cut';
      final copy = (await manager.roomDownload(
        account.id,
        media: null,
        selected: row,
      ))!;
      expect(copy.nativeId, 'native');
      expect(copy.runTimeTicks, 60000000);
      expect(copy.id, row.id);
      final count = api.requests.length;
      container.invalidate(offlineProvider);
      final restored = container.read(offlineProvider.notifier);
      final media = embyMedia('native', 'film', 'cut', duration: 6);
      expect(
        (await restored.roomDownload(account.id, media: media))?.nativeId,
        'native',
      );
      expect(api.requests, hasLength(count));
    },
  );

  test(
    'room matching honors identity, account, privacy and actual bytes',
    () async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>('offline', path: root.path);
      await box.put(
        'servers',
        jsonEncode([
          for (final id in ['alice', 'bob', 'private'])
            Server(
              id: id,
              name: 'Server',
              userId: id,
              username: id,
              isPrivate: id == 'private',
              nativeId: 'origin',
              routes: const [ServerRoute(name: '', url: 'http://example.test')],
            ).toJson(),
        ]),
      );
      Future<OfflineRecord> seed(
        String account,
        String version, {
        bool hidden = false,
        bool done = true,
      }) async {
        final copy =
            OfflineRecord.create(
              root: root.path,
              serverId: account,
              nativeId: 'origin',
              serverName: 'Server',
              isPrivate: hidden,
              item: BaseItem(
                id: 'episode',
                name: 'Film',
                seriesId: 'series',
                indexNumber: 2,
              ),
              source: MediaSourceInfo(
                id: version,
                runTimeTicks: 600000000,
                size: 3,
              ),
            ).copyWith(
              status: done ? DownloadStatus.completed : DownloadStatus.paused,
            );
        await copy.save();
        await (done ? copy.movie : copy.part).writeAsBytes([1, 2, 3]);
        await box.put(copy.key, jsonEncode(copy.toJson(index: true)));
        return copy;
      }

      final exact = await seed('alice', 'cut');
      final other = await seed('alice', 'alternate');
      await seed('alice', 'partial', done: false);
      await seed('bob', 'cut', hidden: true);
      await seed('private', 'cut');
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          accountClientProvider.overrideWith(
            (_, _) => throw StateError('unexpected Emby access'),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await box.close();
        await root.delete(recursive: true);
      });
      final manager = container.read(offlineProvider.notifier);
      final media = embyMedia('origin', 'episode', 'cut', duration: 60);
      expect((await manager.roomDownload('alice', media: media))?.id, exact.id);
      expect(manager.roomAccountAvailable('alice', 'origin'), isTrue);
      expect(manager.roomAccountAvailable('alice', 'different'), isFalse);
      expect(manager.roomAccountAvailable('private', 'origin'), isFalse);
      final stale = exact.copyWith(
        source: MediaSourceInfo(id: 'cut', runTimeTicks: 650000000),
      );
      await expectLater(
        manager.roomDownload(
          'alice',
          media: {...media, 'durationMs': 65000},
          selected: stale,
        ),
        throwsA(
          isA<BeaconError>().having((e) => e.code, 'code', 'stale_media'),
        ),
      );
      await stale.save();
      expect(await manager.roomDownload('alice', media: media), isNull);
      await exact.save();
      for (final change in [
        {'serverId': 'different'},
        {'itemId': 'different'},
        {'itemId': 'episode-3'},
        {'mediaSourceId': 'unknown'},
        {'mediaSourceId': 'partial'},
        {'durationMs': 0},
        {'durationMs': 65000},
        {'durationMs': null},
      ]) {
        expect(
          await manager.roomDownload('alice', media: {...media, ...change}),
          isNull,
        );
      }
      for (final id in ['bob', 'private', 'deleted']) {
        expect(await manager.roomDownload(id, media: media), isNull);
      }
      expect(
        (await manager.roomDownload(
          'alice',
          media: media,
          selected: other,
        ))?.id,
        other.id,
      );
      await expectLater(
        manager.roomDownload('bob', media: media, selected: other),
        throwsA(isA<BeaconError>()),
      );
      container.read(showPrivateServersProvider.notifier).set(true);
      expect(manager.roomAccountAvailable('private', 'origin'), isTrue);
      expect(
        (await manager.roomDownload('private', media: media))?.serverId,
        'private',
      );
      await exact.movie.writeAsBytes([1]);
      expect(await manager.roomDownload('alice', media: media), isNull);
      await exact.movie.delete();
      await expectLater(
        manager.roomDownload('alice', media: media, selected: exact),
        throwsA(isA<BeaconError>()),
      );
    },
  );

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
    'editing a note and then the server exit resumes with the latest client',
    () async {
      final root = await Directory.systemTemp.createTemp();
      final box = await Hive.openBox<Object?>('offline', path: root.path);
      final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      publishCore('seal:test@127.0.0.1:${proxy.port}');
      final container = ProviderContainer(
        overrides: [
          stateBoxProvider.overrideWithValue(box),
          deviceIdProvider.overrideWithValue('fixture'),
          initialTokensProvider.overrideWithValue({'a': 'fixture-token'}),
          diskProbeProvider.overrideWithValue(
            (_) async => const DiskSpace(1 << 40),
          ),
        ],
      );
      final manager = container.read(offlineProvider.notifier);
      addTearDown(() async {
        await manager.pauseAll();
        container.dispose();
        publishCore(null);
        await proxy.close(force: true);
        await box.close();
        await root.delete(recursive: true);
      });
      const server = Server(
        id: 'a',
        name: 'A',
        username: 'user',
        userId: 'user',
        routes: [ServerRoute(name: '', url: 'http://library.test')],
        routeOverride: NetworkRoute.direct,
      );
      final servers = container.read(serversProvider.notifier);
      await servers.put(server);
      final source = MediaSourceInfo(
        id: 's',
        container: 'strm',
        directStreamUrl: '/direct.mp4',
      );
      final row = OfflineRecord.create(
        root: root.path,
        serverId: server.id,
        serverName: server.name,
        item: BaseItem(id: 'film', name: 'Film'),
        source: source,
        withArtwork: false,
      );
      final finished = Completer<OfflineRecord>();
      container.listen(offlineProvider, (_, rows) {
        final current = rows[row.id];
        if (!finished.isCompleted &&
            current != null &&
            (current.done || current.status == DownloadStatus.failed)) {
          finished.complete(current);
        }
      });
      const bytes = '0123456789abcdefghijklmnopqrstuvwxyz';
      final requests = <HttpRequest>[];
      proxy.listen((request) async {
        requests.add(request);
        final res = request.response;
        await request.drain<void>();
        if (request.method == 'POST') {
          res.headers.contentType = ContentType.json;
          res.write(
            jsonEncode({
              'MediaSources': [source.toJson()],
            }),
          );
        } else {
          final offset = switch (request.headers.value('Range')) {
            null => 0,
            'bytes=3-' => 3,
            'bytes=6-' => 6,
            _ => throw StateError('unexpected resume offset'),
          };
          res.headers.set('ETag', '"same"');
          if (offset > 0) {
            res.statusCode = 206;
            res.headers.set('Content-Range', 'bytes $offset-35/36');
          }
          if (offset < 6) {
            // Leave the body open until the account changes.
            res.bufferOutput = false;
            res.add(bytes.codeUnits.sublist(offset, offset + 3));
            await res.flush();
            return;
          }
          res.write(bytes.substring(offset));
        }
        await res.close();
      });
      Future<void> waitForPrefix(int length) async {
        for (var i = 0; i < 500 && !finished.isCompleted; i++) {
          if (await row.part.exists() &&
              (await row.part.readAsBytes()).length == length) {
            return;
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        final status = container.read(offlineProvider)[row.id]?.status;
        fail(
          'Expected $length bytes before editing, got $status after '
          '${requests.map((r) => r.method)}',
        );
      }

      await manager.enqueue(row);
      await waitForPrefix(3);
      final edited = server.copyWith(note: 'Updated');
      await servers.put(edited);
      await waitForPrefix(6);
      await servers.put(
        edited.copyWith(
          routeOverride: NetworkRoute.subscription,
          proxyPrivate: true,
          strmDirect: true,
        ),
      );
      final saved = await finished.future.timeout(const Duration(seconds: 5));
      expect(saved.status, DownloadStatus.completed);
      expect(await row.movie.readAsString(), bytes);
      expect(requests.map((r) => r.method), [
        'POST',
        'GET',
        'POST',
        'GET',
        'POST',
        'GET',
      ]);
      for (final (i, request) in requests.indexed) {
        final user = i < 4 ? 'emby-direct' : 'emby-up-subscription';
        expect(
          request.headers.value('proxy-authorization'),
          'Basic ${base64Encode(utf8.encode('$user:test'))}',
        );
      }
      expect(requests.last.uri.path, '/direct.mp4');
      expect(requests.last.headers.value('Range'), 'bytes=6-');
      expect(requests.last.headers.value('If-Range'), '"same"');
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
