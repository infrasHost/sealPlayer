/// External mpv launch plumbing: track mapping, command lines, system-proxy
/// parsing and launch failures.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/emby/models/media_source_info.dart';
import 'package:sealplayer/player/external_player.dart';
import 'package:sealplayer/player/prepared_playback.dart';

MediaSourceInfo _source() => MediaSourceInfo.fromJson({
      'Id': 'src',
      'MediaStreams': [
        {'Index': 0, 'Type': 'Video'},
        {'Index': 1, 'Type': 'Audio', 'Language': 'eng'},
        {'Index': 2, 'Type': 'Audio', 'Language': 'jpn'},
        {'Index': 3, 'Type': 'Subtitle', 'Codec': 'ass'},
        {
          'Index': 4,
          'Type': 'Subtitle',
          'Codec': 'srt',
          'IsExternal': true,
          'DeliveryMethod': 'External',
          'DeliveryUrl': '/Videos/i/src/Subtitles/4/Stream.srt',
        },
        {'Index': 5, 'Type': 'Subtitle', 'Codec': 'pgs'},
      ],
    });

void main() {
  group('planExternalTracks', () {
    test('maps audio and embedded subtitles to 1-based ordinals', () {
      final plan = planExternalTracks(
        _source(),
        const PlaybackSelection(
          mediaSourceId: 'src',
          audioStreamIndex: 2,
          subtitleStreamIndex: 5,
        ),
      );
      expect(plan.audioId, 2);
      // Index 5 is the 2nd *embedded* subtitle (the external one at 4 does
      // not count).
      expect(plan.subtitleId, 2);
      expect(plan.externalSubtitle, isNull);
    });

    test('external subtitle takes the id after the embedded ones', () {
      final plan = planExternalTracks(
        _source(),
        const PlaybackSelection(mediaSourceId: 'src', subtitleStreamIndex: 4),
      );
      expect(plan.audioId, isNull);
      expect(plan.subtitleId, 3);
      expect(plan.externalSubtitle?.index, 4);
    });

    test('no subtitle selection turns subtitles off', () {
      final plan = planExternalTracks(
        _source(),
        const PlaybackSelection(mediaSourceId: 'src'),
      );
      expect(plan.subtitleId, ExternalTrackPlan.noTrack);
    });
  });

  test('mpv arguments carry title, start, tracks, proxy and script', () {
    final args = buildMpvArguments(
      url: 'http://s/Videos/i/stream.mkv?api_key=t',
      title: 'Show S01E02',
      startSeconds: 90.5,
      audioId: 2,
      subtitleId: ExternalTrackPlan.noTrack,
      proxy: 'http://127.0.0.1:7890',
      scriptPath: r'C:\tmp\external_reporter.lua',
    );
    expect(args, [
      '--force-window=immediate',
      '--force-media-title=Show S01E02',
      '--network-timeout=30',
      '--demuxer-lavf-o=reconnect=1,reconnect_streamed=1,reconnect_on_network_error=1,reconnect_delay_max=31',
      '--user-agent=sealPlayer/Windows',
      '--stream-buffer-size=32MiB',
      '--start=90.500',
      '--aid=2',
      '--sid=no',
      '--http-proxy=http://127.0.0.1:7890',
      r'--script=C:\tmp\external_reporter.lua',
      'http://s/Videos/i/stream.mkv?api_key=t',
    ]);
    expect(
      buildMpvArguments(
        url: 'u',
        title: 't',
        subtitleId: 3,
        subtitleFiles: const ['http://s/sub.srt'],
      ),
      contains('--sub-file=http://s/sub.srt'),
    );
  });

  test('system proxy registry values normalise to http URLs', () {
    expect(parseSystemProxyValue('127.0.0.1:7890'), 'http://127.0.0.1:7890');
    expect(
      parseSystemProxyValue('http=10.0.0.1:3128;https=10.0.0.2:3129;socks=x'),
      'http://10.0.0.2:3129',
    );
    expect(parseSystemProxyValue('http=10.0.0.1:3128'), 'http://10.0.0.1:3128');
    expect(parseSystemProxyValue('http://proxy.local:8080/'),
        'http://proxy.local:8080');
    expect(parseSystemProxyValue(''), isNull);
    expect(parseSystemProxyValue('socks=1.2.3.4:1080'), isNull);
    expect(parseSystemProxyValue(null), isNull);
  });

  test('launcher wraps a missing executable and removes staged files',
      () async {
    final dir = await Directory.systemTemp.createTemp('seal-ext-');
    addTearDown(() => dir.delete(recursive: true));
    final staged = File('${dir.path}/external_reporter.lua')
      ..writeAsStringSync('-- lua\n');
    final launcher = ExternalPlayerLauncher(
      tempDir: dir,
      startProcess: (exe, args) =>
          throw ProcessException(exe, args, 'not found', 2),
    );
    await expectLater(
      launcher.launch(ExternalLaunchSpec(
        kind: ExternalPlayerKind.mpv,
        executable: 'mpv.exe',
        arguments: const ['u'],
        tempFiles: [staged],
      )),
      throwsA(isA<ExternalPlayerNotFound>()),
    );
    expect(staged.existsSync(), isFalse);
    expect(
      ExternalPlayerLauncher.resolveExecutable(ExternalPlayerKind.mpv, '  '),
      'mpv.exe',
    );
    expect(
      ExternalPlayerLauncher.resolveExecutable(
        ExternalPlayerKind.mpv,
        r'D:\mpv\mpv.exe',
      ),
      r'D:\mpv\mpv.exe',
    );
  });

  test('reporter script is staged from the bundled asset', () async {
    final dir = await Directory.systemTemp.createTemp('seal-ext-');
    addTearDown(() => dir.delete(recursive: true));
    final launcher = ExternalPlayerLauncher(
      tempDir: dir,
      loadReporterScript: () async => '-- lua',
    );
    final script = await launcher.ensureReporterScript();
    expect(script.path, endsWith('external_reporter.lua'));
    expect(await script.readAsString(), '-- lua');
  });
}
