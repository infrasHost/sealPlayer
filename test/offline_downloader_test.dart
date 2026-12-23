import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/emby/models/media_stream.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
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
  late DiskProbe probe;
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
    probe = (_) async => space;
    transfer = OfflineDownloader(
      () => (client: client, strmDirect: true),
      row,
      disk: (path) => probe(path),
      budget: DownloadBudget(() => 0),
      onChange: (r) => states.add(r.status),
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
    row = row.copyWith(
      source: MediaSourceInfo(
        id: 's',
        container: 'mp4',
        supportsDirectPlay: true,
        transcodingSubProtocol: 'hls',
        directStreamUrl: 'http://cdn.test/video',
      ),
    );
    respond = (r, res) {
      expect(row.movie.existsSync(), isFalse);
      expect(r.uri.path, '/Videos/x/stream.mp4');
      expect(r.uri.queryParameters['Static'], 'true');
      res.write(bytes);
    };
    final saved = await transfer.run();
    expect(states, contains(DownloadStatus.verifying));
    expect(saved.status, DownloadStatus.completed);
    expect(await row.movie.readAsString(), bytes);
    expect(await row.part.exists(), isFalse);
  });
  for (final direct in ['ftp://invalid.test/movie', 'http://cdn.test/link']) {
    test('bad STRM direct link $direct falls back to static', () async {
      row = row.copyWith(
        source: MediaSourceInfo(
          id: 's',
          container: 'strm',
          directStreamUrl: direct,
          size: 2,
        ),
      );
      respond = (r, res) {
        if (r.uri.host == 'cdn.test') {
          expect(r.headers.value('X-Emby-Token'), isNull);
          res.contentLength = 6;
          res.write('<html>');
          return;
        }
        expect(r.uri.queryParameters['Static'], 'true');
        expect(r.headers.value('Range'), isNull);
        res.write(bytes);
      };
      await transfer.run();
      expect(await row.movie.readAsString(), bytes);
      expect(requests, hasLength(direct.startsWith('ftp:') ? 1 : 2));
    });
  }
  test('expired STRM URL refreshes PlaybackInfo before fallback', () async {
    MediaSourceInfo strm(int id) => MediaSourceInfo(
      id: 's',
      container: 'strm',
      directStreamUrl: 'http://cdn.test/link$id',
    );
    row = row.copyWith(source: strm(1));
    respond = (r, res) {
      if (r.uri.path == '/link1') {
        row = row.copyWith(source: strm(2));
        res.statusCode = 410;
      } else {
        res.write(bytes);
      }
    };
    await transfer.run();
    expect(requests.map((r) => r.uri.path), ['/link1', '/link2']);
    expect(resolves, 2);
  });
  test(
    '416 discards stale inferred size and restarts with fresh info',
    () async {
      await row.part.writeAsString('old');
      transfer.record = row.copyWith(expectedBytes: 40, etag: '"old"');
      respond = (r, res) {
        if (resolves == 1) {
          res.statusCode = 416;
          return;
        }
        expect(r.headers.value('Range'), isNull);
        res.contentLength = bytes.length;
        res.write(bytes);
      };
      await transfer.run();
      expect(resolves, 2);
      expect(await row.movie.readAsString(), bytes);
    },
  );
  test('a changed validator discards the old inferred size', () async {
    await row.part.writeAsString('old');
    transfer.record = row.copyWith(expectedBytes: 40, etag: '"old"');
    respond = (r, res) {
      res.headers.set('ETag', '"new"');
      if (resolves == 1) {
        res.statusCode = 206;
        res.headers.set('Content-Range', 'bytes 3-35/36');
        res.write(bytes.substring(3));
        return;
      }
      expect(r.headers.value('Range'), isNull);
      res.write(bytes);
    };
    final saved = await transfer.run();
    expect(resolves, 2);
    expect(saved.expectedBytes, bytes.length);
    expect(await row.movie.readAsString(), bytes);
  });
  test('206 cannot append more bytes than its declared range', () async {
    await row.part.writeAsString('012');
    respond = (r, res) {
      if (resolves == 1) {
        res.statusCode = 206;
        res.headers.set('Content-Range', 'bytes 3-5/36');
        res.write('!' * 33);
        return;
      }
      res.write(bytes);
    };
    await transfer.run();
    expect(await row.movie.readAsString(), bytes);
  });
  test('capped 206 ranges retain the original strong validator', () async {
    await row.part.writeAsString('012');
    transfer.record = row.copyWith(etag: '"same"');
    respond = (r, res) {
      final first = requests.length == 1;
      expect(r.headers.value('If-Range'), '"same"');
      expect(r.headers.value('Range'), first ? 'bytes=3-' : 'bytes=6-');
      res.statusCode = 206;
      res.headers.set(
        'Content-Range',
        first ? 'bytes 3-5/36' : 'bytes 6-35/36',
      );
      res.write(first ? '345' : bytes.substring(6));
    };
    await transfer.run();
    expect(resolves, 1);
    expect(await row.movie.readAsString(), bytes);
  });
  test('short stream retries with its on-disk prefix', () async {
    row = row.copyWith(
      source: MediaSourceInfo(id: 's', size: bytes.length),
    );
    respond = (r, res) {
      if (resolves == 1) {
        res.write('012');
        return;
      }
      expect(r.headers.value('Range'), 'bytes=3-');
      res.statusCode = 206;
      res.headers.set('Content-Range', 'bytes 3-35/36');
      res.write(bytes.substring(3));
    };
    await transfer.run();
    expect(resolves, 2);
    expect(await row.movie.readAsString(), bytes);
  });
  test(
    'refresh without Size preserves the original size for short 200s',
    () async {
      transfer.record = row.copyWith(
        source: MediaSourceInfo(id: 's', container: 'mp4', size: bytes.length),
        expectedBytes: bytes.length,
      );
      respond = (r, res) {
        if (resolves == 1) {
          res.contentLength = 3;
          res.write('012');
          return;
        }
        expect(r.headers.value('Range'), 'bytes=3-');
        res.statusCode = 206;
        res.headers.set('Content-Range', 'bytes 3-35/36');
        res.write(bytes.substring(3));
      };
      final saved = await transfer.run();
      expect(resolves, 2);
      expect(saved.expectedBytes, bytes.length);
      expect(await row.movie.readAsString(), bytes);
    },
  );
  test('a disguised 206 body cannot corrupt the saved prefix', () async {
    await row.part.writeAsString('012');
    respond = (r, res) {
      res.statusCode = 206;
      res.headers.set('Content-Range', 'bytes 3-8/9');
      res.write('<html>');
    };
    await expectLater(transfer.run(), throwsA(DownloadError.invalid));
    expect(await row.part.readAsString(), '012');
    expect(transfer.record.expectedBytes, 0);
  });
  for (final partial in [true, false]) {
    test(
      'resume with ${partial ? 206 : 200} preserves exact content',
      () async {
        await row.part.writeAsString(bytes.substring(0, 6));
        transfer.record = row.copyWith(etag: '"same"');
        space = DiskSpace((512 << 20) + bytes.length - 6);
        respond = (r, res) {
          expect(r.headers.value('Range'), 'bytes=6-');
          expect(r.headers.value('If-Range'), '"same"');
          if (partial) {
            res.statusCode = 206;
            res.headers.set('Content-Range', 'bytes 6-35/36');
          } else {
            res.contentLength = bytes.length;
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
  for (final hot in [false, true]) {
    test(
      '${hot ? 'proxy selection' : 'core replacement'} resumes the on-disk prefix',
      () async {
        respond = (r, res) async {
          if (resolves == 1) {
            res.bufferOutput = false;
            res.add([48, 49, 50]);
            await res.flush();
            for (var i = 0; i < 100; i++) {
              if (await row.part.exists() && await row.part.length() == 3) {
                break;
              }
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
            if (hot) {
              publishRouteChange(
                const NetworkProfile(
                  NetworkMode.direct,
                  emby: NetworkRoute.subscription,
                ),
              );
            } else {
              publishCore('seal:changed@127.0.0.1:${proxy.port}');
            }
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
        expect(resolves, 2);
        expect(await row.movie.readAsString(), bytes);
      },
    );
  }
  test('a proxy change leaves direct Emby downloads connected', () async {
    respond = (r, res) {
      if (resolves == 1) {
        publishRouteChange(
          const NetworkProfile(
            NetworkMode.subscription,
            emby: NetworkRoute.direct,
          ),
        );
      }
      res.write(bytes);
    };
    await transfer.run();
    expect(resolves, 1);
    expect(states, isNot(contains(DownloadStatus.reconnecting)));
    expect(await row.movie.readAsString(), bytes);
  });
  test('pause wins over a pending reconnect', () async {
    await row.part.writeAsString('012');
    respond = (r, res) {
      publishRouteChange(const NetworkProfile(NetworkMode.subscription));
      transfer.cancel();
    };
    final saved = await transfer.run();
    expect(saved.status, DownloadStatus.paused);
    expect(saved.bytes, 3);
    expect(await row.part.readAsString(), '012');
    expect(resolves, 1);
  });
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
  test('chunked stream also respects the disk reserve', () async {
    space = const DiskSpace((512 << 20) + 8);
    await expectLater(transfer.run(), throwsA(DownloadError.space));
    expect(await row.movie.exists(), isFalse);
  });
  for (final peer in [false, true]) {
    test('chunked stream rechecks remaining space with peer = $peer', () async {
      const length = 5 << 20;
      var refreshed = false;
      probe = (_) async {
        final written = await row.part.exists() ? await row.part.length() : 0;
        if (written > 0) refreshed = true;
        final available = peer && refreshed ? 0 : length - written;
        return DiskSpace((512 << 20) + available);
      };
      respond = (r, res) => res.write('x' * length);
      if (peer) {
        await expectLater(transfer.run(), throwsA(DownloadError.space));
        expect(await row.movie.exists(), isFalse);
        expect(await row.part.length(), inExclusiveRange(0, length));
      } else {
        await transfer.run();
        expect(await row.movie.length(), length);
      }
      expect(refreshed, isTrue);
    });
  }
  test(
    'bad optional subtitle cannot block other subtitles or images',
    () async {
      row = transfer.record = OfflineRecord.create(
        root: root.path,
        serverId: row.serverId,
        serverName: row.serverName,
        item: row.item,
        source: MediaSourceInfo(
          id: 's',
          container: 'mp4',
          mediaStreams: [
            for (final index in [1, 2])
              MediaStream.fromJson({
                'Type': 'Subtitle',
                'Index': index,
                'IsExternal': true,
                'Codec': 'ass',
                if (index == 1) 'DeliveryUrl': 'ftp://invalid.test/sub',
              }),
          ],
        ),
      );
      respond = (r, res) {
        if (r.uri.path.endsWith('Stream.ass')) {
          res.write('[Script Info]');
        } else if (r.uri.path.endsWith('Backdrop')) {
          res.headers.contentType = ContentType.html;
          res.write('<html>');
        } else {
          res.write(bytes);
        }
      };
      final saved = await transfer.run();
      expect(saved.subtitles.keys, [2]);
      expect(await File(saved.subtitlePath(2)).readAsString(), '[Script Info]');
      expect(await saved.poster.exists(), isTrue);
      expect(await saved.backdrop.exists(), isFalse);
      expect(await saved.movie.readAsString(), bytes);
    },
  );
  test('token budget shares a live rate', () async {
    var rate = 1000;
    final budget = DownloadBudget(() => rate);
    final clock = Stopwatch()..start();
    await Future.wait([
      budget.take(120, CancelToken()),
      budget.take(120, CancelToken()),
    ]);
    expect(clock.elapsedMilliseconds, greaterThanOrEqualTo(220));
    final pending = budget.take(
      utf8.encode(bytes).length * 1000,
      CancelToken(),
    );
    rate = 0;
    await pending.timeout(const Duration(seconds: 1));
    rate = 8;
    await budget.take(1, CancelToken()).timeout(const Duration(seconds: 1));
  });
}
