/// Manual smoke test for the external-mpv path (Windows):
///   dart run tool/external_mpv_smoke.dart <mpv.exe> <clip.mp4>
/// Launches a user-installed mpv with reporter.lua injected via `--script=`
/// exactly like PlaybackService.playExternal does, prints the parsed
/// HILLS_MPV_EVENT lines for a few seconds, then quits mpv.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sealplayer/player/player_events.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln('usage: external_mpv_smoke.dart <mpv.exe> <clip>');
    exit(2);
  }
  final clip = p.normalize(File(args[1]).absolute.path);
  final script = File(
      p.join(Directory.systemTemp.path, 'sealPlayer', 'external_reporter.lua'));
  await script.parent.create(recursive: true);
  await script.writeAsString(
    await File(p.join(p.dirname(Platform.script.toFilePath()), '..', '..',
            'player', 'scripts', 'reporter.lua'))
        .readAsString(),
  );
  final arguments = [
    '--force-window=immediate',
    '--force-media-title=sealPlayer external smoke',
    '--start=1.000',
    '--aid=1',
    '--sid=no',
    '--script=${script.path}',
    clip,
  ];
  stdout.writeln('launch: ${args[0]} ${arguments.join(' ')}');
  final process = await Process.start(args[0], arguments);
  final started = DateTime.now();
  var count = 0;
  final sub = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen((line) {
    final event = PlayerEvent.tryParse(line);
    if (event == null) return;
    count++;
    if (count <= 12 || event.kind != PlayerEventKind.timePos) {
      final t = DateTime.now().difference(started).inMilliseconds;
      stdout.writeln('[$t ms] ${event.kind.name} time_pos=${event.timePos} '
          'paused=${event.paused} reason=${event.reason} '
          'title=${event.mediaTitle}');
    }
  });
  process.stderr.transform(utf8.decoder).listen((_) {});
  await Future<void>.delayed(const Duration(seconds: 6));
  process.kill();
  final code = await process.exitCode;
  await sub.cancel();
  stdout.writeln('mpv exit=$code, $count events');
}
