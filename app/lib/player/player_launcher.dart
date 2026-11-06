/// Launches the external Qt/libmpv player process.
///
/// Responsibilities (see docs/protocol.md §1-2):
///   1. Serialize the [StartupPayload] to JSON.
///   2. Encrypt it with [PayloadCipher] (HKDF salt = deviceId).
///   3. Write the envelope to a temp file.
///   4. Spawn `sealPlayer-player.exe --playbackData <file> --deviceId <id>`.
///   5. Surface the process's stdout lines (the `HILLS_MPV_EVENT:` stream) and
///      lifecycle so the caller can wire up reporting.
///
/// The player deletes the payload file after reading; we also best-effort delete
/// it on exit in case the player never launched.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart' show visibleForTesting;
import 'package:path/path.dart' as p;

import '../crypto/payload_cipher.dart';
import 'startup_payload.dart';

/// A running player process handle.
class PlayerProcess {
  PlayerProcess._(Process process, this._payloadFile)
      : _process = process,
        _tempFiles = const [],
        onKill = null {
    _initControllers();
    _attach(process);
  }

  /// A user-installed external player (mpv / PotPlayer) started by
  /// ExternalPlayerLauncher; [tempFiles] are removed once it exits.
  PlayerProcess.external(Process process, {List<File> tempFiles = const []})
      : _process = process,
        _payloadFile = null,
        _tempFiles = tempFiles,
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
  })  : _process = null,
        _payloadFile = null,
        _tempFiles = const [] {
    _initControllers();
    _stdoutSub = stdoutLines.listen(_lines.add, onError: _lines.addError);
    _stderrSub =
        (stderrLines ?? const Stream<String>.empty()).listen(_stderr.add);
    exitCode.then(_onExit);
  }

  final Process? _process;
  final File? _payloadFile;
  final List<File> _tempFiles;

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
    await _bestEffortDelete();
    if (!_exit.isCompleted) _exit.complete(code);
  }

  Future<void> _bestEffortDelete() async {
    final payload = _payloadFile;
    for (final file in [if (payload != null) payload, ..._tempFiles]) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        // Player normally deletes it; ignore races.
      }
    }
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
  PlayerLauncher({
    required this.executablePath,
    PayloadCipher? cipher,
    Directory? tempDir,
  })  : _cipher = cipher ?? PayloadCipher(),
        _tempDir = tempDir;

  /// Absolute path to `sealPlayer-player.exe`.
  final String executablePath;
  final PayloadCipher _cipher;
  final Directory? _tempDir;

  /// Encrypt [payload], write it to a temp file, and launch the player.
  Future<PlayerProcess> launch(StartupPayload payload) async {
    final deviceId = payload.playerConfig.deviceId;
    if (deviceId.isEmpty) {
      throw ArgumentError('playerConfig.deviceId must not be empty');
    }

    final envelope =
        _cipher.encryptToEnvelope(payload.toJsonString(), deviceId);

    final dir = await _ensureTempDir();
    final file = File(p.join(
      dir.path,
      'payload_${DateTime.now().microsecondsSinceEpoch}.bin',
    ));
    await file.writeAsBytes(envelope, flush: true);

    if (!await File(executablePath).exists()) {
      await file.delete();
      throw StateError('player executable not found: $executablePath');
    }

    final process = await Process.start(
      executablePath,
      ['--playbackData', file.path, '--deviceId', deviceId],
      workingDirectory: p.dirname(executablePath),
    );
    return PlayerProcess._(process, file);
  }

  Future<Directory> _ensureTempDir() async {
    final dir =
        _tempDir ?? Directory(p.join(Directory.systemTemp.path, 'sealPlayer'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }
}
