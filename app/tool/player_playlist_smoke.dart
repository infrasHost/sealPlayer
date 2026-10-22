/// Dev tool: end-to-end check of the in-player playlist / auto-advance path.
///
/// Serves a short clip plus a tiny fake Emby (`/Shows/{id}/Episodes`,
/// `/Items/{id}/PlaybackInfo`) over loopback, launches the player with a
/// two-episode payload and expects, in order:
///   file-loaded (ep1) → item-changed(ep2) → file-loaded (ep2) → exit 0
/// which exercises: EOF detection, PlaybackInfo negotiation from C++, the
/// item-changed stdout event, and quit-at-end when no next episode exists.
///
/// Usage:
///   dart run tool/player_playlist_smoke.dart <sealPlayer-player.exe> <clip.mp4>
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/player/player_events.dart';
import 'package:sealplayer/player/player_launcher.dart';
import 'package:sealplayer/player/startup_payload.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln('Usage: dart run tool/player_playlist_smoke.dart '
        '<sealPlayer-player.exe> <clip.mp4>');
    exitCode = 64;
    return;
  }
  final player = File(args[0]).absolute;
  final media = File(args[1]).absolute;
  final mediaBytes = await media.readAsBytes();

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final base = 'http://${InternetAddress.loopbackIPv4.address}:${server.port}';
  // SMOKE_ROUTES=1 adds a second listener as an alternative server route.
  final altServer = Platform.environment['SMOKE_ROUTES'] == '1'
      ? await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      : null;
  final altBase = altServer == null
      ? null
      : 'http://${InternetAddress.loopbackIPv4.address}:${altServer.port}';
  final requests = <String>[];

  Map<String, Object?> episode(String id, int number) => {
        'Id': id,
        'Name': 'Episode $number',
        'Type': 'Episode',
        'SeriesId': 'series-1',
        'SeriesName': 'Smoke Show',
        'SeasonId': 'season-1',
        'ParentIndexNumber': 1,
        'IndexNumber': number,
        'RunTimeTicks': 40000000,
        'UserData': {'Played': false, 'PlayedPercentage': 0},
        'Chapters': [
          {'Name': 'Cold open', 'StartPositionTicks': 0},
          {'Name': 'Title card', 'StartPositionTicks': 15000000},
          {'MarkerType': 'IntroStart', 'StartPositionTicks': 10000000},
          {'MarkerType': 'IntroEnd', 'StartPositionTicks': 200000000},
        ],
      };

  Future<void> handle(HttpRequest request, String tag) async {
    final path = request.uri.path;
    requests.add('$tag${request.method} $path');
    try {
      if (path == '/clip.mp4') {
        _serveRange(request, mediaBytes);
      } else if (path == '/Shows/series-1/Episodes') {
        _json(request, {
          'Items': [episode('ep-1', 1), episode('ep-2', 2)],
          'TotalRecordCount': 2,
        });
      } else if (path.startsWith('/Items/') && path.endsWith('/PlaybackInfo')) {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        stdout.writeln('PLAYBACKINFO ${jsonEncode(body)}');
        _json(request, {
          'PlaySessionId': 'ps-${path.split('/')[2]}',
          'MediaSources': [
            {
              'Id': 'src-${path.split('/')[2]}',
              'Name': 'smoke',
              'Container': 'mp4',
              'SupportsDirectPlay': true,
              'SupportsDirectStream': true,
              // Relative like a real server, so it follows the route in use.
              'DirectStreamUrl': '/clip.mp4',
              'RunTimeTicks': 40000000,
              'MediaStreams': <Object?>[],
            },
          ],
        });
      } else {
        request.response.statusCode = 404;
      }
    } finally {
      await request.response.close();
    }
  }

  final serverSub = server.listen((request) => handle(request, ''));
  final altSub = altServer?.listen((request) => handle(request, 'alt:'));

  final launcher = PlayerLauncher(executablePath: player.path);
  final process = await launcher.launch(StartupPayload(
    playerConfig: PlayerConfig(
      embyServerUrl: base,
      embyUserId: 'smoke-user',
      accessToken: 'smoke-token',
      deviceId: 'sealplayer-playlist-smoke',
      deviceProfile: const {'MaxStreamingBitrate': 120000000},
      serverRoutes: [
        {'id': '', 'name': '', 'url': base},
        if (altBase != null) {'id': 'alt', 'name': 'Alt route', 'url': altBase},
      ],
      selectedRouteId: '',
    ),
    playbackData: PlaybackData(
      itemId: 'ep-1',
      mediaSourceId: 'src-ep-1',
      mediaSources: [
        MediaSourceInfo(
          id: 'src-ep-1',
          name: 'smoke 1080p',
          container: 'mp4',
          supportsDirectPlay: true,
          directStreamUrl: '/clip.mp4',
        ),
        MediaSourceInfo(
          id: 'src-ep-1-alt',
          name: 'smoke 4K',
          container: 'mp4',
          supportsDirectPlay: true,
          directStreamUrl: '/clip.mp4',
        ),
      ],
      title: 'Smoke Show · S01E01 Episode 1',
      item: episode('ep-1', 1),
      episodes: [episode('ep-1', 1)], // season list; player refreshes to 2
    ),
    playbackOptions: {
      'hardwareDecode': 'no',
      'rendererPreset': 'compatibility',
      'cacheMegabytes': 16,
      'cacheSeconds': 5,
      'language': 'en_US',
      'introSkipMode': 'showButton',
      // Optional shell accent colour (#AARRGGBB) for eyeballing the theme.
      if (Platform.environment['SMOKE_ACCENT'] case final accent?)
        'accentColor': accent,
      if (Platform.environment['SMOKE_FONTS_DIR'] case final fontsDir?)
        'subFontsDir': fontsDir,
      // SMOKE_LOG_DIR turns on the mpv debug log into that folder.
      if (Platform.environment['SMOKE_LOG_DIR'] case final logDir?) ...{
        'mpvLogEnabled': true,
        'logDir': logDir,
      },
    },
  ));

  final seen = <String>[];
  final sub = process.stdoutLines.listen((line) {
    stdout.writeln(line);
    final e = PlayerEvent.tryParse(line);
    if (e == null) return;
    if (e.kind == PlayerEventKind.fileLoaded) seen.add('file-loaded');
    if (e.kind == PlayerEventKind.itemChanged) {
      seen.add('item-changed:${e.itemId}:${e.playSessionId}');
    }
    if (e.kind == PlayerEventKind.routeChanged) {
      seen.add('route-changed:${e.routeId}');
    }
  });
  final errSub = process.stderrLines.listen(stderr.writeln);

  // SMOKE_TIMEOUT (seconds) stretches the wait when a long clip is used for
  // manual screenshots.
  final timeout = Duration(
      seconds: int.tryParse(Platform.environment['SMOKE_TIMEOUT'] ?? '') ?? 60);
  int code;
  try {
    code = await process.exitCode.timeout(timeout);
  } on TimeoutException {
    stderr.writeln(
        'SMOKE_FAILED: player did not exit within ${timeout.inSeconds}s');
    process.kill();
    code = -1;
  }
  await sub.cancel();
  await errSub.cancel();
  await serverSub.cancel();
  await altSub?.cancel();
  await server.close(force: true);
  await altServer?.close(force: true);

  stdout.writeln(
      'REQUESTS: ${requests.where((r) => !r.contains('clip')).join(' | ')}');
  stdout.writeln('EVENTS: ${seen.join(' -> ')}');
  final ok = code == 0 &&
      seen.length == 3 &&
      seen[0] == 'file-loaded' &&
      seen[1] == 'item-changed:ep-2:ps-ep-2' &&
      seen[2] == 'file-loaded' &&
      requests.contains('GET /Shows/series-1/Episodes') &&
      requests.contains('POST /Items/ep-2/PlaybackInfo');
  stdout.writeln(ok ? 'SMOKE_OK exit=$code' : 'SMOKE_FAILED exit=$code');
  exitCode = ok ? 0 : 1;
}

/// Byte-range aware media response (mpv probes mp4 with Range requests).
void _serveRange(HttpRequest request, List<int> bytes) {
  request.response.headers
    ..contentType = ContentType('video', 'mp4')
    ..set(HttpHeaders.acceptRangesHeader, 'bytes');
  var start = 0;
  var end = bytes.length - 1;
  final range = request.headers.value(HttpHeaders.rangeHeader);
  final match = range == null
      ? null
      : RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range.trim());
  if (match != null) {
    final s = int.tryParse(match.group(1) ?? '');
    final e = int.tryParse(match.group(2) ?? '');
    if (s != null) {
      start = s.clamp(0, bytes.length);
      end = (e ?? end).clamp(0, end);
    } else if (e != null) {
      start = bytes.length - e.clamp(0, bytes.length);
    }
    request.response
      ..statusCode = HttpStatus.partialContent
      ..headers.set(
          HttpHeaders.contentRangeHeader, 'bytes $start-$end/${bytes.length}');
  }
  final body = bytes.sublist(start, end + 1);
  request.response.contentLength = body.length;
  if (request.method != 'HEAD') request.response.add(body);
}

void _json(HttpRequest request, Object body) {
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
}
