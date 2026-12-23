import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_monitor.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/network_monitor_views.dart';

class _Core extends Fake implements CoreProcess {
  var events = StreamController<({String level, String message})>.broadcast();
  final closed = <String>[];
  Completer<void>? pending, pendingDisconnect;
  int polls = 0, logStreams = 0;
  bool failing = false;
  bool disconnectFails = false;

  @override
  Stream<({String level, String message})> logs({String level = 'debug'}) {
    logStreams++;
    if (events.isClosed) events = StreamController.broadcast();
    return events.stream;
  }

  @override
  Future<({List<NetworkConnection> rows, int up, int down, int memory})>
  connections() async {
    polls++;
    await pending?.future;
    if (failing) throw StateError('sensitive');
    return (
      up: 500 * polls,
      down: 1024 * polls,
      memory: 2048,
      rows: [
        for (final id in ['Emby', 'Other'])
          if (!closed.contains(id))
            (
              id: id,
              category: id,
              host: '$id.example',
              rule: 'MATCH',
              chain: 'DIRECT',
              start: '2025-08-01T12:00:00Z',
              up: 300,
              down: 1024 * polls,
            ),
      ],
    );
  }

  @override
  Future<void> disconnectConnection(String id) async {
    await pendingDisconnect?.future;
    if (disconnectFails) throw StateError('disconnect');
    closed.add(id);
  }
}

Widget _app(Widget page, {String lang = 'en'}) => FluentApp(
  theme: sealTheme,
  locale: Locale(lang),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    ...AppLocalizations.localizationsDelegates,
    FluentLocalizations.delegate,
  ],
  home: ScaffoldPage(content: SingleChildScrollView(child: page)),
);

void main() {
  test(
    'bundled core supplies live logs and disconnects only the selected request',
    () async {
      final directory = await Directory.systemTemp.createTemp('seal-monitor-');
      addTearDown(() => directory.delete(recursive: true));
      final core = await CoreProcess.start(
        const NetworkProfile(NetworkMode.direct),
        directory,
        null,
        executable: File('third_party/mihomo/mihomo.exe').absolute,
      );
      addTearDown(core.stop);
      final monitor = NetworkMonitor()..attach(core);
      addTearDown(monitor.dispose);
      addTearDown(monitor.observe(logs: true));
      addTearDown(monitor.observe());
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final active = <HttpRequest>[];
      server.listen(active.add);
      final client = fixedProxyClient(
        scopedAuthority(core.authority, emby: true),
      );
      final other = fixedProxyClient(core.authority);
      addTearDown(() => client.close(force: true));
      addTearDown(() => other.close(force: true));
      Future<bool> hold(HttpClient client) async {
        try {
          final request = await client.getUrl(
            Uri.parse('http://127.0.0.1:${server.port}/private-fixture'),
          );
          return (await request.close()).statusCode == 200;
        } on IOException {
          return false;
        }
      }

      final first = hold(client);
      for (var attempt = 0; attempt < 50 && active.isEmpty; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(active, hasLength(1));
      final second = hold(other);
      for (
        var attempt = 0;
        attempt < 50 &&
            (monitor.connections.length < 2 || monitor.logs.isEmpty);
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(monitor.unavailable || monitor.logError, isFalse);
      expect(monitor.logs, isNotEmpty);
      expect(
        monitor.logs.any((row) => row.message.contains('private-fixture')),
        isFalse,
      );
      final emby = monitor.connections.values.singleWhere(
        (row) => row.category == 'Emby',
      );
      expect(emby.host, contains('127.0.0.1'));
      expect(emby.chain, contains('DIRECT'));
      expect(emby.rule, isNotEmpty);
      expect(active, hasLength(2));
      await monitor.disconnect([emby.id]);
      expect(await first.timeout(const Duration(seconds: 4)), isFalse);
      await active.last.response.close();
      expect(await second.timeout(const Duration(seconds: 4)), isTrue);
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    'samples on demand, drops late responses and pending disconnects after a core change',
    (tester) async {
      final first = _Core()..pending = Completer<void>();
      final next = _Core();
      final monitor = NetworkMonitor()..attach(first);
      addTearDown(monitor.dispose);
      expect(first.polls, 0);
      final stop = monitor.observe();
      await tester.pump(const Duration(seconds: 2));
      expect(first.polls, 1);
      monitor.attach(next);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(monitor.total?.down, 2048);
      first.pending!.complete();
      await tester.pump();
      expect(monitor.total?.down, 2048);
      final decision = Completer<bool>();
      final disconnect = monitor.disconnect(
        monitor.connections.keys,
        confirm: () => decision.future,
      );
      monitor.attach(first);
      decision.complete(true);
      await disconnect;
      expect(first.closed, isEmpty);
      expect(next.closed, isEmpty);
      await tester.pump();
      first.pendingDisconnect = Completer<void>();
      final closing = monitor.disconnect(['Emby']);
      monitor.attach(next);
      await tester.pump();
      first.pendingDisconnect!.complete();
      await closing;
      expect(monitor.connections.keys, contains('Emby'));
      monitor.attach(first);
      first.failing = true;
      await tester.pump(const Duration(seconds: 1));
      expect(monitor.unavailable, isTrue);
      stop();
      final polls = first.polls;
      await tester.pump(const Duration(seconds: 2));
      expect(first.polls, polls);
    },
  );

  testWidgets(
    'traffic and connection search share polling and require bulk confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(344, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final core = _Core();
      final monitor = NetworkMonitor()..attach(core);
      addTearDown(monitor.dispose);
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              NetworkTraffic(monitor: monitor),
              NetworkConnections(monitor: monitor),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(core.polls, 1);
      expect(find.textContaining('Memory'), findsOneWidget);
      expect(find.text('Emby.example'), findsOneWidget);
      await tester.enterText(find.byType(TextBox), 'EMBY');
      await tester.pump();
      expect(find.text('Other.example'), findsNothing);
      await tester.tap(find.text('Disconnect all'));
      await tester.pumpAndSettle();
      expect(core.closed, isEmpty);
      final dialog = find.byType(ContentDialog);
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Cancel')),
      );
      await tester.pumpAndSettle();
      expect(core.closed, isEmpty);
      await tester.tap(find.text('Disconnect all'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: dialog, matching: find.text('Disconnect all')),
      );
      await tester.pumpAndSettle();
      expect(core.closed.toSet(), {'Emby'});
      expect(monitor.connections.keys, {'Other'});
      expect(find.text('No matching connections'), findsOneWidget);
      final bulk = find.widgetWithText(Button, 'Disconnect all');
      expect(tester.widget<Button>(bulk).onPressed, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'retries failed and ended log streams with backoff while readers remain',
    (tester) async {
      final core = _Core();
      final monitor = NetworkMonitor()..attach(core);
      addTearDown(monitor.dispose);
      final stop = monitor.observe(logs: true);
      expect(core.events.hasListener, isTrue);
      for (final seconds in [1, 2, 4, 8, 16, 30, 30]) {
        if (seconds == 2) {
          await core.events.close();
        } else {
          core.events.addError(StateError('private'));
        }
        await tester.pump();
        expect(monitor.logError, isTrue);
        await tester.pump(Duration(milliseconds: seconds * 1000 - 1));
        expect(core.events.hasListener, isFalse);
        await tester.pump(const Duration(milliseconds: 1));
        expect(core.events.hasListener, isTrue);
        expect(monitor.logError, isFalse);
      }
      core.events.add((level: 'info', message: 'Ready'));
      core.events.addError(StateError('private'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(core.events.hasListener, isTrue);
      core.events.addError(StateError('private'));
      await tester.pump();
      monitor.pauseLogs(true);
      await tester.pump(const Duration(seconds: 30));
      expect(core.events.hasListener, isFalse);
      stop();
    },
  );

  testWidgets(
    'log retries follow the active core and stop with the last reader',
    (tester) async {
      final first = _Core(), next = _Core();
      final monitor = NetworkMonitor()..attach(first);
      addTearDown(monitor.dispose);
      final stop = monitor.observe(logs: true);
      first.events.addError(StateError('private'));
      await tester.pump();
      monitor.attach(null);
      monitor.attach(next);
      expect(next.events.hasListener, isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(next.logStreams, 1);
      next.events.addError(StateError('private'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(next.logStreams, 2);
      monitor.pauseLogs(true);
      monitor.attach(first);
      expect(first.events.hasListener, isFalse);
      monitor.pauseLogs(false);
      expect(first.logStreams, 2);
      first.events.addError(StateError('private'));
      await tester.pump();
      monitor.logLevel = 'silent';
      await tester.pump(const Duration(seconds: 30));
      expect(first.logStreams, 2);
      monitor.logLevel = 'info';
      first.events.addError(StateError('private'));
      await tester.pump();
      stop();
      await tester.pump(const Duration(seconds: 30));
      expect(first.logStreams, 3);
    },
  );

  testWidgets('log retry is available after an error and resets backoff', (
    tester,
  ) async {
    final core = _Core();
    final monitor = NetworkMonitor()..attach(core);
    addTearDown(monitor.dispose);
    await tester.pumpWidget(_app(NetworkLogs(monitor: monitor)));
    core.events.addError(StateError('private'));
    await tester.pump();
    expect(monitor.logError, isTrue);
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(core.events.hasListener, isTrue);
    expect(monitor.logError, isFalse);
    core.events.addError(StateError('private'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(core.logStreams, 3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('first sample has totals but does not show a zero rate', (
    tester,
  ) async {
    final core = _Core();
    final monitor = NetworkMonitor()..attach(core);
    addTearDown(monitor.dispose);
    final stop = monitor.observe();
    await tester.pump();
    expect(monitor.total, isNotNull);
    expect(monitor.history, isEmpty);
    expect(monitor.rates, isEmpty);
    await tester.pumpWidget(_app(NetworkTraffic(monitor: monitor)));
    await tester.pump();
    expect(find.text('↓ —'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(monitor.history, hasLength(1));
    expect(monitor.rates.keys, contains('Emby'));
    expect(find.text('↓ —'), findsNothing);
    final chart = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter != null &&
          widget.size.height == 0,
    );
    expect(
      tester.renderObject(chart.first),
      paints
        ..circle()
        ..circle(),
    );
    await tester.pumpWidget(const SizedBox());
    stop();
  });

  testWidgets(
    'disconnect removes successes immediately and refreshes failures',
    (tester) async {
      final core = _Core();
      final monitor = NetworkMonitor()..attach(core);
      addTearDown(monitor.dispose);
      final stop = monitor.observe();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(monitor.rates.keys, contains('Emby'));
      core.disconnectFails = true;
      await monitor.disconnect(['Emby']);
      await tester.pump();
      expect(monitor.disconnectFailed, isTrue);
      expect(core.polls, 3);
      expect(monitor.connections.keys, {'Emby', 'Other'});
      core.disconnectFails = false;
      core.pending = Completer<void>();
      await monitor.disconnect(['Emby']);
      expect(monitor.disconnectFailed, isFalse);
      expect(core.polls, 4);
      expect(monitor.connections.keys, {'Other'});
      expect(monitor.rates.keys, {'Other'});
      core.pending!.complete();
      await tester.pump();
      expect(monitor.connections.keys, {'Other'});
      await tester.pump(const Duration(seconds: 1));
      expect(core.polls, 5);
      stop();
    },
  );

  testWidgets(
    'log stream is scoped, bounded, filtered and redacted before display and copy',
    (tester) async {
      tester.view.physicalSize = const Size(340, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final core = _Core();
      final monitor = NetworkMonitor()
        ..attach(core)
        ..logLimit = 100;
      addTearDown(monitor.dispose);
      String? clipboard;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(_app(NetworkLogs(monitor: monitor), lang: 'zh'));
      for (var index = 0; index < 120; index++) {
        core.events.add((level: 'debug', message: 'line $index'));
      }
      for (final message in [
        'https://host.example/private',
        'X-Emby-Token: private',
        'Authorization: Basic private',
        'user:private@example.com',
      ]) {
        core.events.add((level: 'warning', message: message));
      }
      core.events.add((level: 'info', message: 'Connected'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 210));
      expect(core.polls, 0);
      expect(monitor.logs.length, 100);
      expect(monitor.logs.toString(), isNot(contains('private')));
      expect(
        monitor.logs.where((row) => row.message == '[redacted]').length,
        4,
      );
      await tester.tap(find.text('暂停'));
      await tester.pumpAndSettle();
      expect(core.events.hasListener, isFalse);
      await tester.enterText(find.byType(TextBox), 'connect');
      await tester.pump();
      await tester.tap(find.text('复制'));
      await tester.pumpAndSettle();
      expect(clipboard, endsWith('[Info] Connected'));
      expect(clipboard, isNot(contains('Debug')));
      await tester.tap(find.text('继续'));
      await tester.pumpAndSettle();
      expect(core.events.hasListener, isTrue);
      await tester.tap(find.text('清空'));
      await tester.pumpAndSettle();
      expect(monitor.logs, isEmpty);
      await tester.pumpWidget(const SizedBox());
      expect(core.events.hasListener, isFalse);
      expect(tester.takeException(), isNull);
      await core.events.close();
    },
  );
}
