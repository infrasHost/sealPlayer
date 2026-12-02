@TestOn('windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sealplayer2/core/net/core_job.dart';

/// A `cmd.exe` started with a piped stdin blocks reading it, so it stays alive until killed.
Future<Process> _waitingChild() => Process.start(Platform.environment['COMSPEC'] ?? 'cmd.exe', []);

Future<bool> _exitedSoon(Process process) async {
  var exited = false;
  unawaited(process.exitCode.then((_) => exited = true));
  await Future<void>.delayed(const Duration(milliseconds: 300));
  return exited;
}

void main() {
  test('close kills the attached process once and leaves a stranger alive', () async {
    final core = await _waitingChild();
    final stranger = await _waitingChild();
    addTearDown(() async {
      core.kill();
      stranger.kill();
      await Future.wait([core.exitCode, stranger.exitCode]);
    });

    final job = CoreJob.attach(core.pid);
    addTearDown(job.close);
    expect(job.pid, core.pid);
    expect(p.equals(job.processPath, Platform.environment['COMSPEC'] ?? 'cmd.exe'), isTrue);
    expect(File(job.processPath).existsSync(), isTrue);
    expect(await _exitedSoon(core), isFalse);

    job.close();
    job.close(); // idempotent

    await core.exitCode.timeout(const Duration(seconds: 5));
    expect(await _exitedSoon(stranger), isFalse);
  });

  test('a wrong expected executable throws and does not kill the process', () async {
    final child = await _waitingChild();
    addTearDown(() async {
      child.kill();
      await child.exitCode;
    });

    expect(
      () => CoreJob.attach(child.pid, expectExecutable: r'C:\no\such\mihomo.exe'),
      throwsA(isA<CoreJobException>()),
    );
    expect(await _exitedSoon(child), isFalse);
  });

  test('a missing pid throws', () {
    expect(() => CoreJob.attach(0x7FFFFFF0), throwsA(isA<CoreJobException>()));
  });
}
