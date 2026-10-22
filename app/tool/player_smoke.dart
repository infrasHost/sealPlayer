import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/player/player_events.dart';
import 'package:sealplayer/player/player_launcher.dart';
import 'package:sealplayer/player/startup_payload.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln(
      'Usage: dart run tool/player_smoke.dart '
      '<sealPlayer-player.exe> <media.mp4> [disk] [strm]',
    );
    exitCode = 64;
    return;
  }
  // "disk": write the demuxer cache to disk (mpv cache-on-disk).
  // "strm": play the clip through a direct link of a .strm source.
  final diskCache = args.contains('disk');
  final strm = args.contains('strm');

  final player = File(args[0]).absolute;
  final media = File(args[1]).absolute;
  if (!await player.exists()) {
    stderr.writeln('Player not found: ${player.path}');
    exitCode = 66;
    return;
  }
  if (!await media.exists()) {
    stderr.writeln('Media not found: ${media.path}');
    exitCode = 66;
    return;
  }

  final cacheDir = await Directory.systemTemp.createTemp('sealplayer_smoke_');
  final mediaBytes = await media.readAsBytes();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final mediaUrl = Uri(
    scheme: 'http',
    host: InternetAddress.loopbackIPv4.address,
    port: server.port,
    path: '/smoke.mp4',
  );
  final serverSubscription = server.listen(
    (request) {
      unawaited(
        _serveMedia(request, mediaBytes).catchError((Object error) {
          stderr.writeln('HTTP response failed: $error');
        }),
      );
    },
  );

  PlayerProcess? process;
  StreamSubscription<String>? stdoutSubscription;
  StreamSubscription<String>? stderrSubscription;
  try {
    process = await PlayerLauncher(executablePath: player.path).launch(
      StartupPayload(
        playerConfig: PlayerConfig(
          // A different endpoint than the clip server: the Emby token must
          // not travel to it.
          embyServerUrl: '${mediaUrl.scheme}://${mediaUrl.host}:8096',
          embyUserId: 'smoke-user',
          accessToken: 'smoke-token',
          deviceId: 'sealplayer-package-smoke',
        ),
        playbackData: PlaybackData(
          itemId: 'smoke-item',
          mediaSourceId: 'smoke-source',
          mediaSources: [
            MediaSourceInfo(
              id: 'smoke-source',
              name: 'Local smoke source',
              container: strm ? 'strm' : 'mp4',
              path: strm ? '/media/smoke.strm' : '/media/smoke.mp4',
              supportsDirectPlay: !strm,
              supportsDirectStream: true,
              directStreamUrl: mediaUrl.toString(),
            ),
          ],
          title: 'SealPlayer package smoke test',
        ),
        playbackOptions: {
          'hardwareDecode': 'no',
          'rendererPreset': 'compatibility',
          'cacheMegabytes': 16,
          'cacheSeconds': 5,
          'startFullscreen': false,
          'language': 'en_US',
          if (diskCache) ...{
            'diskCacheEnabled': true,
            'diskCacheMegabytes': 64,
            'diskCacheDirectory': cacheDir.path,
          },
          if (strm) 'strmDirectLinkPlay': true,
        },
      ),
    );

    final loaded = Completer<void>();
    stdoutSubscription = process.stdoutLines.listen((line) {
      stdout.writeln(line);
      final event = PlayerEvent.tryParse(line);
      if (event?.kind == PlayerEventKind.fileLoaded && !loaded.isCompleted) {
        loaded.complete();
      } else if (event?.kind == PlayerEventKind.endFile &&
          !loaded.isCompleted) {
        loaded.completeError(
          StateError(
            'player ended before file-loaded: '
            '${event?.reason ?? 'unknown reason'} ${event?.raw}',
          ),
        );
      }
    });
    stderrSubscription = process.stderrLines.listen(stderr.writeln);
    unawaited(
      process.exitCode.then((code) {
        if (!loaded.isCompleted) {
          loaded.completeError(
            StateError('player exited before file-loaded with code $code'),
          );
        }
      }),
    );

    await loaded.future.timeout(const Duration(seconds: 30));
    await Future<void>.delayed(const Duration(seconds: 2));
    stdout.writeln('SMOKE_OK file-loaded received from pid ${process.pid}');
  } on TimeoutException {
    stderr.writeln('SMOKE_FAILED: player did not emit file-loaded in 30s');
    exitCode = 1;
  } catch (error, stackTrace) {
    stderr.writeln('SMOKE_FAILED: $error');
    stderr.writeln(stackTrace);
    exitCode = 1;
  } finally {
    process?.kill();
    if (process != null) {
      try {
        await process.exitCode.timeout(const Duration(seconds: 10));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
      }
    }
    await stdoutSubscription?.cancel();
    await stderrSubscription?.cancel();
    await serverSubscription.cancel();
    await server.close(force: true);
    if (diskCache) {
      final files = cacheDir
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => '${f.path} (${f.lengthSync()} bytes)')
          .toList();
      stdout.writeln('CACHE_FILES: ${files.join(', ')}');
      await cacheDir.delete(recursive: true);
    } else {
      await cacheDir.delete(recursive: true);
    }
  }
}

Future<void> _serveMedia(HttpRequest request, List<int> bytes) async {
  stdout.writeln(
    'HTTP ${request.method} ${request.uri.path} '
    'range=${request.headers.value(HttpHeaders.rangeHeader) ?? '-'} '
    'token=${request.headers.value('x-emby-token') ?? '-'}',
  );
  if (request.uri.path != '/smoke.mp4') {
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
    return;
  }

  request.response.headers
    ..contentType = ContentType('video', 'mp4')
    ..set(HttpHeaders.acceptRangesHeader, 'bytes');

  var start = 0;
  var end = bytes.length - 1;
  final range = request.headers.value(HttpHeaders.rangeHeader);
  if (range != null) {
    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range.trim());
    if (match != null) {
      final requestedStart = int.tryParse(match.group(1) ?? '');
      final requestedEnd = int.tryParse(match.group(2) ?? '');
      if (requestedStart != null) {
        start = min(requestedStart, bytes.length);
        end = min(requestedEnd ?? end, end);
      } else if (requestedEnd != null) {
        final suffixLength = min(requestedEnd, bytes.length);
        start = bytes.length - suffixLength;
      }
      if (start >= bytes.length || end < start) {
        request.response
          ..statusCode = HttpStatus.requestedRangeNotSatisfiable
          ..headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes */${bytes.length}',
          );
        await request.response.close();
        return;
      }
      request.response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/${bytes.length}',
        );
    }
  }

  final body = bytes.sublist(start, end + 1);
  request.response.contentLength = body.length;
  if (request.method != 'HEAD') request.response.add(body);
  await request.response.close();
  stdout.writeln(
    'HTTP ${request.response.statusCode} complete bytes=${body.length} '
    'range=$start-$end/${bytes.length}',
  );
}
