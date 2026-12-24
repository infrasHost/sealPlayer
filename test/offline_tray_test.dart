import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/emby/models/media_source_info.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/router.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/beacon/beacon.dart';
import 'package:sealplayer2/features/offline/offline_controls.dart';
import 'package:sealplayer2/features/offline/offline_manager.dart';
import 'package:sealplayer2/features/offline/offline_paths.dart';
import 'package:sealplayer2/features/offline/offline_record.dart';
import 'package:sealplayer2/features/tray/window_controller.dart';
import 'package:sealplayer2/player/playback_session.dart';

class _Player extends Fake implements PlaybackSession {
  @override
  Future<void> close() async => PlaybackSession.active = null;
}

class _Room extends Fake implements BeaconRoom {}

class _Party extends Fake implements Beacon {
  @override
  bool busy = false;
  @override
  BeaconRoom? room = _Room();

  @override
  Future<void> leave({bool close = false}) async => room = null;
}

class _Settings extends Fake implements Box<Object?> {
  final prefs = <String, Object?>{};
  Completer<void>? saving;
  int flushes = 0;

  @override
  Object? get(dynamic key, {Object? defaultValue}) =>
      prefs[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, Object? value) async => prefs[key] = value;

  @override
  Future<void> flush() async {
    flushes++;
    await saving?.future;
  }
}

class _Downloads extends OfflineManager {
  Completer<void>? pausing;
  int pauses = 0;

  @override
  Map<String, OfflineRecord> build() => {};

  void update(String name, DownloadStatus status) {
    final row = OfflineRecord(
      dir: '',
      serverId: 'a',
      serverName: 'Server',
      item: BaseItem(id: name, name: name),
      source: MediaSourceInfo(id: 'source'),
      video: 'video.mp4',
      createdAt: DateTime.utc(2026),
      status: status,
    );
    state = {...state, row.id: row};
  }

  @override
  Future<void> pauseAll() async {
    pauses++;
    await pausing?.future;
  }
}

void main() {
  const channel = MethodChannel('sealplayer/window');
  late _Settings settings;
  late _Downloads downloads;
  late List<MethodCall> calls;
  Iterable<Object?> messages(String method) =>
      calls.where((c) => c.method == method).map((c) => c.arguments);

  Future<void> send(String method) => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method)),
        null,
      );

  Future<void> launch(
    WidgetTester tester, {
    _Party? party,
    String ordinary = 'exit',
    String active = 'ask',
    String locale = 'zh',
  }) async {
    settings = _Settings();
    settings.prefs[prefCloseAction.key] = ordinary;
    settings.prefs[prefDownloadClose.key] = active;
    downloads = _Downloads();
    calls = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(settings),
          offlineProvider.overrideWith(() => downloads),
          if (party != null) beaconProvider.overrideWithValue(party),
          routerProvider.overrideWithValue(router),
        ],
        child: FluentApp.router(
          theme: sealTheme,
          locale: Locale(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            FluentLocalizations.delegate,
          ],
          routerConfig: router,
          builder: (_, child) => WindowController(child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'an update waits for tasks and quits only after a successful launch',
    (tester) async {
      final party = _Party();
      await launch(tester, party: party);
      downloads.update('A', DownloadStatus.downloading);
      final context = tester.element(find.byType(Navigator).first);
      final scope = ProviderScope.containerOf(context, listen: false);
      scope.read(beaconProvider);
      PlaybackSession.active = _Player();
      addTearDown(() => PlaybackSession.active = null);
      await expectLater(
        WindowController.quitForUpdate(context, () async {
          expect(downloads.pauses, 1);
          expect(PlaybackSession.active, isNull);
          expect(party.room, isNull);
          expect(settings.flushes, 1);
          expect(messages('quit'), isEmpty);
          throw const ProcessException('setup.exe', []);
        }),
        throwsA(isA<ProcessException>()),
      );
      expect(messages('quit'), isEmpty);
      final started = Completer<void>();
      final retry = WindowController.quitForUpdate(
        context,
        () => started.future,
      );
      await tester.pump();
      expect(messages('quit'), isEmpty);
      started.complete();
      await tester.pump();
      await retry;
      expect(messages('quit'), hasLength(1));
    },
  );

  testWidgets(
    'queued downloads ask each time without changing either setting',
    (tester) async {
      await launch(tester);
      downloads.update('A', DownloadStatus.queued);
      for (final choice in ['取消', '最小化到托盘继续下载', '暂停下载并退出']) {
        final pending = send('close');
        await tester.pumpAndSettle();
        await send('close');
        await tester.pumpAndSettle();
        expect(find.text('还有影片正在下载'), findsOneWidget);
        expect(
          tester.getSize(find.byType(OfflineIconButton)),
          const Size.square(32),
        );
        expect(tester.getSize(find.byType(FilledButton)).width, lessThan(220));
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();
        await pending;
        expect(settings.prefs[prefCloseAction.key], 'exit');
        expect(settings.prefs[prefDownloadClose.key], 'ask');
        if (choice == '取消') expect(messages('hideToTray'), isEmpty);
        if (choice == '最小化到托盘继续下载') {
          expect(messages('hideToTray').single, '正在后台继续下载，点击托盘图标可返回。');
          await send('shown');
        }
        if (choice != '暂停下载并退出') {
          expect(downloads.pauses, 0);
          expect(messages('quit'), isEmpty);
        }
      }
      expect(downloads.pauses, 1);
      expect(messages('quit'), hasLength(1));
    },
  );

  for (final command in ['close', 'quit']) {
    testWidgets('$command waits for pause and flush before native quit', (
      tester,
    ) async {
      await launch(
        tester,
        ordinary: 'tray',
        active: command == 'close' ? 'exit' : 'tray',
      );
      downloads.update('A', DownloadStatus.reconnecting);
      if (command == 'quit') await send('close');
      downloads.pausing = Completer();
      settings.saving = Completer();
      final pending = send(command);
      await tester.pump();
      await send('quit');
      expect(downloads.pauses, 1);
      expect(settings.flushes, 0);
      expect(messages('quit'), isEmpty);
      downloads.pausing!.complete();
      await tester.pump();
      expect(settings.flushes, 1);
      expect(messages('quit'), isEmpty);
      settings.saving!.complete();
      await tester.pump();
      await pending;
      expect(messages('quit'), hasLength(1));
    });
  }

  testWidgets('failed flush restores the window and allows retry', (
    tester,
  ) async {
    await launch(tester, active: 'tray');
    downloads.update('A', DownloadStatus.downloading);
    await send('close');
    settings.saving = Completer();
    final pending = send('quit');
    await tester.pump();
    settings.saving!.completeError(StateError('disk unavailable'));
    await tester.pump();
    await pending;
    expect(messages('quit'), isEmpty);
    expect(messages('show'), hasLength(1));
    await send('shown');
    settings.saving = null;
    await send('quit');
    expect(messages('quit'), hasLength(1));
  });

  testWidgets(
    'only background transitions notify, with one final batch message',
    (tester) async {
      await launch(tester, active: 'tray');
      downloads.update('Previous', DownloadStatus.downloading);
      downloads.update('Previous', DownloadStatus.failed);
      downloads.update('A', DownloadStatus.verifying);
      downloads.update('B', DownloadStatus.queued);
      await send('close');
      expect(messages('hideToTray'), hasLength(1));
      downloads.update('A', DownloadStatus.completed);
      downloads.update('A', DownloadStatus.completed);
      downloads.update('B', DownloadStatus.downloading);
      downloads.update('B', DownloadStatus.completed);
      await send('shown');
      downloads.update('C', DownloadStatus.downloading);
      downloads.update('C', DownloadStatus.completed);
      expect(messages('notifyTray'), ['下载完成 · A', '全部下载完成 · B']);
      await send('close');
      expect(messages('quit'), hasLength(1));
    },
  );

  testWidgets('a failed item prevents a false all-complete notification', (
    tester,
  ) async {
    await launch(tester, active: 'tray', locale: 'en');
    downloads.update('A', DownloadStatus.downloading);
    downloads.update('B', DownloadStatus.queued);
    await send('close');
    downloads.update('A', DownloadStatus.failed);
    downloads.update('B', DownloadStatus.completed);
    expect(messages('notifyTray'), [
      'Download failed · A',
      'Download complete · B',
    ]);
  });
}
