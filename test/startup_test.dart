import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/storage/secret.dart';
import 'package:sealplayer2/features/startup/startup.dart';

void main() {
  testWidgets('local startup renders first and retries a failed read once', (
    tester,
  ) async {
    final local = Completer<Widget>();
    final retry = Completer<Widget>();
    var calls = 0;
    await tester.pumpWidget(
      Startup(initialize: () => ++calls == 1 ? local.future : retry.future),
    );
    await tester.pump();
    expect(find.byType(StartupProgress), findsOneWidget);
    expect(find.byType(WindowChromeButtons), findsOneWidget);
    expect(calls, 1);
    local.completeError(StateError('private-value'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private-value'), findsNothing);
    expect(find.byType(InfoBar), findsOneWidget);
    expect(find.byType(WindowChromeButtons), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(calls, 2);
    expect(find.byType(StartupProgress), findsOneWidget);
    retry.complete(const SizedBox(key: Key('admitted')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admitted')), findsOneWidget);
  });

  testWidgets('startup close waits for shutdown and ignores repeated clicks', (
    tester,
  ) async {
    const window = MethodChannel('sealplayer/window');
    final messenger = tester.binding.defaultBinaryMessenger;
    final methods = <String>[];
    messenger.setMockMethodCallHandler(window, (call) async {
      methods.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(window, null));
    final stopping = Completer<void>();
    var closes = 0;
    await tester.pumpWidget(
      StartupWindow(
        onClose: () {
          closes++;
          return stopping.future;
        },
        builder: (context, quit) =>
            Button(onPressed: quit, child: const Text('Exit')),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      methods,
      containsAll([
        'setCloseHandled',
        'chromeEnable',
        'chromeBounds',
        'chromeDrag',
      ]),
    );
    await tester.tap(find.text('Exit'));
    await tester.tap(find.text('Exit'));
    expect(closes, 1);
    expect(methods, isNot(contains('quit')));
    stopping.complete();
    await tester.pumpAndSettle();
    expect(methods.where((method) => method == 'quit'), hasLength(1));
  });

  test(
    'a failed Windows credential read cannot remove the encrypted file',
    () async {
      final directory = await Directory.systemTemp.createTemp('startup-read-');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/flutter_secure_storage.dat');
      final first = await readStartupSecrets(
        directory.path,
        () async => throw StateError('missing'),
      );
      expect(first, isEmpty);
      await file.writeAsBytes([1, 2, 3]);
      await expectLater(
        readStartupSecrets(directory.path, () async {
          await file.delete();
          return {};
        }),
        throwsA(isA<FileSystemException>()),
      );
      expect(await file.readAsBytes(), [1, 2, 3]);
      final values = await readStartupSecrets(directory.path, () async {
        expect(await file.readAsBytes(), [1, 2, 3]);
        return const {'token.fixture': 'fixture'};
      });
      expect(values.remove('token.fixture'), 'fixture');
      await file.delete();
    },
    skip: !Platform.isWindows,
  );
}
