import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/player/hls_manifest.dart';

void main() {
  final base = Uri.parse('https://origin.example/show/master.m3u8');

  test('rewrites master playlist references and marks playlists', () {
    const text =
        '#EXTM3U\n'
        '#EXT-X-VERSION:7\n'
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English",URI="audio/en.m3u8"\n'
        '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="English",URI="subs/en.m3u8?x=1"\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO="aud",SUBTITLES="sub"\n'
        'low/index.m3u8\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=2000\n'
        'https://cdn.example/high/index.m3u8?token=a,b\n'
        '#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=300,URI="iframe.m3u8"\n'
        '#EXT-X-SESSION-DATA:DATA-ID="com.example",URI="session.json"';
    final calls = <(String, bool)>[];

    final rewritten = rewriteHls(text, base, (target, playlist) {
      calls.add((target.toString(), playlist));
      return 'h${calls.length}';
    });

    expect(calls, [
      ('https://origin.example/show/audio/en.m3u8', true),
      ('https://origin.example/show/subs/en.m3u8?x=1', true),
      ('https://origin.example/show/low/index.m3u8', true),
      ('https://cdn.example/high/index.m3u8?token=a,b', true),
      ('https://origin.example/show/iframe.m3u8', true),
      ('https://origin.example/show/session.json', false),
    ]);
    expect(
      rewritten,
      '#EXTM3U\n'
      '#EXT-X-VERSION:7\n'
      '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English",URI="h1"\n'
      '#EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="sub",NAME="English",URI="h2"\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO="aud",SUBTITLES="sub"\n'
      'h3\n'
      '#EXT-X-STREAM-INF:BANDWIDTH=2000\n'
      'h4\n'
      '#EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=300,URI="h5"\n'
      '#EXT-X-SESSION-DATA:DATA-ID="com.example",URI="h6"',
    );
  });

  test('rewrites a live media playlist without an end list', () {
    const text =
        '#EXTM3U\n'
        '#EXT-X-TARGETDURATION:6\n'
        '#EXT-X-MEDIA-SEQUENCE:10\n'
        '#EXT-X-KEY:METHOD=AES-128,URI="keys/k.bin?x=a,b",IV=0x01\n'
        '#EXT-X-MAP:URI="init.mp4",BYTERANGE="720@0"\n'
        '#EXTINF:6.0,\n'
        'seg/10.ts\n'
        '#EXT-X-BYTERANGE:100@0\n'
        '#EXTINF:6.0,\n'
        'https://cdn.example/seg/11.ts?token=a,b\n'
        '#EXT-X-PROGRAM-DATE-TIME:2026-01-01T00:00:00Z\n'
        '#EXTINF:6.0,title, with comma\n'
        '?offset=1\n'
        '# comment\n'
        '\n'
        '#EXT-X-PART:DURATION=1.0,URI="part/12.0.ts"\n'
        '#EXT-X-PRELOAD-HINT:TYPE=PART,URI="part/12.1.ts"\n'
        '#EXT-X-RENDITION-REPORT:URI="../other/live.m3u8"';
    final media = Uri.parse('https://origin.example/show/media/index.m3u8');
    final calls = <(String, bool)>[];

    final rewritten = rewriteHls(text, media, (target, playlist) {
      calls.add((target.toString(), playlist));
      return 'h${calls.length}';
    });

    expect(calls, [
      ('https://origin.example/show/media/keys/k.bin?x=a,b', false),
      ('https://origin.example/show/media/init.mp4', false),
      ('https://origin.example/show/media/seg/10.ts', false),
      ('https://cdn.example/seg/11.ts?token=a,b', false),
      ('https://origin.example/show/media/index.m3u8?offset=1', false),
      ('https://origin.example/show/media/part/12.0.ts', false),
      ('https://origin.example/show/media/part/12.1.ts', false),
      ('https://origin.example/show/other/live.m3u8', true),
    ]);
    expect(rewritten, contains('#EXT-X-MAP:URI="h2",BYTERANGE="720@0"'));
    expect(rewritten, contains('#EXT-X-KEY:METHOD=AES-128,URI="h1",IV=0x01'));
    expect(rewritten, contains('# comment\n\n'));
    expect(rewritten, isNot(contains('#EXT-X-ENDLIST')));
    expect(rewritten, isNot(contains('origin.example')));
    expect(rewritten, isNot(contains('cdn.example')));
  });

  test(
    'rejects nested asset lists and leaves value-only session data alone',
    () {
      const text =
          '#EXTM3U\n'
          '#EXT-X-DATERANGE:ID="ad",START-DATE="2026-01-01T00:00:00Z",'
          'X-ASSET-URI="ads/a.json",X-ASSET-LIST="ads/list.json"\n'
          '#EXT-X-SESSION-DATA:DATA-ID="com.example",VALUE="plain"\n'
          '#EXT-X-KEY:METHOD=NONE\n'
          '#EXT-X-MAP:URI="init.mp4"\n';
      final media = Uri.parse('https://origin.example/show/index.m3u8');
      final calls = <(String, bool)>[];

      expect(
        () => rewriteHls(text, media, (_, _) => 'h'),
        throwsA(isA<HlsFormatException>()),
      );
      final rewritten = rewriteHls(
        text
            .split('\n')
            .where((line) => !line.startsWith('#EXT-X-DATERANGE'))
            .join('\n'),
        media,
        (target, playlist) {
          calls.add((target.toString(), playlist));
          return 'h${calls.length}';
        },
      );
      expect(calls, [('https://origin.example/show/init.mp4', false)]);
      expect(rewritten, contains('VALUE="plain"'));
      expect(rewritten, contains('#EXT-X-KEY:METHOD=NONE'));
    },
  );

  test('keeps CRLF line endings', () {
    const text = '#EXTM3U\r\n#EXTINF:1.0,\r\na.ts\r\n';
    final media = Uri.parse('https://origin.example/show/index.m3u8');
    final rewritten = rewriteHls(text, media, (_, _) => 'h');
    expect(rewritten, '#EXTM3U\r\n#EXTINF:1.0,\r\nh\r\n');
  });

  group('rejects input it cannot express faithfully', () {
    final media = Uri.parse('https://origin.example/show/index.m3u8');
    final master = Uri.parse('https://origin.example/show/master.m3u8');

    void fails(String text, String message, [Uri? at]) {
      try {
        rewriteHls(text, at ?? media, (_, _) => 'h');
        fail('expected $message');
      } on HlsFormatException catch (error) {
        expect(error.message, message);
      }
    }

    test('non-HLS input', () {
      fails('', 'not an HLS playlist');
      fails('seg1.ts\nseg2.ts\n', 'not an HLS playlist');
      fails('#EXTINF:1.0,\na.ts\n', 'not an HLS playlist');
    });

    test('unknown or variable tags', () {
      fails('#EXTM3U\n#EXT-X-FOO:BAR=1\n', 'unsupported HLS tag');
      fails(
        '#EXTM3U\n#EXT-X-DEFINE:NAME="x",VALUE="y"\n',
        'unsupported HLS tag',
      );
      fails('#EXTM3U\n#EXT-X-CUE-OUT:30\n', 'unsupported HLS tag');
    });

    test('URI schemes, userinfo and fragments', () {
      fails(
        '#EXTM3U\n#EXTINF:1.0,\ndata:text/plain,x\n',
        'unsupported URI scheme',
      );
      fails(
        '#EXTM3U\n#EXTINF:1.0,\nhttps://user:pass@origin.example/a.ts\n',
        'unsupported URI userinfo',
      );
      fails('#EXTM3U\n#EXTINF:1.0,\na.ts#frag\n', 'unsupported URI fragment');
      fails(
        '#EXTM3U\n',
        'unsupported URI scheme',
        Uri.parse('file:///show/index.m3u8'),
      );
    });

    test('unsupported key modes', () {
      fails(
        '#EXTM3U\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI="k.bin"\n',
        'unsupported key method',
      );
      fails(
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k.bin",KEYFORMAT="com.apple"\n',
        'unsupported key format',
      );
      fails('#EXTM3U\n#EXT-X-KEY:METHOD=AES-128\n', 'missing URI attribute');
      fails(
        '#EXTM3U\n#EXT-X-KEY:METHOD=NONE,URI="k.bin"\n',
        'malformed HLS tag',
      );
    });

    test('media and attribute shapes', () {
      fails(
        '#EXTM3U\n#EXT-X-MEDIA:TYPE=CLOSED-CAPTIONS,GROUP-ID="cc",URI="cc.m3u8"\n',
        'malformed HLS tag',
      );
      fails('#EXTM3U\n#EXT-X-MAP:BYTERANGE="10@0"\n', 'missing URI attribute');
      fails(
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k.bin\n',
        'malformed HLS tag',
      );
      fails(
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k.bin",\n',
        'malformed HLS tag',
      );
      fails(
        '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k.bin",URI="x.bin"\n',
        'malformed HLS tag',
      );
    });

    test('master playlists need a URI after each stream info', () {
      fails(
        '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n#EXT-X-STREAM-INF:BANDWIDTH=2\n'
            'a.m3u8\n',
        'malformed HLS tag',
        master,
      );
      fails(
        '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\n',
        'malformed HLS tag',
        master,
      );
    });

    test('messages do not repeat the URI', () {
      try {
        rewriteHls(
          '#EXTM3U\n#EXTINF:1.0,\nhttps://secret.example/a.ts#x\n',
          media,
          (_, _) => 'h',
        );
        fail('expected an error');
      } on HlsFormatException catch (error) {
        expect(error.message, isNot(contains('secret.example')));
        expect(error.toString(), error.message);
      }
    });
  });
}
