// Throwaway UI-evidence fixture: a loopback Emby lookalike with synthetic PNG artwork.
// Not part of the app; imported only by tool/ui1/main.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Optional controlled local media. Set `SEAL_FIXTURE_MEDIA` to a directory holding
/// `fixture.mp4`, `fixture.en.srt` and `fixture.zh.srt`; the first home movie then
/// serves detail, playback, video ranges and both subtitles. Unset keeps the old
/// artwork-only fixture.
class _Media {
  _Media(this.video, this.english, this.chinese, this.durationTicks);

  final File video;
  final File english;
  final File chinese;
  final int durationTicks;

  static _Media? fromEnvironment() {
    final dir = Platform.environment['SEAL_FIXTURE_MEDIA'];
    if (dir == null || dir.isEmpty) return null;
    final media = _Media(
      File('$dir/fixture.mp4'),
      File('$dir/fixture.en.srt'),
      File('$dir/fixture.zh.srt'),
      24 * 10000000,
    );
    final missing = [
      media.video,
      media.english,
      media.chinese,
    ].where((file) => !file.existsSync()).map((file) => file.path).toList();
    if (missing.isNotEmpty) {
      stderr.writeln(
        '[fake] SEAL_FIXTURE_MEDIA is missing ${missing.join(', ')}',
      );
      return null;
    }
    stdout.writeln('[fake] media fixture from $dir');
    return media;
  }
}

class FakeEmby {
  FakeEmby._(this.server, this.tag, this._media);

  final HttpServer server;

  /// Cache buster mixed into every image tag, so runs do not share cached files.
  final String tag;

  final _Media? _media;
  final Map<String, int> reports = {};
  final Map<String, int> hits = {};

  String get baseUrl => 'http://127.0.0.1:${server.port}';

  static Future<FakeEmby> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakeEmby._(
      server,
      DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      _Media.fromEnvironment(),
    );
    server.listen(fake._handle);
    stdout.writeln('[fake] listening on ${fake.baseUrl}');
    return fake;
  }

  Future<void> close() => server.close(force: true);

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    stdout.writeln('[fake] ${request.method} ${request.uri}');
    request.response.headers.set('cache-control', 'no-store');
    if (_media != null &&
        (path.startsWith('/Videos/hero-0/') || path.startsWith('/fixture/'))) {
      final name = path.split('/').last;
      hits.update(name, (n) => n + 1, ifAbsent: () => 1);
    }
    try {
      if (path.contains('/Images/')) {
        await _image(request, path);
      } else if (_media != null && path == '/Users/user-1/Items/hero-0') {
        _json(request, _fixtureItem());
      } else if (_media != null && path == '/Items/hero-0/PlaybackInfo') {
        _json(request, {
          'PlaySessionId': 'ui4-fixture',
          'MediaSources': [_fixtureSource()],
        });
      } else if (_media != null && path == '/Videos/hero-0/stream.mp4') {
        await _stream(request, _media.video);
      } else if (_media != null && path == '/fixture/fixture.en.srt') {
        await _stream(request, _media.english);
      } else if (_media != null && path == '/fixture/fixture.zh.srt') {
        await _stream(request, _media.chinese);
      } else if (_media != null && path.startsWith('/Sessions/Playing')) {
        final name = path.split('/').last;
        reports.update(name, (n) => n + 1, ifAbsent: () => 1);
        if (name == 'Stopped') {
          stdout.writeln('[fake] ${await utf8.decoder.bind(request).join()}');
        }
        _json(request, <String, Object?>{});
      } else if (path == '/Users/user-1/Views') {
        _json(request, {
          'Items': [
            _view('lib-movies', 'Movies', 'movies'),
            _view('lib-tv', 'TV Shows', 'tvshows'),
            _view('lib-docs', 'Documentaries', 'movies'),
          ],
          'TotalRecordCount': 3,
        });
      } else if (path.endsWith('/Items/Resume')) {
        _json(request, {
          'Items': [for (var i = 0; i < 6; i++) _resume(i)],
          'TotalRecordCount': 6,
        });
      } else if (path.endsWith('/Items/Latest')) {
        final library = request.uri.queryParameters['ParentId'] ?? 'lib-movies';
        _json(request, [for (var i = 0; i < 10; i++) _latest(library, i)]);
      } else if (path == '/Users/user-1/Items' &&
          request.uri.queryParameters['SearchTerm'] != null) {
        _json(request, {
          'Items': _search(request.uri.queryParameters['SearchTerm']!),
          'TotalRecordCount': 3,
        });
      } else if (path == '/Users/user-1/Items') {
        _json(request, {
          'Items': [for (var i = 0; i < 5; i++) _hero(i)],
          'TotalRecordCount': 5,
        });
      } else if (path == '/Users/user-1') {
        _json(request, {
          'Id': 'user-1',
          'Name': 'UI Evidence',
          'HasPassword': false,
        });
      } else if (path == '/System/Info/Public') {
        _json(request, {
          'Id': 'ui1-server',
          'ServerName': 'Seal Test Server',
          'Version': '4.9.0.0',
        });
      } else {
        _json(request, <String, Object?>{});
      }
    } on Object catch (error, stack) {
      stderr.writeln('[fake] $path failed: $error\n$stack');
      try {
        request.response.statusCode = 500;
        await request.response.close();
      } on Object {
        // Client went away.
      }
    }
  }

  void _json(HttpRequest request, Object? body) {
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    request.response.close();
  }

  Map<String, Object?> _view(String id, String name, String collection) => {
    'Id': id,
    'Name': name,
    'Type': 'CollectionFolder',
    'CollectionType': collection,
    'ImageTags': {},
  };

  String _imageTag(String id) => '$tag-$id';

  Map<String, Object?> _hero(int i) {
    final id = 'hero-$i';
    const names = [
      'Northwind',
      'Glass Harbor',
      'The Long Meridian',
      'Amber Static',
      'Cold Orchard',
    ];
    const genres = [
      ['Drama', 'Adventure'],
      ['Mystery', 'Thriller'],
      ['Science Fiction', 'Drama'],
      ['Documentary'],
      ['Crime', 'Drama'],
    ];
    return {
      'Id': id,
      'Name': names[i],
      'Type': i == 2 ? 'Series' : 'Movie',
      'Overview':
          'A synthetic home-page fixture. ${names[i]} follows a small crew '
          'through weather, work and one decision that cannot be taken back. '
          'This paragraph exists to exercise three lines of hero copy.',
      'ProductionYear': 2021 + i,
      'OfficialRating': i.isEven ? 'PG-13' : 'TV-MA',
      'CommunityRating': 7.2 + i / 10,
      'Genres': genres[i],
      'ImageTags': {'Primary': _imageTag(id)},
      'BackdropImageTags': [_imageTag('$id-backdrop')],
    };
  }

  Map<String, Object?> _resume(int i) {
    final id = 'resume-$i';
    final episode = i.isOdd;
    return {
      'Id': id,
      'Name': episode ? 'The Crossing' : 'Northwind',
      'Type': episode ? 'Episode' : 'Movie',
      if (episode) 'SeriesName': 'Glass Harbor',
      if (episode) 'SeriesId': 'hero-1',
      if (episode) 'IndexNumber': 2 + i,
      if (episode) 'ParentIndexNumber': 1,
      'ProductionYear': 2024,
      'UserData': {
        'PlayedPercentage': 12.0 + i * 9,
        'PlaybackPositionTicks': (300 + i * 170) * 10000000,
        'Played': false,
      },
      'ImageTags': {'Primary': _imageTag(id), 'Thumb': _imageTag('$id-thumb')},
      'BackdropImageTags': [_imageTag('$id-backdrop')],
    };
  }

  Map<String, Object?> _latest(String library, int i) {
    final id = '$library-$i';
    const names = [
      'Paper Lanterns',
      'A Quiet Signal',
      'Understory',
      'Blue Hour',
      'Field Notes',
      'Second Light',
      'The Salt Road',
      'Warm Geometry',
      'Low Country',
      'After the Rain',
    ];
    return {
      'Id': id,
      'Name': '${names[i]} ${library == 'lib-tv' ? 'S${1 + i % 3}' : ''}'
          .trim(),
      'Type': library == 'lib-tv' ? 'Series' : 'Movie',
      'ProductionYear': 2018 + i,
      'CommunityRating': 6.4 + i / 8,
      'Genres': [i.isEven ? 'Drama' : 'Documentary'],
      'ImageTags': {'Primary': _imageTag(id)},
      'BackdropImageTags': [_imageTag('$id-backdrop')],
    };
  }

  List<Map<String, Object?>> _search(String term) {
    final lower = term.toLowerCase();
    final hits = <Map<String, Object?>>[
      for (final (i, name) in const [
        'Glass Harbor',
        'Northwind',
        'Cold Orchard',
      ].indexed)
        if (name.toLowerCase().contains(lower))
          {
            'Id': 'search-$i',
            'Name': name,
            'Type': i == 1 ? 'Series' : 'Movie',
            'ProductionYear': 2022 + i,
            'ImageTags': {'Primary': _imageTag('search-$i')},
            'BackdropImageTags': [_imageTag('search-$i-backdrop')],
          },
    ];
    if ('ui evidence'.contains(lower) || lower.length < 3) {
      hits.add({
        'Id': 'person-1',
        'Name': 'UI Evidence',
        'Type': 'Person',
        'ImageTags': {'Primary': _imageTag('person-1')},
      });
    }
    return hits;
  }

  /// Detail of the one home item wired to [SEAL_FIXTURE_MEDIA].
  Map<String, Object?> _fixtureItem() => {
    'Id': 'hero-0',
    'Name': 'Northwind',
    'Type': 'Movie',
    'Overview':
        'Synthetic SDR fixture. A generated clip with two optional '
        'subtitles, served with byte ranges from the loopback fixture.',
    'ProductionYear': 2021,
    'OfficialRating': 'PG-13',
    'CommunityRating': 7.2,
    'Genres': const ['Drama', 'Adventure'],
    'RunTimeTicks': _media!.durationTicks,
    'ImageTags': {'Primary': _imageTag('hero-0')},
    'BackdropImageTags': [_imageTag('hero-0-backdrop')],
    'UserData': {'PlaybackPositionTicks': 0, 'Played': false},
    'MediaSources': [_fixtureSource()],
  };

  Map<String, Object?> _fixtureSource() => {
    'Id': 'fixture-source',
    'Name': 'Synthetic SDR',
    'Container': 'mp4',
    'Path': _media!.video.path,
    'RunTimeTicks': _media.durationTicks,
    'SupportsDirectPlay': true,
    'SupportsDirectStream': true,
    'SupportsTranscoding': false,
    'DefaultAudioStreamIndex': 1,
    'DefaultSubtitleStreamIndex': 2,
    'MediaStreams': [
      {
        'Index': 0,
        'Type': 'Video',
        'Codec': 'h264',
        'Profile': 'Main',
        'Width': 640,
        'Height': 360,
        'VideoRange': 'SDR',
        'IsDefault': true,
      },
      {
        'Index': 1,
        'Type': 'Audio',
        'Codec': 'aac',
        'Channels': 2,
        'Language': 'eng',
        'DisplayTitle': 'English AAC',
        'IsDefault': true,
      },
      {
        'Index': 2,
        'Type': 'Subtitle',
        'Codec': 'srt',
        'Language': 'eng',
        'DisplayTitle': 'English',
        'IsExternal': true,
        'DeliveryMethod': 'External',
        'DeliveryUrl': '/fixture/fixture.en.srt',
        'IsDefault': true,
      },
      {
        'Index': 3,
        'Type': 'Subtitle',
        'Codec': 'srt',
        'Language': 'zho',
        'DisplayTitle': '中文',
        'IsExternal': true,
        'DeliveryMethod': 'External',
        'DeliveryUrl': '/fixture/fixture.zh.srt',
      },
    ],
  };

  /// Serves a local file with single-range support, like a direct-play source.
  Future<void> _stream(HttpRequest request, File file) async {
    final total = await file.length();
    final raw = request.headers.value('range');
    final match = raw == null
        ? null
        : RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(raw);
    var start = match == null ? 0 : int.parse(match[1]!);
    var end = match == null || match[2]!.isEmpty
        ? total - 1
        : int.parse(match[2]!);
    if (end > total - 1) end = total - 1;
    final out = request.response;
    if (start > end) {
      out.statusCode = 416;
      out.headers.set('content-range', 'bytes */$total');
      await out.close();
      return;
    }
    out.headers.set('accept-ranges', 'bytes');
    out.headers.contentType = file.path.endsWith('.mp4')
        ? ContentType('video', 'mp4')
        : ContentType('text', 'plain', charset: 'utf-8');
    out.contentLength = end - start + 1;
    if (match != null) {
      out.statusCode = 206;
      out.headers.set('content-range', 'bytes $start-$end/$total');
    }
    if (request.method == 'HEAD') {
      await out.close();
      return;
    }
    await out.addStream(file.openRead(start, end + 1));
    await out.close();
  }

  Future<void> _image(HttpRequest request, String path) async {
    final last = path.split('/').last;
    final width = int.tryParse(request.uri.queryParameters['maxWidth'] ?? '');
    final (w, h) = switch (last) {
      'Backdrop' => (width?.clamp(320, 1280) ?? 960, 0),
      'Thumb' => (width?.clamp(240, 960) ?? 480, 0),
      'Logo' => (width?.clamp(160, 800) ?? 400, 0),
      _ => (width?.clamp(120, 600) ?? 300, 0),
    };
    final height = h == 0
        ? (last == 'Logo' ? (w / 3).round() : (w * 9 / 16).round())
        : h;
    final seed = path.hashCode ^ tag.hashCode;
    final bytes = _png(w, height, seed);
    request.response.headers.contentType = ContentType('image', 'png');
    request.response.contentLength = bytes.length;
    await request.response.addStream(Stream.value(bytes));
    await request.response.close();
  }
}

/// A deterministic gradient with diagonal bands and a soft centre light.
Uint8List _png(int width, int height, int seed) {
  final raw = BytesBuilder(copy: false);
  final rnd = seed & 0x7fffffff;
  final r = 40 + rnd % 130;
  final g = 45 + (rnd >> 7) % 120;
  final b = 65 + (rnd >> 13) % 150;
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // filter: none
    for (var x = 0; x < width; x++) {
      final t = (x / width + y / height) / 2;
      final band = ((x + y) ~/ 46).isEven ? 16 : 0;
      final dx = (x - width / 2) / width;
      final dy = (y - height / 2) / height;
      final light = (1 - (dx * dx + dy * dy) * 2.4).clamp(0.35, 1.15);
      raw.addByte(((r + t * 45 + band) * light).clamp(0, 255).round());
      raw.addByte(((g + t * 30 + band) * light).clamp(0, 255).round());
      raw.addByte(((b + t * 55 + band) * light).clamp(0, 255).round());
    }
  }
  final pixels = raw.takeBytes();
  final out = BytesBuilder(copy: false)
    ..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    out
      ..add(_be32(data.length))
      ..add(body)
      ..add(_be32(_crc32(body)));
  }

  final ihdr = BytesBuilder(copy: false)
    ..add(_be32(width))
    ..add(_be32(height))
    ..add([8, 2, 0, 0, 0]);
  chunk('IHDR', ihdr.takeBytes());
  chunk('IDAT', ZLibEncoder(level: 6).convert(pixels));
  chunk('IEND', const []);
  return out.takeBytes();
}

List<int> _be32(int value) => [
  (value >> 24) & 0xff,
  (value >> 16) & 0xff,
  (value >> 8) & 0xff,
  value & 0xff,
];

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) == 1 ? 0xedb88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> data) {
  var c = 0xffffffff;
  for (final byte in data) {
    c = _crcTable[(c ^ byte) & 0xff] ^ (c >> 8);
  }
  return (c ^ 0xffffffff) & 0xffffffff;
}
