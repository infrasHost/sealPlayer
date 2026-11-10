/// Launches the external Qt/libmpv player process.
///
/// Startup protocol (see docs/protocol.md §1-2): the shell spawns the player
/// with no payload CLI arguments and writes exactly one framed, plaintext JSON
/// payload to the child's *inherited stdin pipe*:
///
///   [uint32 little-endian byte length][UTF-8 JSON bytes]
///
/// The parent flushes and closes its stdin write end immediately after the
/// frame; the child reads exactly that many bytes and continues. Credentials
/// (accessToken / api_key) never touch disk and never appear on the command
/// line. `--danmakuFile` remains an optional CLI argument.
///
/// The player's stdout carries the `HILLS_MPV_EVENT:` lines. Consumers must
/// never pause the stdout subscription: doing so lets the OS pipe fill, blocks
/// the player's `fwrite(stdout)` and freezes its window (historical regression;
/// see the "a slow Emby report never stops draining player stdout" test).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:path/path.dart' as p;

import '../app/proxy_config.dart';
import 'startup_payload.dart';

/// A running player process handle.
class PlayerProcess {
  PlayerProcess._(Process process)
      : _process = process,
        onKill = null {
    _initControllers();
    _attach(process);
  }

  void _attach(Process process) {
    _stdoutSub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_lines.add, onError: _lines.addError);
    _stderrSub = process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_stderr.add);
    process.exitCode.then(_onExit);
  }

  /// A process handle backed by in-memory streams instead of a real child
  /// process. Used by tests of the event → reporting pipeline.
  @visibleForTesting
  PlayerProcess.fake({
    required Stream<String> stdoutLines,
    Stream<String>? stderrLines,
    required Future<int> exitCode,
    this.onKill,
  }) : _process = null {
    _initControllers();
    _stdoutSub = stdoutLines.listen(_lines.add, onError: _lines.addError);
    _stderrSub =
        (stderrLines ?? const Stream<String>.empty()).listen(_stderr.add);
    exitCode.then(_onExit);
  }

  final Process? _process;

  /// Fake-only hook invoked by [kill].
  final void Function()? onKill;

  // Single-subscription so lines emitted before the consumer subscribes are
  // buffered instead of dropped (the player can print its first events right
  // after spawn, before PlaybackService attaches).
  late final StreamController<String> _lines;
  late final StreamController<String> _stderr;
  final _exit = Completer<int>();
  late final StreamSubscription<String> _stdoutSub;
  late final StreamSubscription<String> _stderrSub;

  /// Backpressure: when the consumer pauses its subscription (the reporter
  /// serializes dispatch one event at a time), pause the process stream too so
  /// mpv debug logs cannot grow the Dart-side buffer without bound.
  void _initControllers() {
    _lines = StreamController<String>(
      onPause: () => _stdoutSub.pause(),
      onResume: () => _stdoutSub.resume(),
    );
    _stderr = StreamController<String>(
      onPause: () => _stderrSub.pause(),
      onResume: () => _stderrSub.resume(),
    );
  }

  /// Raw stdout lines from the player. Callers filter for `HILLS_MPV_EVENT:`.
  /// Single-subscription: listen exactly once.
  Stream<String> get stdoutLines => _lines.stream;

  /// Raw stderr lines (player diagnostics / errors). Single-subscription.
  Stream<String> get stderrLines => _stderr.stream;

  /// Completes with the process exit code.
  Future<int> get exitCode => _exit.future;

  int get pid => _process?.pid ?? -1;

  Future<void> _onExit(int code) async {
    await _stdoutSub.cancel();
    await _stderrSub.cancel();
    await _lines.close();
    await _stderr.close();
    if (!_exit.isCompleted) _exit.complete(code);
  }

  /// Ask the player to terminate.
  void kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    final process = _process;
    if (process == null) {
      onKill?.call();
      return;
    }
    process.kill(signal);
  }
}

/// Spawns player processes.
class PlayerLauncher {
  PlayerLauncher({required this.executablePath});

  /// Absolute path to `sealPlayer-player.exe`.
  final String executablePath;

  /// Serialize [payload] to UTF-8 JSON, frame it, and pipe it to the player's
  /// inherited stdin. The single frame is written and the write end closed
  /// before the handle is returned.
  Future<PlayerProcess> launch(
    StartupPayload payload, {
    ProxySettings proxy = const ProxySettings(),
  }) async {
    final deviceId = payload.playerConfig.deviceId;
    if (deviceId.isEmpty) {
      throw ArgumentError('playerConfig.deviceId must not be empty');
    }
    if (!await File(executablePath).exists()) {
      throw StateError('player executable not found: $executablePath');
    }

    final bytes = utf8.encode(payload.toJsonString());
    final frame = Uint8List(4 + bytes.length)
      ..buffer.asByteData().setUint32(0, bytes.length, Endian.little)
      ..setRange(4, 4 + bytes.length, bytes);
    // ProxyMode.none must scrub inherited HTTP(S)_PROXY, or libcurl/Qt
    // would still dial a dead local proxy. ProxyMode.http pins both cases.
    final childEnvironment =
        proxy.overridesChildEnvironment ? proxy.childEnvironment() : null;
    final process = await Process.start(
      executablePath,
      [],
      workingDirectory: p.dirname(executablePath),
      environment: childEnvironment,
      includeParentEnvironment: childEnvironment == null,
    );
    process.stdin.add(frame);
    await process.stdin.flush();
    await process.stdin.close();
    return PlayerProcess._(process);
  }
}
