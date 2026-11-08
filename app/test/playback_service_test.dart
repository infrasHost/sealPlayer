/// Drives [PlaybackService] end to end against a fake player process and a
/// recording Emby adapter: PlaybackInfo → launch → stdout events → Emby
/// reporting, including the in-player episode switch (`item-changed`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/emby/emby_auth.dart';
import 'package:sealplayer/emby/emby_client.dart';
import 'package:sealplayer/emby/models/base_item.dart';
import 'package:sealplayer/player/external_player.dart';
import 'package:sealplayer/player/playback_service.dart';
import 'package:sealplayer/player/player_launcher.dart';
import 'package:sealplayer/player/prepared_playback.dart';
import 'package:sealplayer/player/startup_payload.dart';

class _Call {
  _Call(this.method, this.path, this.body, this.query);
  final String method;
  final String path;
  final Map<String, dynamic>? body;
  final Map<String, dynamic> query;
}

class _EmbyAdapter implements HttpClientAdapter {
  final List<_Call> calls = [];

  /// Simulates a slow Emby server for playback reports. While a report is in
  /// flight the event dispatcher is busy, but the player's stdout pipe must
  /// still be drained (see the backpressure regression test below).
  Duration reportDelay = Duration.zero;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (reportDelay > Duration.zero &&
        options.path.startsWith('/Sessions/Playing')) {
      await Future<void>.delayed(reportDelay);
    }
    final data = options.data;
    calls.add(_Call(
      options.method,
      options.path,
      data is Map<String, dynamic> ? data : null,
      options.queryParameters,
    ));
    Object response = <String, Object?>{};
    if (options.path.endsWith('/PlaybackInfo')) {
      response = {
        'PlaySessionId': 'ps-1',
        'MediaSources': [
          {
            'Id': 'src-1',
            'Container': 'mkv',
            'SupportsDirectPlay': true,
            'SupportsDirectStream': true,
            'RunTimeTicks': 24000000000,
            'MediaStreams': [
              {'Index': 0, 'Type': 'Video'},
              {'Index': 1, 'Type': 'Audio'},
              {
                'Index': 2,
                'Type': 'Subtitle',
                'Codec': 'srt',
                'IsExternal': true,
                'DeliveryMethod': 'External',
                'DeliveryUrl': '/Videos/movie-1/src-1/Subtitles/2/Stream.srt',
              },
            ],
          },
        ],
      };
    }
    if (options.path.contains('/Subtitles/')) {
      return ResponseBody.fromBytes(
        Uint8List.fromList(utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nhi')),
        200,
      );
    } else if (options.path.contains('/Episodes')) {
      response = {
        'Items': [
          {'Id': 'ep-1', 'Name': 'One', 'Type': 'Episode', 'IndexNumber': 1},
          {'Id': 'ep-2', 'Name': 'Two', 'Type': 'Episode', 'IndexNumber': 2},
        ],
        'TotalRecordCount': 2,
      };
    }
    return ResponseBody.fromString(jsonEncode(response), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Answers PlaybackInfo with a live stream, the way a server does for a
/// live-TV channel.
class _LiveAdapter implements HttpClientAdapter {
  final List<_Call> calls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = options.data;
    calls.add(_Call(
      options.method,
      options.path,
      data is Map<String, dynamic> ? data : null,
      options.queryParameters,
    ));
    Object response = <String, Object?>{};
    if (options.path.endsWith('/PlaybackInfo')) {
      response = {
        'PlaySessionId': 'ps-live',
        'MediaSources': [
          {
            'Id': 'src-live',
            'Container': 'ts',
            'SupportsDirectPlay': false,
            'SupportsDirectStream': true,
            'DirectStreamUrl': 'http://tuner.example/live.ts',
            'LiveStreamId': 'live-1',
          },
        ],
      };
    }
    return ResponseBody.fromString(jsonEncode(response), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Answers PlaybackInfo with no media sources at all (what a server may do
/// when transcoding is disabled). Used to prove the failure is actionable.
class _NoSourcesAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(<String, Object?>{'MediaSources': <Object?>[]}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Answers PlaybackInfo with a source the server would normally transcode:
/// neither DirectPlay nor DirectStream is supported, only a TranscodingUrl
/// (and a direct HLS link). Used to prove we force Static=true instead.
class _TranscodeOnlyAdapter implements HttpClientAdapter {
  final List<_Call> calls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = options.data;
    calls.add(_Call(
      options.method,
      options.path,
      data is Map<String, dynamic> ? data : null,
      options.queryParameters,
    ));
    Object response = <String, Object?>{};
    if (options.path.endsWith('/PlaybackInfo')) {
      response = {
        'PlaySessionId': 'ps-static',
        'MediaSources': [
          {
            'Id': 'src-1',
            'Container': 'mkv',
            'SupportsDirectPlay': false,
            'SupportsDirectStream': false,
            'SupportsTranscoding': true,
            'DirectStreamUrl': 'https://cdn.example/hls/master.m3u8?token=x',
            'TranscodingUrl':
                '/Videos/movie-1/master.m3u8?api_key=abc&PlaySessionId=ps',
          },
        ],
      };
    }
    return ResponseBody.fromString(jsonEncode(response), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// Returns a scripted fake process instead of spawning the player.
class _FakeLauncher extends PlayerLauncher {
  _FakeLauncher() : super(executablePath: 'unused.exe');

  final stdout = StreamController<String>();
  final stderr = StreamController<String>();
  final exit = Completer<int>();
  final launched = Completer<StartupPayload>();
  StartupPayload? payload;

  @override
  Future<PlayerProcess> launch(StartupPayload payload) async {
    this.payload = payload;
    launched.complete(payload);
    return PlayerProcess.fake(
      stdoutLines: stdout.stream,
      stderrLines: stderr.stream,
      exitCode: exit.future,
    );
  }
}

EmbyClient _client(HttpClientAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local'));
  dio.httpClientAdapter = adapter;
  return EmbyClient(
    serverUrl: 'http://test.local',
    credentials: const EmbyCredentials(deviceId: 'dev')
        .copyWith(userId: 'u', token: 't'),
    dio: dio,
  );
}

String _ev(Map<String, Object?> json) => 'HILLS_MPV_EVENT:${jsonEncode(json)}';

/// Stands in for the spawned external player process.
class _FakeProcess implements Process {
  final out = StreamController<List<int>>();
  final exit = Completer<int>();

  @override
  Stream<List<int>> get stdout => out.stream;
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  Future<int> get exitCode => exit.future;
  @override
  int get pid => 4242;
  @override
  IOSink get stdin => throw UnimplementedError();
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!exit.isCompleted) exit.complete(-1);
    return true;
  }
}

BaseItem _channel() =>
    BaseItem(id: 'ch-1', name: 'News', type: 'TvChannel');

BaseItem _episode() => BaseItem(
      id: 'ep-1',
      name: 'One',
      type: 'Episode',
      seriesId: 'series-1',
      seasonId: 'season-1',
      seriesName: 'Show',
      indexNumber: 1,
      parentIndexNumber: 1,
    );

void main() {
  test('episode playback ships the season playlist and switches reporters',
      () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      preferences: () => const PlayerPreferences(
        preferredVersions: '4k',
        openSubtitlesApiKey: 'os-key',
        assrtToken: 'assrt-tok',
      ),
      accentColor: () => '#FFE91E63',
    );

    final resultFuture = service.play(_episode());
    final payload = await launcher.launched.future;
    // Never transcode: both prepare() and _resolvePlayback() PlaybackInfo
    // requests disable transcoding for ordinary media.
    final infoCalls =
        adapter.calls.where((c) => c.path.endsWith('/PlaybackInfo')).toList();
    expect(infoCalls.length, greaterThanOrEqualTo(2));
    for (final call in infoCalls) {
      expect(call.body?['EnableTranscoding'], isFalse);
    }
    expect(payload.playbackOptions['onlineSubtitles'], {
      'openSubtitlesApiKey': 'os-key',
      'assrtToken': 'assrt-tok',
    });
    expect(payload.playbackData.episodes.map((e) => e['Id']), ['ep-1', 'ep-2']);
    expect(payload.playerConfig.deviceProfile, isNotNull);
    expect(payload.playbackOptions['preferredVersions'], '4k');
    expect(payload.playbackOptions['accentColor'], '#FFE91E63');
    final episodesCall =
        adapter.calls.firstWhere((c) => c.path.contains('/Episodes'));
    expect(episodesCall.path, '/Shows/series-1/Episodes');
    expect(episodesCall.query['SeasonId'], 'season-1');

    // First item plays, then the player switches to ep-2 by itself.
    launcher.stdout
      ..add(_ev({'event': 'file-loaded', 'time_pos': 0}))
      ..add(_ev({'event': 'time-pos', 'time_pos': 5.0}))
      ..add(_ev({
        'event': 'item-changed',
        'item_id': 'ep-2',
        'media_source_id': 'src-2',
        'play_session_id': 'ps-2',
        'play_method': 'DirectPlay',
        'run_time_ticks': 12000000000,
      }))
      // Stale end-file of ep-1 arrives after the switch.
      ..add(_ev({'event': 'end-file', 'reason': 'stop', 'time_pos': 1400.0}))
      ..add(_ev({'event': 'file-loaded', 'time_pos': 0}))
      ..add(_ev({'event': 'end-file', 'reason': 'eof', 'time_pos': 1190.0}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    final result = await resultFuture;
    expect(result.ok, isTrue);

    final reports = adapter.calls
        .where((c) => c.path.startsWith('/Sessions/Playing'))
        .map((c) => '${c.path} ${c.body?['ItemId']} ${c.body?['PlaySessionId']}'
            '${c.path.endsWith('Stopped') ? ' ${c.body?['PositionTicks']}' : ''}')
        .toList();
    expect(reports, [
      '/Sessions/Playing ep-1 ps-1',
      // item-changed closes ep-1 at its last known position (5s)...
      '/Sessions/Playing/Stopped ep-1 ps-1 50000000',
      // ...the stale end-file of ep-1 is ignored, and ep-2 gets its own
      // Start / Stopped pair.
      '/Sessions/Playing ep-2 ps-2',
      '/Sessions/Playing/Stopped ep-2 ps-2 11900000000',
    ]);
  });

  test('a finished playback reports how much was watched', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final finished = <PlaybackFinishInfo>[];
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
    )..onPlaybackFinished = (info) async => finished.add(info);

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    launcher.stdout
      ..add(_ev({'event': 'file-loaded', 'time_pos': 0}))
      ..add(_ev({'event': 'time-pos', 'time_pos': 2300.0}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;

    expect(finished, hasLength(1));
    expect(finished.single.itemId, 'ep-1');
    expect(finished.single.item?.id, 'ep-1');
    // The fake source runs 2400 s, the last position was 2300 s.
    expect(finished.single.watchedFraction, closeTo(2300 / 2400, 0.001));
  });

  test('the item the player switched away from is reported as finished',
      () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final finished = <PlaybackFinishInfo>[];
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
    )..onPlaybackFinished = (info) async => finished.add(info);

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    launcher.stdout
      ..add(_ev({'event': 'file-loaded', 'time_pos': 0}))
      ..add(_ev({'event': 'time-pos', 'time_pos': 2400.0}))
      ..add(_ev({
        'event': 'item-changed',
        'item_id': 'ep-2',
        'media_source_id': 'src-2',
        'play_session_id': 'ps-2',
        'play_method': 'DirectPlay',
        'run_time_ticks': 12000000000,
      }));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;

    expect(finished, hasLength(2));
    // The episode the player left is fully watched...
    expect(finished.first.itemId, 'ep-1');
    expect(finished.first.item?.id, 'ep-1');
    expect(finished.first.watchedFraction, closeTo(1.0, 0.001));
    // ...the one it switched to is not (the shell looks its ids up).
    expect(finished.last.itemId, 'ep-2');
    expect(finished.last.item, isNull);
    expect(finished.last.watchedFraction, 0);
  });

  test('the user mpv.conf rides along in the payload', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      mpvConfigPath: () async => 'C:/sealPlayer/config/mpv.conf',
    );

    final resultFuture = service.play(_episode());
    final payload = await launcher.launched.future;
    expect(payload.playbackOptions['mpvConfig'],
        'C:/sealPlayer/config/mpv.conf');
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;
  });

  test('without a config file the payload carries no mpv.conf', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      mpvConfigPath: () async => '',
    );

    final resultFuture = service.play(_episode());
    final payload = await launcher.launched.future;
    expect(payload.playbackOptions.containsKey('mpvConfig'), isFalse);
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;
  });

  test('movies do not request episodes or ship a playlist', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service =
        PlaybackService(client: _client(adapter), launcher: launcher);

    final resultFuture =
        service.play(BaseItem(id: 'movie-1', name: 'Film', type: 'Movie'));
    final payload = await launcher.launched.future;
    expect(payload.playbackData.episodes, isEmpty);
    expect(adapter.calls.where((c) => c.path.contains('/Episodes')), isEmpty);
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;
  });

  test('server routes ride along and route-changed is surfaced', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final routes = [
      {'id': '', 'name': '', 'url': 'http://test.local'},
      {'id': 'lan', 'name': 'LAN', 'url': 'http://10.0.0.2:8096'},
    ];
    final switched = <String>[];
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      serverRoutes: () => routes,
      activeRouteId: () => '',
    )..onRouteChanged = (id, url) => switched.add('$id $url');

    final resultFuture =
        service.play(BaseItem(id: 'movie-1', name: 'Film', type: 'Movie'));
    final payload = await launcher.launched.future;
    expect(payload.playerConfig.toJson()['serverRoutes'], routes);
    expect(payload.playerConfig.toJson()['selectedRouteId'], '');

    launcher.stdout
      ..add(_ev({'event': 'file-loaded', 'time_pos': 0}))
      ..add(_ev({
        'event': 'route-changed',
        'route_id': 'lan',
        'url': 'http://10.0.0.2:8096',
      }));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(switched, ['lan http://10.0.0.2:8096']);
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;
  });

  test('a single route is not advertised to the player', () {
    final config = const PlayerConfig(
      embyServerUrl: 'http://a',
      embyUserId: 'u',
      accessToken: 't',
      deviceId: 'd',
      serverRoutes: [
        {'id': '', 'name': '', 'url': 'http://a'},
      ],
    ).toJson();
    expect(config.containsKey('serverRoutes'), isFalse);
  });

  test('external mpv gets the reporter script, tracks and drives reporting',
      () async {
    final adapter = _EmbyAdapter();
    final dir = await Directory.systemTemp.createTemp('seal-ext-');
    addTearDown(() => dir.delete(recursive: true));
    final process = _FakeProcess();
    String? exe;
    List<String>? args;
    final launched = Completer<void>();
    final launcher = ExternalPlayerLauncher(
      tempDir: dir,
      loadReporterScript: () async => '-- reporter',
      startProcess: (e, a) async {
        exe = e;
        args = a;
        launched.complete();
        return process;
      },
    );
    final service = PlaybackService(
      client: _client(adapter),
      launcher: _FakeLauncher(),
      externalLauncher: launcher,
      externalPreferences: () => const ExternalPlayerPreferences(
        mpvEnabled: true,
        mpvPath: r'D:\mpv\mpv.exe',
      ),
      networkPreferences: () =>
          const NetworkPreferences(httpProxy: 'http://127.0.0.1:7890'),
    );
    final item = BaseItem(
      id: 'movie-1',
      name: 'Film',
      type: 'Movie',
      userData: UserItemData.fromJson({'PlaybackPositionTicks': 600000000}),
    );
    final prepared = await service.prepare(item);
    final resultFuture = service.playExternal(
      prepared,
      selection: const PlaybackSelection(
        mediaSourceId: 'src-1',
        audioStreamIndex: 1,
        subtitleStreamIndex: 2,
      ),
      kind: ExternalPlayerKind.mpv,
    );
    await launched.future;
    expect(exe, r'D:\mpv\mpv.exe');
    expect(args, isNotNull);
    expect(args, contains('--force-media-title=Film'));
    expect(args, contains('--start=60.000'));
    expect(args, contains('--aid=1'));
    // External subtitle: loads after the (zero) embedded ones and is fetched
    // by URL with the token.
    expect(args, contains('--sid=1'));
    expect(
      args!.where((a) => a.startsWith('--sub-file=http://test.local/Videos/'
          'movie-1/src-1/Subtitles/2/Stream.srt')),
      hasLength(1),
    );
    expect(args, contains('--http-proxy=http://127.0.0.1:7890'));
    final script = args!.singleWhere((a) => a.startsWith('--script='));
    expect(File(script.substring('--script='.length)).readAsStringSync(),
        '-- reporter');
    expect(
        args!.last, startsWith('http://test.local/Videos/movie-1/stream.mkv'));
    expect(args!.last, contains('api_key=t'));

    process.out
      ..add(utf8.encode('${_ev({'event': 'file-loaded', 'time_pos': 60.0})}\n'))
      ..add(utf8.encode('${_ev({'event': 'pause', 'paused': true})}\n'))
      ..add(utf8.encode('${_ev({
            'event': 'end-file',
            'reason': 'quit',
            'time_pos': 95.0
          })}\n'));
    await process.out.close();
    // The reporter drains the buffered events before the exit is observed.
    while (!adapter.calls.any((c) => c.path.endsWith('/Playing/Stopped'))) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    process.exit.complete(0);
    final result = await resultFuture;
    expect(result.ok, isTrue);

    final reports = adapter.calls
        .where((c) => c.path.startsWith('/Sessions/Playing'))
        .map((c) => '${c.path}'
            '${c.path.endsWith('Stopped') ? ' ${c.body?['PositionTicks']}' : ''}')
        .toList();
    expect(reports, [
      '/Sessions/Playing',
      '/Sessions/Playing/Progress',
      '/Sessions/Playing/Stopped 950000000',
    ]);
    expect(adapter.calls.first.path, endsWith('/PlaybackInfo'));
  });

  test('never transcode: no media sources fails with an actionable message',
      () async {
    final service = PlaybackService(
      client: _client(_NoSourcesAdapter()),
      launcher: _FakeLauncher(),
    );
    final item = BaseItem(id: 'movie-1', name: 'Film', type: 'Movie');

    await expectLater(
      service.prepare(item),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          allOf(
            contains('transcoding is disabled'),
            contains('direct-play permission'),
          ),
        ),
      ),
    );
  });

  test('never transcode: a source without direct support forces Static=true',
      () async {
    final adapter = _TranscodeOnlyAdapter();
    final dir = await Directory.systemTemp.createTemp('seal-static-');
    addTearDown(() => dir.delete(recursive: true));
    final process = _FakeProcess();
    List<String>? args;
    final launched = Completer<void>();
    final launcher = ExternalPlayerLauncher(
      tempDir: dir,
      loadReporterScript: () async => '-- reporter',
      startProcess: (e, a) async {
        args = a;
        launched.complete();
        return process;
      },
    );
    final service = PlaybackService(
      client: _client(adapter),
      launcher: _FakeLauncher(),
      externalLauncher: launcher,
      externalPreferences: () => const ExternalPlayerPreferences(
        mpvEnabled: true,
        mpvPath: r'D:\mpv\mpv.exe',
      ),
      networkPreferences: () =>
          const NetworkPreferences(httpProxy: 'http://127.0.0.1:7890'),
    );
    final item = BaseItem(id: 'movie-1', name: 'Film', type: 'Movie');
    final prepared = await service.prepare(item);
    final resultFuture = service.playExternal(
      prepared,
      selection: const PlaybackSelection(mediaSourceId: 'src-1'),
    );
    await launched.future;

    // The server's transcode / HLS direct URLs are ignored: we pull the
    // original file bytes with Static=true instead.
    final url = args!.last;
    expect(url, contains('Static=true'));
    expect(url, isNot(contains('master.m3u8')));
    expect(url, isNot(contains('cdn.example')));
    expect(url, startsWith('http://test.local/Videos/movie-1/stream.mkv'));

    // Both PlaybackInfo requests (prepare + resolve) ask never to transcode.
    final infoCalls =
        adapter.calls.where((c) => c.path.endsWith('/PlaybackInfo')).toList();
    expect(infoCalls.length, greaterThanOrEqualTo(2));
    for (final call in infoCalls) {
      expect(call.body?['EnableTranscoding'], isFalse);
    }

    process.out
      ..add(utf8.encode('${_ev({'event': 'file-loaded', 'time_pos': 0})}\n'))
      ..add(utf8.encode('${_ev({'event': 'pause', 'paused': true})}\n'))
      ..add(utf8.encode('${_ev({
            'event': 'end-file',
            'reason': 'quit',
            'time_pos': 0.0
          })}\n'));
    await process.out.close();
    // The reporter drains the buffered events before the exit is observed.
    while (!adapter.calls.any((c) => c.path.endsWith('/Playing/Stopped'))) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    process.exit.complete(0);
    final result = await resultFuture;
    expect(result.ok, isTrue);
  });

  test('a live channel opens one live stream and keeps its direct link',
      () async {
    final adapter = _LiveAdapter();
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      preferences: () =>
          const PlayerPreferences(tvChannelDirectLinkPlay: true),
    );

    final resultFuture = service.play(_channel());
    final payload = await launcher.launched.future;

    // The server is asked to open the live stream exactly once.
    final infoCalls =
        adapter.calls.where((c) => c.path.endsWith('/PlaybackInfo'));
    expect(infoCalls.length, 1);
    expect(infoCalls.single.body?['AutoOpenLiveStream'], isTrue);
    expect(infoCalls.single.body?['IsPlayback'], isTrue);
    // Boundary regression: live TV keeps transcoding explicitly enabled even
    // though the request default is now false.
    expect(infoCalls.single.body?['EnableTranscoding'], isTrue);

    // The media source carries the direct link of the channel.
    final source = payload.playbackData.mediaSources.single;
    expect(source.directStreamUrl, 'http://tuner.example/live.ts');
    expect(source.liveStreamId, 'live-1');
    expect(payload.playbackOptions['tvChannelDirectLinkPlay'], isTrue);
    // A channel has no episode list.
    expect(payload.playbackData.episodes, isEmpty);

    launcher.stdout.add(_ev({'event': 'file-loaded', 'time_pos': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    final result = await resultFuture;
    expect(result.ok, isTrue);

    final reports = adapter.calls
        .where((c) => c.path.startsWith('/Sessions/Playing'))
        .map((c) => '${c.path} ${c.body?['ItemId']} ${c.body?['PlaySessionId']}')
        .toList();
    expect(reports.first, '/Sessions/Playing ch-1 ps-live');
  });

  test('updateClient routes in-flight reports through the new client',
      () async {
    final oldAdapter = _EmbyAdapter();
    final newAdapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service =
        PlaybackService(client: _client(oldAdapter), launcher: launcher);

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    launcher.stdout.add(_ev({'event': 'file-loaded', 'time_pos': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    // Simulate a route / network switch while the session is running.
    service.updateClient(_client(newAdapter));
    launcher.stdout.add(_ev({'event': 'seek', 'time_pos': 42.0}));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    await resultFuture;

    final oldReports = oldAdapter.calls
        .where((c) => c.path.startsWith('/Sessions/Playing'))
        .map((c) => c.path)
        .toList();
    final newReports = newAdapter.calls
        .where((c) => c.path.startsWith('/Sessions/Playing'))
        .map((c) => c.path)
        .toList();
    // Only the Start went to the old client; Progress + final Stopped go new.
    expect(oldReports, ['/Sessions/Playing']);
    expect(newReports, contains('/Sessions/Playing/Progress'));
    expect(newReports, contains('/Sessions/Playing/Stopped'));
  });

  test('stderr keeps only the most recent 200 lines', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service =
        PlaybackService(client: _client(adapter), launcher: launcher);

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    for (var i = 0; i < 250; i++) {
      launcher.stderr.add('line-$i');
    }
    await launcher.stderr.close();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    final result = await resultFuture;

    final lines = result.stderr.split('\n');
    expect(lines, hasLength(200));
    expect(lines.first, 'line-50');
    expect(lines.last, 'line-249');
  });

  test('pausing the event consumer applies backpressure to the source',
      () async {
    final source = StreamController<String>();
    final proc = PlayerProcess.fake(
      stdoutLines: source.stream,
      exitCode: Completer<int>().future,
    );
    final sub = proc.stdoutLines.listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    sub.pause();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(source.isPaused, isTrue);
    sub.resume();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(source.isPaused, isFalse);
    await sub.cancel();
  });

  test('an error on the event stream does not stall the session', () async {
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service =
        PlaybackService(client: _client(adapter), launcher: launcher);

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    launcher.stdout.add(_ev({'event': 'file-loaded', 'time_pos': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    launcher.stdout.addError(StateError('bad stdout line'));
    await launcher.stdout.close();
    launcher.exit.complete(0);
    final result = await resultFuture.timeout(const Duration(seconds: 1));
    expect(result.ok, isTrue);
  });

  test('a slow Emby report never stops draining player stdout', () async {
    // Regression: pausing the stdout subscription while awaiting an Emby
    // report lets the OS pipe fill, so the player's fwrite/fflush(stdout)
    // blocks and the window freezes on "buffering".
    final adapter = _EmbyAdapter()
      ..reportDelay = const Duration(milliseconds: 300);
    final launcher = _FakeLauncher();
    final service =
        PlaybackService(client: _client(adapter), launcher: launcher);

    final resultFuture = service.play(_episode());
    await launcher.launched.future;

    launcher.stdout.add(_ev({'event': 'file-loaded', 'time_pos': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(launcher.stdout.isPaused, isFalse,
        reason: 'stdout must keep draining while an Emby report is in flight');

    // A burst of events arriving during the slow report is still accepted.
    for (var i = 1; i <= 20; i++) {
      launcher.stdout.add(_ev({'event': 'time-pos', 'time_pos': i}));
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(launcher.stdout.isPaused, isFalse);

    await launcher.stdout.close();
    launcher.exit.complete(0);
    final result = await resultFuture.timeout(const Duration(seconds: 5));
    expect(result.ok, isTrue);
  });

  test('stderr and playback-error are written to a redacted diagnostic log '
      'while the process is still running', () async {
    final temp = await Directory.systemTemp.createTemp('seal-diag-');
    addTearDown(() => temp.delete(recursive: true));
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      diagnosticDirectory: () async => temp,
    );

    final resultFuture = service.play(_episode());
    await launcher.launched.future;

    // The log must exist before any event arrives, so the sink is armed.
    File? logFile;
    for (var i = 0; i < 60; i++) {
      final files = temp.listSync().whereType<File>().toList();
      if (files.isNotEmpty) {
        logFile = files.first;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(logFile, isNotNull,
        reason: 'the diagnostic log must be created at session start');

    launcher.stderr
        .add('failed to open ?api_key=SECRET123&DeviceId=abcdefgh');
    launcher.stdout.add(_ev({
      'event': 'playback-error',
      'stage': 'load',
      'code': 'load_timeout',
      'message': '加载超时；详情见诊断日志。',
      'url': 'https://emby.test/stream.mkv?api_key=SECRET123',
    }));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final content = logFile!.readAsStringSync();
    expect(content, contains('[stderr]'));
    expect(content, contains('[playback-error]'));
    expect(content, isNot(contains('SECRET123')));
    expect(content, contains('api_key=***'));
    // No exitCode yet: an exit-only stderr buffer would have lost all of this.
    expect(launcher.exit.isCompleted, isFalse);

    await launcher.stdout.close();
    await launcher.stderr.close();
    launcher.exit.complete(0);
    final result = await resultFuture.timeout(const Duration(seconds: 3));
    expect(result.diagnosticLogPath, logFile.path);
    expect(result.lastPlaybackError, '加载超时；详情见诊断日志。');
    expect(result.stderr, isNot(contains('SECRET123')));
  });

  test('playback-error is recorded but never forwarded to the reporter',
      () async {
    final temp = await Directory.systemTemp.createTemp('seal-diag-');
    addTearDown(() => temp.delete(recursive: true));
    final adapter = _EmbyAdapter();
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      diagnosticDirectory: () async => temp,
    );
    final errors = <Object>[];
    service.onPlaybackError = errors.add;

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    launcher.stdout.add(_ev({
      'event': 'playback-error',
      'stage': 'end-file',
      'code': 'end_file_error',
      'message': 'bad source',
    }));
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(errors, hasLength(1));
    expect(
      adapter.calls.where((c) => c.path.startsWith('/Sessions/Playing')),
      isEmpty,
      reason: 'diagnostics must not look like an Emby session event',
    );

    await launcher.stdout.close();
    await launcher.stderr.close();
    launcher.exit.complete(0);
    final result = await resultFuture.timeout(const Duration(seconds: 3));
    expect(result.lastPlaybackError, 'bad source');
  });

  test('stdout keeps draining when a playback-error arrives during a slow '
      'Emby report', () async {
    final temp = await Directory.systemTemp.createTemp('seal-diag-');
    addTearDown(() => temp.delete(recursive: true));
    final adapter = _EmbyAdapter()
      ..reportDelay = const Duration(milliseconds: 300);
    final launcher = _FakeLauncher();
    final service = PlaybackService(
      client: _client(adapter),
      launcher: launcher,
      diagnosticDirectory: () async => temp,
    );

    final resultFuture = service.play(_episode());
    await launcher.launched.future;
    launcher.stdout.add(_ev({'event': 'file-loaded', 'time_pos': 0}));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    launcher.stdout.add(_ev({
      'event': 'playback-error',
      'code': 'load_timeout',
      'message': 'timeout',
    }));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(launcher.stdout.isPaused, isFalse);

    await launcher.stdout.close();
    await launcher.stderr.close();
    launcher.exit.complete(0);
    final result = await resultFuture.timeout(const Duration(seconds: 5));
    expect(result.ok, isTrue);
  });
}
