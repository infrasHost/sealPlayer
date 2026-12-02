// Offline guest only. No external services, file uploads, request logs or LAN listener.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

Future<void> main(List<String> args) async {
  final video = File.fromUri(
    File(Platform.resolvedExecutable).uri.resolve('clip.mp4'),
  );
  if (args.isNotEmpty || !video.existsSync()) {
    stderr.writeln('Place clip.mp4 next to the fixture executable.');
    exitCode = 2;
    return;
  }
  final token = base64Url.encode(
    List.generate(24, (_) => Random.secure().nextInt(256)),
  );
  final length = video.lengthSync();
  const ticks = 900000000; // The bundled test pattern is 90 seconds.
  const user = {'Id': 'guest', 'Name': 'Offline'};
  const view = {
    'Id': 'library',
    'Name': 'Offline library',
    'Type': 'CollectionFolder',
    'CollectionType': 'movies',
    'IsFolder': true,
  };
  final source = {
    'Id': 'source',
    'Container': 'mp4',
    'Size': length,
    'RunTimeTicks': ticks,
    'SupportsDirectPlay': true,
    'MediaStreams': [
      {
        'Index': 0,
        'Type': 'Video',
        'Codec': 'h264',
        'Width': 160,
        'Height': 90,
      },
      {'Index': 1, 'Type': 'Audio', 'Codec': 'aac', 'IsDefault': true},
    ],
  };
  final movie = {
    'Id': 'clip',
    'Name': 'Offline test pattern',
    'Type': 'Movie',
    'MediaType': 'Video',
    'RunTimeTicks': ticks,
    'MediaSources': [source],
    'UserData': {'Played': false},
  };
  Object items(List<Object> rows) => {
    'Items': rows,
    'TotalRecordCount': rows.length,
  };
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 18467);
  const host = '127.0.0.1:18467';
  stdout.writeln('READY http://$host | Offline | Ctrl+C to stop.');
  await server.forEach((r) async {
    final out = r.response;
    try {
      final method = r.method, path = r.uri.path;
      void json(Object data) {
        out.headers.contentType = ContentType.json;
        out.write(jsonEncode(data));
      }

      if (r.headers.value('host') != host ||
          r.headers['origin'] != null ||
          r.uri.hasAuthority) {
        out.statusCode = 403;
        return;
      }
      // Bound all input, including chunked bodies; never store or echo the request.
      final body = <int>[];
      await for (final chunk in r.timeout(const Duration(seconds: 5))) {
        if (body.length + chunk.length > 65536) {
          out.statusCode = 413;
          return;
        }
        body.addAll(chunk);
      }
      if (method == 'GET' && path == '/System/Info/Public') {
        json({
          'Id': 'offline-fixture',
          'ServerName': 'Offline fixture',
          'Version': '4.8.0.0',
        });
      } else if (method == 'POST' && path == '/Users/AuthenticateByName') {
        final form = jsonDecode(utf8.decode(body));
        if (form is! Map ||
            form['Username'] != user['Name'] ||
            form['Pw'] != '') {
          out.statusCode = 401;
          return;
        }
        json({
          'User': user,
          'ServerId': 'offline-fixture',
          'AccessToken': token,
        });
      } else if (r.headers.value('x-emby-token') != token &&
          !(path == '/Videos/clip/stream.mp4' &&
              r.uri.queryParameters['api_key'] == token)) {
        out.statusCode = 401;
      } else if (method == 'GET' && path == '/Users/guest') {
        json(user);
      } else if (method == 'GET' && path == '/Users/guest/Views') {
        json(items([view]));
      } else if (method == 'GET' && path == '/Users/guest/Items/library') {
        json(view);
      } else if (method == 'GET' && path == '/Users/guest/Items/Latest') {
        json([movie]);
      } else if (method == 'GET' && path == '/Users/guest/Items') {
        json(items([movie]));
      } else if (method == 'GET' && path == '/Users/guest/Items/clip') {
        json(movie);
      } else if (method == 'POST' && path == '/Items/clip/PlaybackInfo') {
        json({
          'MediaSources': [source],
          'PlaySessionId': 'offline-play',
        });
      } else if ((method == 'GET' || method == 'HEAD') &&
          path == '/Videos/clip/stream.mp4') {
        final raw = r.headers.value('range');
        final span = raw == null
            ? null
            : RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(raw);
        final start = span == null ? 0 : int.tryParse(span[1]!) ?? length;
        final end = span == null || span[2]!.isEmpty
            ? length - 1
            : min(int.tryParse(span[2]!) ?? -1, length - 1);
        if ((raw != null && span == null) || start > end) {
          out.statusCode = 416;
          out.headers.set('content-range', 'bytes */$length');
          return;
        }
        if (span != null) {
          out.statusCode = 206;
          out.headers.set('content-range', 'bytes $start-$end/$length');
        }
        out.headers.set('accept-ranges', 'bytes');
        out.headers.contentType = ContentType('video', 'mp4');
        out.contentLength = end - start + 1;
        if (method == 'GET') {
          await out.addStream(video.openRead(start, end + 1));
        }
      } else if (method == 'POST' &&
          (path == '/Sessions/Playing' ||
              path.startsWith('/Sessions/Playing/'))) {
        out.statusCode = 204;
      } else if (method == 'GET' &&
          const {
            '/Users/guest/Items/Resume',
            '/Shows/NextUp',
            '/Items/clip/Similar',
            '/Genres',
            '/Tags',
            '/Studios',
            '/Persons',
            '/LiveTv/Channels',
          }.contains(path)) {
        json(items([]));
      } else {
        out.statusCode = 404;
      }
    } on Object {
      try {
        out.statusCode = 400;
      } on Object {
        /* cancelled playback */
      }
    } finally {
      try {
        await out.close();
      } on Object {
        /* closed by player */
      }
    }
  });
}
