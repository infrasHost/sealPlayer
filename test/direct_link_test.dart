/// Direct-link playback (reference: strm直链播放 / 电视直播直链播放) and the
/// on-disk video cache (reference: 已缓存的视频将存入磁盘).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';

import 'support/fake_emby.dart';

MediaSourceInfo strmSource({String? directStreamUrl}) => MediaSourceInfo(
      id: 'source-1',
      container: 'strm',
      path: '/media/movie.strm',
      supportsDirectPlay: false,
      supportsDirectStream: true,
      directStreamUrl: directStreamUrl,
    );

void main() {
  test('a strm item follows its direct URL only when the switch is on', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = strmSource(directStreamUrl: 'https://cdn.example/movie.mkv');

    expect(source.isStrm, isTrue);

    final direct = client.buildStreamUrl(
      'item-1',
      source,
      preferDirectLink: true,
    );
    expect(direct, 'https://cdn.example/movie.mkv');

    final proxied = client.buildStreamUrl(
      'item-1',
      source,
      preferDirectLink: false,
    );
    expect(proxied, startsWith('http://example.test/Videos/item-1/stream?'));
    expect(proxied, isNot(contains('cdn.example')));
    expect(proxied, contains('Static=true'));
  });

  test('a normal item keeps its direct URL in both modes', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = MediaSourceInfo(
      id: 'source-1',
      container: 'mp4',
      path: '/media/movie.mp4',
      supportsDirectPlay: true,
      supportsDirectStream: true,
      directStreamUrl: 'https://cdn.example/movie.mp4',
    );
    expect(source.isStrm, isFalse);
    expect(
      client.buildStreamUrl('item-1', source, preferDirectLink: false),
      'https://cdn.example/movie.mp4',
    );
  });

  test('an ordinary library item is never rewritten to /emby or Static', () {
    // A 4K HDR mp4 failed to start and the URL was suspected. An A/B probe
    // with the release libmpv proved otherwise: a third-party player plays
    // this exact URL, five URL variants all returned 206 with Range, and the
    // stall came from ffmpeg's 128 KiB AVIO buffer (see troubleshooting.md).
    // Keep the server-supplied direct URL verbatim.
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = MediaSourceInfo(
      id: 'mediasource_68285',
      container: 'mp4',
      path: r'\\nas\movies\resident evil.mp4',
      supportsDirectPlay: true,
      supportsDirectStream: true,
      directStreamUrl:
          '/videos/68285/original.mp4?DeviceId=dev&MediaSourceId=mediasource_68285&api_key=tok',
    );
    final url = client.buildStreamUrl('68285', source);
    expect(url, startsWith('http://example.test/videos/68285/original.mp4?'));
    expect(url, isNot(contains('/emby/')));
    expect(url, isNot(contains('Static=')));
    expect(url, isNot(contains('Tag=')));
    expect(url, contains('MediaSourceId=mediasource_68285'));
  });

  test('a live channel plays the server stream file it opened', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = MediaSourceInfo(
      id: 'source-1',
      container: 'ts',
      supportsDirectPlay: false,
      supportsDirectStream: true,
      liveStreamId: 'live-1',
    );
    final url = client.liveStream('channel-1', source, direct: false).url;
    expect(
      url,
      startsWith(
        'http://example.test/LiveTv/LiveStreamFiles/live-1/stream.ts?',
      ),
    );
    expect(url, contains('api_key=token-1'));
  });

  test('a live channel without a live stream file uses the channel route', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = MediaSourceInfo(
      id: 'source-1',
      container: 'ts',
      supportsDirectPlay: false,
      supportsDirectStream: true,
    );
    final url = client.liveStream('channel-1', source, direct: false).url;
    expect(
      url,
      startsWith('http://example.test/LiveTv/Channels/channel-1/stream?'),
    );
  });
}
