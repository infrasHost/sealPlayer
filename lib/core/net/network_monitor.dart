import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../log/app_log.dart';
import 'core_process.dart';

typedef NetworkRate = ({int up, int down});
typedef NetworkLog = ({String time, String level, String message});

final _sensitive = RegExp(
  r'password|passphrase|secret|auth(?:orization)?\b|cookie|token|api[-_]?key|signature|session[-_]?id|device[-_]?id|bearer|\bbasic\s|[?@/\\]|%[a-f0-9]{2}|[a-z0-9_-]{32,}',
  caseSensitive: false,
);
final _controls = RegExp(r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]');

String _safe(String value) {
  if (value.length > 1024 || _sensitive.hasMatch(value)) return '[redacted]';
  return AppLog.redactSecrets(value.replaceAll(_controls, ' '));
}

class NetworkMonitor extends ChangeNotifier {
  CoreProcess? _core;
  bool get online => _core != null;
  int _statsReaders = 0, _logReaders = 0;
  Timer? _poller, _flush, _logRetry;
  StreamSubscription<({String level, String message})>? _stream;
  int _statsEpoch = 0, _logEpoch = 0;
  int _retrySeconds = 1;
  final _elapsed = Stopwatch();
  bool unavailable = false, disconnecting = false, disconnectFailed = false;
  NetworkRate? total;
  int memory = 0;
  List<NetworkRate> history = const [];
  Map<String, NetworkConnection> connections = const {};
  Map<String, NetworkRate> rates = const {};

  void attach(CoreProcess? core) {
    if (identical(core, _core)) return;
    _stopStats();
    _stopLogs();
    _logs.clear();
    _core = core;
    if (_statsReaders > 0) _startStats();
    if (_logReaders > 0) _startLogs();
    notifyListeners();
  }

  VoidCallback observe({bool logs = false}) {
    if (logs) {
      if (++_logReaders == 1) _startLogs();
      return () {
        if (--_logReaders == 0) _stopLogs();
      };
    }
    if (++_statsReaders == 1) _startStats();
    return () {
      if (--_statsReaders == 0) _stopStats();
    };
  }

  void _stopStats() {
    ++_statsEpoch;
    _poller?.cancel();
    _poller = null;
    _elapsed.stop();
    unavailable = disconnecting = disconnectFailed = false;
    total = null;
    memory = 0;
    history = const [];
    connections = const {};
    rates = const {};
  }

  void _startStats() {
    final core = _core;
    if (core == null) return;
    // A refresh after disconnect supersedes any in-flight snapshot.
    _poller?.cancel();
    final epoch = ++_statsEpoch;
    var sampling = false;
    Future<void> poll() async {
      if (sampling || disconnecting || epoch != _statsEpoch) return;
      sampling = true;
      try {
        final sample = await core.connections();
        if (epoch != _statsEpoch || disconnecting) return;
        final ms = _elapsed.elapsedMilliseconds;
        _elapsed
          ..reset()
          ..start();
        int speed(int bytes, int before) =>
            ms <= 0 ? 0 : max(0, bytes - before) * 1000 ~/ ms;
        if (total case final previous?) {
          history = [
            ...history.skip(history.length >= 60 ? 1 : 0),
            (
              up: speed(sample.up, previous.up),
              down: speed(sample.down, previous.down),
            ),
          ];
        }
        total = (up: sample.up, down: sample.down);
        memory = sample.memory;
        rates = {
          for (final row in sample.rows)
            if (connections[row.id] case final previous?)
              row.id: (
                up: speed(row.up, previous.up),
                down: speed(row.down, previous.down),
              ),
        };
        connections = {
          for (final row in sample.rows)
            row.id: (
              id: row.id,
              start: row.start,
              category: row.category,
              host: _safe(row.host),
              rule: _safe(row.rule),
              chain: _safe(row.chain),
              up: row.up,
              down: row.down,
            ),
        };
        unavailable = false;
      } on Object {
        if (epoch != _statsEpoch || disconnecting) return;
        unavailable = true;
      }
      sampling = false;
      notifyListeners();
    }

    unawaited(poll());
    _poller = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(poll()),
    );
  }

  Future<void> disconnect(
    Iterable<String> ids, {
    Future<bool> Function()? confirm,
  }) async {
    final core = _core;
    if (core == null || disconnecting || unavailable) return;
    final epoch = _statsEpoch;
    if (confirm != null && !await confirm()) return;
    if (epoch != _statsEpoch || disconnecting || unavailable) return;
    disconnecting = true;
    disconnectFailed = false;
    notifyListeners();
    for (final id in ids.toSet()) {
      if (epoch != _statsEpoch) return;
      if (!connections.containsKey(id)) continue;
      try {
        await core.disconnectConnection(id);
      } on Object {
        if (epoch != _statsEpoch) return;
        disconnectFailed = true;
        continue;
      }
      if (epoch != _statsEpoch) return;
      connections.remove(id);
      rates.remove(id);
      notifyListeners();
    }
    if (epoch != _statsEpoch) return;
    disconnecting = false;
    if (_statsReaders > 0) _startStats();
    notifyListeners();
  }

  final _logs = ListQueue<NetworkLog>();
  Iterable<NetworkLog> get logs => _logs;
  bool logError = false, paused = false;
  String _logLevel = 'debug';
  String get logLevel => _logLevel;
  set logLevel(String value) {
    if (value == _logLevel ||
        !{'debug', 'info', 'warning', 'error', 'silent'}.contains(value)) {
      return;
    }
    _logLevel = value;
    _stopLogs();
    if (_logReaders > 0) _startLogs();
    notifyListeners();
  }

  int _logLimit = 500;
  int get logLimit => _logLimit;
  set logLimit(int value) {
    _logLimit = value.clamp(100, 2000);
    while (_logs.length > _logLimit) {
      _logs.removeFirst();
    }
    notifyListeners();
  }

  void clearLogs() {
    _logs.clear();
    notifyListeners();
  }

  void pauseLogs(bool value) {
    _stopLogs();
    paused = value;
    if (!paused && _logReaders > 0) _startLogs();
    notifyListeners();
  }

  void _stopLogs() {
    ++_logEpoch;
    _logRetry?.cancel();
    _logRetry = null;
    _retrySeconds = 1;
    logError = false;
    _flush?.cancel();
    _flush = null;
    unawaited(_stream?.cancel());
    _stream = null;
  }

  void _startLogs() {
    final core = _core;
    if (core == null || paused || logLevel == 'silent') return;
    final epoch = _logEpoch;
    logError = false;
    void failed() {
      if (epoch != _logEpoch || _logRetry != null) return;
      logError = true;
      _logRetry = Timer(Duration(seconds: _retrySeconds), () {
        _logRetry = null;
        _startLogs();
        notifyListeners();
      });
      _retrySeconds = min(30, _retrySeconds * 2);
      notifyListeners();
    }

    _stream = core
        .logs(level: logLevel)
        .listen(
          (entry) {
            if (epoch != _logEpoch) return;
            _retrySeconds = 1;
            final level = switch (entry.level.toLowerCase()) {
              'debug' => 'Debug',
              'warn' || 'warning' => 'Warning',
              'error' || 'fatal' || 'panic' => 'Error',
              _ => 'Info',
            };
            if (_logs.length == _logLimit) _logs.removeFirst();
            _logs.add((
              time: DateTime.now().toIso8601String().substring(11, 19),
              level: level,
              message: _safe(entry.message),
            ));
            _flush ??= Timer(const Duration(milliseconds: 200), () {
              _flush = null;
              notifyListeners();
            });
          },
          onError: (Object _) => failed(),
          onDone: failed,
          cancelOnError: true,
        );
  }

  @override
  void dispose() {
    _stopStats();
    _stopLogs();
    _core = null;
    _logs.clear();
    super.dispose();
  }
}
