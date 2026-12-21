// Thin libmpv binding: only the C functions the app uses.
import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

typedef _Handle = Pointer<Void>;

final class _MpvEvent extends Struct {
  @Int32()
  external int eventId;
  @Int32()
  external int error;
  @Uint64()
  external int replyUserdata;
  external Pointer<Void> data;
}

final class _MpvEventProperty extends Struct {
  external Pointer<Utf8> name;
  @Int32()
  external int format;
  external Pointer<Void> data;
}

final class _MpvLogMessage extends Struct {
  external Pointer<Utf8> prefix;
  external Pointer<Utf8> level;
  external Pointer<Utf8> text;
  @Int32()
  external int logLevel;
}

final class _MpvEventEndFile extends Struct {
  @Int32()
  external int reason;
  @Int32()
  external int error;
}

const _formatString = 1;
const _eventNone = 0;
const _eventShutdown = 1;
const _eventLog = 2;
const _eventEndFile = 7;
const _eventFileLoaded = 8;
const _eventPropertyChange = 22;

final _lib = DynamicLibrary.open('libmpv-2.dll');

final _create = _lib.lookupFunction<_Handle Function(), _Handle Function()>('mpv_create');
final _initialize =
    _lib.lookupFunction<Int32 Function(_Handle), int Function(_Handle)>('mpv_initialize');
final _terminateDestroy =
    _lib.lookupFunction<Void Function(_Handle), void Function(_Handle)>('mpv_terminate_destroy');
final _setOptionString = _lib.lookupFunction<
    Int32 Function(_Handle, Pointer<Utf8>, Pointer<Utf8>),
    int Function(_Handle, Pointer<Utf8>, Pointer<Utf8>)>('mpv_set_option_string');
final _setPropertyString = _lib.lookupFunction<
    Int32 Function(_Handle, Pointer<Utf8>, Pointer<Utf8>),
    int Function(_Handle, Pointer<Utf8>, Pointer<Utf8>)>('mpv_set_property_string');
final _getPropertyString = _lib.lookupFunction<
    Pointer<Utf8> Function(_Handle, Pointer<Utf8>),
    Pointer<Utf8> Function(_Handle, Pointer<Utf8>)>('mpv_get_property_string');
final _free =
    _lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('mpv_free');
final _command = _lib.lookupFunction<
    Int32 Function(_Handle, Pointer<Pointer<Utf8>>),
    int Function(_Handle, Pointer<Pointer<Utf8>>)>('mpv_command');
final _commandAsync = _lib.lookupFunction<
    Int32 Function(_Handle, Uint64, Pointer<Pointer<Utf8>>),
    int Function(_Handle, int, Pointer<Pointer<Utf8>>)>('mpv_command_async');
final _observeProperty = _lib.lookupFunction<
    Int32 Function(_Handle, Uint64, Pointer<Utf8>, Int32),
    int Function(_Handle, int, Pointer<Utf8>, int)>('mpv_observe_property');
final _requestLogs = _lib.lookupFunction<
    Int32 Function(_Handle, Pointer<Utf8>),
    int Function(_Handle, Pointer<Utf8>)>('mpv_request_log_messages');
final _waitEvent = _lib.lookupFunction<
    Pointer<_MpvEvent> Function(_Handle, Double),
    Pointer<_MpvEvent> Function(_Handle, double)>('mpv_wait_event');
final _errorString = _lib.lookupFunction<Pointer<Utf8> Function(Int32),
    Pointer<Utf8> Function(int)>('mpv_error_string');

class MpvException implements Exception {
  MpvException(this.what, this.code) : message = _errorString(code).toDartString();
  final String what;
  final int code;
  final String message;
  @override
  String toString() => 'MpvException($what): $message ($code)';
}

sealed class MpvEvent {}

/// Value is null when the property is unavailable.
class MpvPropertyChange extends MpvEvent {
  MpvPropertyChange(this.name, this.value);
  final String name;
  final String? value;
}

class MpvFileLoaded extends MpvEvent {}

class MpvEndFile extends MpvEvent {
  MpvEndFile(this.reason, this.error);

  /// 0 eof, 2 stop, 3 quit, 4 error, 5 redirect.
  final int reason;
  final int error;
}

class MpvPlayer {
  /// [options] are applied before mpv_initialize, so `wid`, `vo`, `config` etc. belong here.
  /// [lenient] options come from the user; one that mpv does not accept ends up in [rejected].
  MpvPlayer(Map<String, String> options, {Map<String, String> lenient = const {}, this.onLog}) : _ctx = _create() {
    if (_ctx == nullptr) throw StateError('mpv_create failed');
    if (onLog != null) {
      _withStrings(['v'], (p) => _requestLogs(_ctx, p.first));
    }
    options.forEach((name, value) {
      _check('option $name', _withStrings([name, value], (p) => _setOptionString(_ctx, p[0], p[1])));
    });
    lenient.forEach((name, value) {
      if (_withStrings([name, value], (p) => _setOptionString(_ctx, p[0], p[1])) < 0) rejected.add(name);
    });
    _check('initialize', _initialize(_ctx));
    // ponytail: polls on the UI thread with a zero timeout instead of a dedicated isolate.
    // Move to mpv_set_wakeup_callback + NativeCallable if 60 Hz property traffic shows up in profiles.
    _pump = Timer.periodic(const Duration(milliseconds: 16), (_) => _drain());
  }

  final void Function(String message)? onLog;
  final _Handle _ctx;
  final rejected = <String>[];
  final _events = StreamController<MpvEvent>.broadcast();
  Timer? _pump;
  bool _disposed = false;

  Stream<MpvEvent> get events => _events.stream;

  /// All observed properties are delivered as strings; parse at the call site.
  void observe(String name) =>
      _check('observe $name', _withStrings([name], (p) => _observeProperty(_ctx, 0, p[0], _formatString)));

  void command(List<String> args) => _check('command ${args.first}', _withArgv(args, (a) => _command(_ctx, a)));

  void commandAsync(List<String> args) =>
      _check('command ${args.first}', _withArgv(args, (a) => _commandAsync(_ctx, 0, a)));

  int _nextReply = 0;
  final _pending = <int, Completer<void>>{};

  /// A subtitle load can read from the Dart relay. Never block its event loop
  /// in a synchronous mpv_command while waiting for that same HTTP response.
  Future<void> commandReply(List<String> args) {
    if (_disposed) throw StateError('player closed');
    final id = ++_nextReply;
    _check('command ${args.first}', _withArgv(args, (a) => _commandAsync(_ctx, id, a)));
    return (_pending[id] = Completer<void>()).future;
  }

  void setProperty(String name, String value) =>
      _check('set $name', _withStrings([name, value], (p) => _setPropertyString(_ctx, p[0], p[1])));

  String? getProperty(String name) => _withStrings([name], (p) {
        final result = _getPropertyString(_ctx, p[0]);
        if (result == nullptr) return null;
        final value = result.toDartString();
        _free(result.cast());
        return value;
      });

  /// Tears down the video output first and lets the message loop run while it goes away.
  /// mpv's VO thread destroys a child of our window, which needs our thread to pump messages;
  /// calling mpv_terminate_destroy with the VO still alive deadlocks.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final reply in _pending.values) { reply.completeError(StateError('player closed')); }
    _pending.clear();
    commandAsync(['stop']);
    commandAsync(['set', 'vo', 'null']);
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (getProperty('vo-configured') == 'yes' && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    _pump?.cancel();
    _terminateDestroy(_ctx);
    await _events.close();
  }

  void _drain() {
    while (!_disposed) {
      final event = _waitEvent(_ctx, 0).ref;
      switch (event.eventId) {
        case _eventNone || _eventShutdown:
          return;
        case _eventLog:
          final log = event.data.cast<_MpvLogMessage>().ref;
          try {
            onLog?.call('[${log.prefix.toDartString()}/${log.level.toDartString()}] ${log.text.toDartString().trimRight()}');
          } on FormatException {
            // Native file names may use the local code page instead of UTF-8.
          }
        case _eventPropertyChange:
          final property = event.data.cast<_MpvEventProperty>().ref;
          final value = property.format == _formatString
              ? property.data.cast<Pointer<Utf8>>().value.toDartString()
              : null;
          _events.add(MpvPropertyChange(property.name.toDartString(), value));
        case 5: // MPV_EVENT_COMMAND_REPLY
          final pending = _pending.remove(event.replyUserdata);
          if (event.error < 0) {
            pending?.completeError(MpvException('async command', event.error));
          } else {
            pending?.complete();
          }
        case _eventFileLoaded:
          _events.add(MpvFileLoaded());
        case _eventEndFile:
          final end = event.data.cast<_MpvEventEndFile>().ref;
          _events.add(MpvEndFile(end.reason, end.error));
      }
    }
  }

  void _check(String what, int code) {
    if (code < 0) throw MpvException(what, code);
  }
}

T _withStrings<T>(List<String> strings, T Function(List<Pointer<Utf8>>) body) => using((arena) {
      return body([for (final s in strings) s.toNativeUtf8(allocator: arena)]);
    });

T _withArgv<T>(List<String> args, T Function(Pointer<Pointer<Utf8>>) body) => using((arena) {
      final argv = arena<Pointer<Utf8>>(args.length + 1);
      for (var i = 0; i < args.length; i++) {
        argv[i] = args[i].toNativeUtf8(allocator: arena);
      }
      argv[args.length] = nullptr;
      return body(argv);
    });
