/// Direct-link playback (reference: strm直链播放 / 电视直播直链播放) and the
/// on-disk video cache (reference: 已缓存的视频将存入磁盘).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';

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

  test('an ordinary item prefixes a same-server direct URL with /emby', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    MediaSourceInfo source(String direct) => MediaSourceInfo(
          id: 'source-1',
          container: 'mp4',
          path: '/media/movie.mp4',
          supportsDirectPlay: true,
          directStreamUrl: direct,
        );

    // Relative path, and a same-origin absolute URL, both get the prefix.
    expect(
      client.buildStreamUrl('item-1',
          source('/videos/68285/original.mp4?api_key=abc')),
      'http://example.test/emby/videos/68285/original.mp4?api_key=abc',
    );
    expect(
      client.buildStreamUrl('item-1',
          source('http://example.test/videos/68285/original.mp4')),
      'http://example.test/emby/videos/68285/original.mp4',
    );
  });

  test('without a direct URL the Static URL carries Tag=ETag', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = MediaSourceInfo(
      id: 'source-1',
      container: 'mp4',
      path: '/media/movie.mp4',
      supportsDirectPlay: true,
      etag: 'abc123',
    );
    final url = client.buildStreamUrl('item-1', source);
    expect(url, startsWith('http://example.test/Videos/item-1/stream.mp4?'));
    expect(url, contains('Static=true'));
    expect(url, contains('Tag=abc123'));
    expect(MediaSourceInfo.fromJson(source.toJson()).etag, 'abc123');

    final noTag = MediaSourceInfo(
        id: 'source-1', container: 'mp4', path: '/media/movie.mp4');
    expect(client.buildStreamUrl('item-1', noTag), isNot(contains('Tag=')));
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
    final url = client.buildLiveChannelStreamUrl('channel-1', source);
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
    final url = client.buildLiveChannelStreamUrl('channel-1', source);
    expect(
      url,
      startsWith('http://example.test/LiveTv/Channels/channel-1/stream?'),
    );
  });

  test('the new preferences survive a round trip', () {
    const prefs = PlayerPreferences(
      strmDirectLinkPlay: true,
      tvChannelDirectLinkPlay: true,
      diskCacheEnabled: true,
      diskCacheMegabytes: 2048,
    );
    final restored = PlayerPreferences.fromJson(prefs.toJson());
    expect(restored.strmDirectLinkPlay, isTrue);
    expect(restored.tvChannelDirectLinkPlay, isTrue);
    expect(restored.diskCacheEnabled, isTrue);
    expect(restored.diskCacheMegabytes, 2048);

    const network = NetworkPreferences(http2Enabled: false);
    expect(NetworkPreferences.fromJson(network.toJson()).http2Enabled, isFalse);
    expect(network.toJson()['http2Enabled'], isFalse);
  });

  test('the player payload carries the new options', () {
    const player = PlayerPreferences(
      strmDirectLinkPlay: true,
      tvChannelDirectLinkPlay: true,
      diskCacheEnabled: true,
      diskCacheMegabytes: 1024,
    );
    final options = player.toPlayerJson();
    expect(options['strmDirectLinkPlay'], isTrue);
    expect(options['tvChannelDirectLinkPlay'], isTrue);
    expect(options['diskCacheEnabled'], isTrue);
    expect(options['diskCacheMegabytes'], 1024);
  });

  test('our api_key is appended only to same-server direct links', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    MediaSourceInfo source(String url) => MediaSourceInfo(
          id: 'source-1',
          container: 'mp4',
          supportsDirectPlay: true,
          supportsDirectStream: true,
          directStreamUrl: url,
          addApiKeyToDirectStreamUrl: true,
        );

    // Explicit :80 is the normalized port of http://example.test -> same host.
    final sameHost = client.buildStreamUrl(
      'item-1',
      source('http://example.test:80/media/movie.mkv'),
      playSessionId: 'ps-9',
      startTimeTicks: 123,
    );
    expect(sameHost, contains('api_key=token-1'));
    expect(sameHost, contains('PlaySessionId=ps-9'));
    expect(sameHost, contains('StartTimeTicks=123'));

    // A different port is a different endpoint: no token.
    final otherPort = client.buildStreamUrl(
      'item-1',
      source('http://example.test:8096/media/movie.mkv'),
    );
    expect(otherPort, isNot(contains('token-1')));

    // A third-party CDN keeps its own api_key but never receives ours.
    final thirdParty = client.buildStreamUrl(
      'item-1',
      source('https://cdn.example/movie.mkv?api_key=cdn-key'),
    );
    expect(thirdParty, contains('api_key=cdn-key'));
    expect(thirdParty, isNot(contains('token-1')));
  });

  test('forceStatic ignores TranscodingUrl and always builds Static=true', () {
    final client = stubClient(StubHttpAdapter((_) => emptyItems()));
    final source = MediaSourceInfo(
      id: 'source-1',
      container: 'mkv',
      supportsDirectPlay: false,
      supportsDirectStream: false,
      supportsTranscoding: true,
      // A server-supplied transcode / HLS direct link must never be used when
      // the client forces the original file instead.
      directStreamUrl: 'https://cdn.example/hls/master.m3u8?token=x',
      transcodingUrl: '/Videos/item-1/master.m3u8?api_key=abc',
    );

    final url = client.buildStreamUrl(
      'item-1',
      source,
      preferDirectLink: false,
      forceStatic: true,
    );
    expect(url, startsWith('http://example.test/Videos/item-1/stream.mkv?'));
    expect(url, contains('Static=true'));
    expect(url, isNot(contains('master.m3u8')));
    // The third-party direct link is bypassed (and never gets our token);
    // the existing "same-server api_key" test above keeps covering that rule.
    expect(url, isNot(contains('cdn.example')));
    expect(url, contains('api_key=token-1'));
  });
}
