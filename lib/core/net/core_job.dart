// A Windows job object that owns a single child process. Closing the job kills that
// process (and anything it started in turn); the job handle is owned by the app and is not
// inheritable, so other instances and unrelated processes are unaffected.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

/// A [CoreJob] could not be attached. [errorCode] is the Win32 error when one was returned.
final class CoreJobException implements Exception {
  CoreJobException(this.message, [this.errorCode]);

  final String message;
  final int? errorCode;

  @override
  String toString() =>
      'CoreJobException: $message${errorCode == null ? '' : ' (Win32 error $errorCode)'}';
}

final class _JobObjectBasicLimitInformation extends Struct {
  @Int64()
  external int perProcessUserTimeLimit;
  @Int64()
  external int perJobUserTimeLimit;
  @Uint32()
  external int limitFlags;
  @UintPtr()
  external int minimumWorkingSetSize;
  @UintPtr()
  external int maximumWorkingSetSize;
  @Uint32()
  external int activeProcessLimit;
  @UintPtr()
  external int affinity;
  @Uint32()
  external int priorityClass;
  @Uint32()
  external int schedulingClass;
}

final class _IoCounters extends Struct {
  @Uint64()
  external int readOperationCount;
  @Uint64()
  external int writeOperationCount;
  @Uint64()
  external int otherOperationCount;
  @Uint64()
  external int readTransferCount;
  @Uint64()
  external int writeTransferCount;
  @Uint64()
  external int otherTransferCount;
}

final class _JobObjectExtendedLimitInformation extends Struct {
  external _JobObjectBasicLimitInformation basicLimitInformation;
  external _IoCounters ioInfo;
  @UintPtr()
  external int processMemoryLimit;
  @UintPtr()
  external int jobMemoryLimit;
  @UintPtr()
  external int peakProcessMemoryUsed;
  @UintPtr()
  external int peakJobMemoryUsed;
}

/// An unnamed job object holding one already-running process.
///
/// The process is opened by pid and assigned before the caller writes anything to its stdin.
/// [close] releases the job and, through `KILL_ON_JOB_CLOSE`, terminates the process; it is
/// safe to call more than once. Seal Player itself is not put into the job.
final class CoreJob {
  CoreJob._(this._job, this.pid, this.processPath);

  Pointer<Void> _job;
  final int pid;

  /// Full image path read while attaching, so the caller can confirm it is the expected
  /// executable.
  final String processPath;

  static const int _killOnJobClose = 0x00002000;
  static const int _jobObjectExtendedLimitInformation = 9;
  static const int _processTerminate = 0x0001;
  static const int _processSetQuota = 0x0100;
  static const int _processQueryLimitedInformation = 0x1000;
  static const int _stillActive = 259;

  static final _kernel32 = DynamicLibrary.open('kernel32.dll');
  static final _createJobObject = _kernel32.lookupFunction<
      Pointer<Void> Function(Pointer<Void>, Pointer<Utf16>),
      Pointer<Void> Function(Pointer<Void>, Pointer<Utf16>)>('CreateJobObjectW');
  static final _setInformationJobObject = _kernel32.lookupFunction<
      Int32 Function(Pointer<Void>, Int32, Pointer<Void>, Uint32),
      int Function(Pointer<Void>, int, Pointer<Void>, int)>('SetInformationJobObject');
  static final _openProcess = _kernel32.lookupFunction<
      Pointer<Void> Function(Uint32, Int32, Uint32),
      Pointer<Void> Function(int, int, int)>('OpenProcess');
  static final _assignProcessToJobObject = _kernel32.lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<Void>),
      int Function(Pointer<Void>, Pointer<Void>)>('AssignProcessToJobObject');
  static final _getProcessId = _kernel32
      .lookupFunction<Uint32 Function(Pointer<Void>), int Function(Pointer<Void>)>('GetProcessId');
  static final _getExitCodeProcess = _kernel32.lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<Uint32>),
      int Function(Pointer<Void>, Pointer<Uint32>)>('GetExitCodeProcess');
  static final _queryFullProcessImageName = _kernel32.lookupFunction<
      Int32 Function(Pointer<Void>, Uint32, Pointer<Utf16>, Pointer<Uint32>),
      int Function(Pointer<Void>, int, Pointer<Utf16>, Pointer<Uint32>)>(
    'QueryFullProcessImageNameW',
  );
  static final _closeHandle =
      _kernel32.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
    'CloseHandle',
  );
  static final _getLastError =
      _kernel32.lookupFunction<Uint32 Function(), int Function()>('GetLastError');

  /// Opens [pid] and assigns it to a new kill-on-close job.
  ///
  /// [pid] must already be running and still be the image the caller started; with
  /// [expectExecutable] the image path is checked against it. Any opened handle is released
  /// and a [CoreJobException] (or [UnsupportedError] off Windows) is thrown on failure.
  static CoreJob attach(int pid, {String? expectExecutable}) {
    if (!Platform.isWindows) throw UnsupportedError('CoreJob is Windows-only');
    final job = _createJobObject(nullptr, nullptr);
    if (job == nullptr) throw _error('CreateJobObject');
    try {
      _setKillOnClose(job);
      final process = _openProcess(
        _processTerminate | _processSetQuota | _processQueryLimitedInformation,
        0,
        pid,
      );
      if (process == nullptr) throw _error('OpenProcess($pid)');
      try {
        final actualPid = _getProcessId(process);
        if (actualPid != pid) throw CoreJobException('Handle belongs to pid $actualPid, not $pid');
        _checkAlive(process, pid);
        final path = _imagePath(process);
        if (path.isEmpty) throw CoreJobException('Process $pid has no image path');
        if (expectExecutable != null && !p.equals(path, expectExecutable)) {
          throw CoreJobException('Process $pid runs "$path", not "$expectExecutable"');
        }
        if (_assignProcessToJobObject(job, process) == 0) {
          throw _error('AssignProcessToJobObject($pid)');
        }
        return CoreJob._(job, pid, path);
      } finally {
        _closeHandle(process);
      }
    } catch (_) {
      _closeHandle(job);
      rethrow;
    }
  }

  /// Releases the job, killing the attached process. Makes any later call a no-op.
  void close() {
    final job = _job;
    if (job == nullptr) return;
    _job = nullptr;
    _closeHandle(job);
  }

  static void _setKillOnClose(Pointer<Void> job) {
    final info = calloc<_JobObjectExtendedLimitInformation>();
    try {
      info.ref.basicLimitInformation.limitFlags = _killOnJobClose;
      if (_setInformationJobObject(
            job,
            _jobObjectExtendedLimitInformation,
            info.cast<Void>(),
            sizeOf<_JobObjectExtendedLimitInformation>(),
          ) ==
          0) {
        throw _error('SetInformationJobObject');
      }
    } finally {
      calloc.free(info);
    }
  }

  static void _checkAlive(Pointer<Void> process, int pid) {
    final code = calloc<Uint32>();
    try {
      if (_getExitCodeProcess(process, code) == 0) throw _error('GetExitCodeProcess($pid)');
      if (code.value != _stillActive) {
        throw CoreJobException('Process $pid already exited with code ${code.value}');
      }
    } finally {
      calloc.free(code);
    }
  }

  static String _imagePath(Pointer<Void> process) {
    const capacity = 32768;
    final buffer = calloc<Uint16>(capacity);
    final size = calloc<Uint32>();
    try {
      size.value = capacity;
      if (_queryFullProcessImageName(process, 0, buffer.cast<Utf16>(), size) == 0) {
        throw _error('QueryFullProcessImageNameW');
      }
      return buffer.cast<Utf16>().toDartString(length: size.value);
    } finally {
      calloc.free(buffer);
      calloc.free(size);
    }
  }

  static CoreJobException _error(String operation) =>
      CoreJobException('$operation failed', _getLastError());
}
