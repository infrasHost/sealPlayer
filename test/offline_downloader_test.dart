import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/features/offline/offline_downloader.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'support/fake_emby.dart';

void main() {
  late HttpServer proxy;
  late Directory root;
  late OfflineRecord row;
  late OfflineDownloader transfer;
  late List<DownloadStatus> states;
  late List<HttpRequest> requests;
  late int resolves;
  late DiskSpace space;
  const bytes = '0123456789abcdefghijklmnopqrstuvwxyz';
  late FutureOr<void> Function(HttpRequest request, HttpResponse response)
  respond;
  setUp(() async {
    proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    publishCore('seal:test@127.0.0.1:${proxy.port}');
    root = await Directory.systemTemp.createTemp();
    row = OfflineRecord.create(
      root: root.path,
      serverId: 'srv',
      serverName: 'Server',
      item: BaseItem(id: 'x', name: 'X'),
      source: MediaSourceInfo(id: 's', container: 'mp4'),
      withArtwork: false,
    );
    await row.save();
    resolves = 0;
    final client = stubClient(
      StubHttpAdapter((req) {
        expect(req.path, endsWith('/PlaybackInfo'));
        resolves++;
        return {
          'MediaSources': [row.source.toJson()],
        };
      }),
    );
    states = [];
    requests = [];
    space = const DiskSpace(1 << 40);
    transfer = OfflineDownloader(
      client,
      row,
      disk: (_) async => space,
      budget: DownloadBudget(() => 0),
      onChange: (r) => states.add(r.status),
      strmDirect: true,
    );
    respond = (req, res) => res.write(bytes);
    proxy.listen((r) async {
      requests.add(r);
      await respond(r, r.response);
      await r.response.close();
    });
    addTearDown(() async {
      client.close();
      await proxy.close(force: true);
      publishCore(null);
      await root.delete(recursive: true);
    });
  });
  test('static stream verifies before atomic rename', () async {
    respond = (r, res) {
      expect(row.movie.existsSync(), isFalse);
      expect(r.uri.queryParameters['Static'], 'true');
      res.write(bytes);
    };
    final saved = await transfer.run();
    expect(states, contains(DownloadStatus.verifying));
    expect(saved.status, DownloadStatus.completed);
    expect(await row.movie.readAsString(), bytes);
    expect(await row.part.exists(), isFalse);
  });
  for (final partial in [true, false]) {
    test(
      'resume with ${partial ? 206 : 200} preserves exact content',
      () async {
        await row.part.writeAsString(bytes.substring(0, 6));
        transfer.record = row.copyWith(etag: '"same"');
        respond = (r, res) {
          expect(r.headers.value('Range'), 'bytes=6-');
          expect(r.headers.value('If-Range'), '"same"');
          if (partial) {
            res.statusCode = 206;
            res.headers.set('Content-Range', 'bytes 6-35/36');
          }
          res.write(partial ? bytes.substring(6) : bytes);
        };
        await transfer.run();
        expect(await row.movie.readAsString(), bytes);
      },
    );
  }
  test(
    'expired cross-origin redirect re-resolves and retains only range headers',
    () async {
      await row.part.writeAsString('012');
      respond = (r, res) {
        if (r.uri.host == 'example.test') {
          expect(r.headers.value('X-Emby-Token'), 'token-1');
          res.statusCode = 302;
          res.headers.set('Location', 'http://cdn.test/link$resolves');
        } else {
          expect(r.headers.value('X-Emby-Token'), isNull);
          expect(r.headers.value('X-Emby-Authorization'), isNull);
          expect(r.headers.value('Authorization'), isNull);
          expect(r.headers.value('range'), 'bytes=3-');
          if (r.uri.path == '/link1') {
            res.statusCode = 403;
            return;
          }
          res.statusCode = 206;
          res.headers.set('Content-Range', 'bytes 3-35/36');
          res.write(bytes.substring(3));
        }
      };
      await transfer.run();
      expect(resolves, 2);
      expect(await row.movie.readAsString(), bytes);
      expect(await row.manifest.readAsString(), isNot(contains('cdn.test')));
    },
  );
  test(
    'core replacement closes a stream and resumes its on-disk prefix',
    () async {
      respond = (r, res) async {
        if (resolves == 1) {
          res.bufferOutput = false;
          res.add([48, 49, 50]);
          await res.flush();
          for (var i = 0; i < 100; i++) {
            if (await row.part.exists() && await row.part.length() == 3) break;
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          publishCore('seal:changed@127.0.0.1:${proxy.port}');
        } else {
          final offset = r.headers.value('Range');
          res.statusCode = 206;
          res.headers.set('Content-Range', 'bytes 3-35/36');
          res.write(bytes.substring(3));
          expect(offset, 'bytes=3-');
        }
      };
      await transfer.run();
      expect(states, contains(DownloadStatus.reconnecting));
      expect(await row.movie.readAsString(), bytes);
    },
  );
  for (final body in [
    '<!DOCTYPE html>',
    ' <html>',
    '{"error":"x"}',
    '#EXTM3U\n#EXTINF',
  ]) {
    test('reject disguised response $body', () async {
      respond = (req, res) => res.write(body);
      await expectLater(
        transfer.run(),
        throwsA(
          body.startsWith('#')
              ? DownloadError.unsupported
              : DownloadError.invalid,
        ),
      );
      expect(await row.movie.exists(), isFalse);
    });
  }
  test('reject HLS content type', () async {
    respond = (req, res) {
      res.headers.set('Content-Type', 'application/vnd.apple.mpegurl');
      res.write(bytes);
    };
    await expectLater(transfer.run(), throwsA(DownloadError.unsupported));
  });
  test('disk preflight stops video GET', () async {
    space = const DiskSpace(0);
    await expectLater(transfer.run(), throwsA(DownloadError.space));
    expect(requests, isEmpty);
  });
  test('token budget shares a live rate', () async {
    var rate = 1000;
    final budget = DownloadBudget(() => rate);
    final clock = Stopwatch()..start();
    await Future.wait([
      budget.take(120, CancelToken()),
      budget.take(120, CancelToken()),
    ]);
    expect(clock.elapsedMilliseconds, greaterThanOrEqualTo(220));
    rate = 0;
    await budget
        .take(utf8.encode(bytes).length * 1000, CancelToken())
        .timeout(const Duration(seconds: 1));
  });
}
