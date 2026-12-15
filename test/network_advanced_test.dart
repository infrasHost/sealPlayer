import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/network_advanced.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';

class _Core extends Fake implements CoreProcess {
  final _exit = Completer<int>();
  @override
  bool get alive => !_exit.isCompleted;
  @override
  Future<int> get exited => _exit.future;
  @override
  Future<void> stop() async {
    if (alive) _exit.complete(0);
  }

  @override
  String get authority => '127.0.0.1:10001';
}

class _Boot extends NetworkBoot {
  _Boot(Box<Object?> box, bool Function() playing)
    : super(
        box,
        () async => null,
        (_) async {},
        Directory('.'),
        isPlaying: playing,
      );
  int launches = 0;
  @override
  Future<CoreProcess> launch(NetworkProfile profile) async {
    launches++;
    return _Core();
  }
}

void main() {
  late _Boot boot;
  bool playing = false;
  setUp(() async {
    playing = false;
    boot = _Boot(
      await Hive.openBox<Object?>('advanced', bytes: Uint8List(0)),
      () => playing,
    );
    await boot.apply(const NetworkProfile(NetworkMode.direct), save: false);
  });
  tearDown(() async {
    await boot.shutdown();
    await boot.box.close();
  });
  Future<void> mount(WidgetTester tester, String lang) async {
    tester.view.physicalSize = Size(lang == 'zh' ? 900 : 368, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FluentApp(
        theme: sealTheme,
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        home: ScaffoldPage(
          content: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: boot,
              builder: (_, _) => NetworkAdvanced(boot: boot),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder control) async {
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  testWidgets('advanced blocks restarts and geo downloads during playback', (
    tester,
  ) async {
    playing = true;
    await mount(tester, 'zh');
    await tap(tester, find.text('立即更新'));
    expect(find.textContaining('停止播放后'), findsOneWidget);
    await tap(tester, find.text('重启内核'));
    expect(boot.launches, 1);
    await tap(tester, find.byType(SettingsSwitch).first);
    expect(boot.profile!.ipv6, isTrue);
    playing = false;
    await tap(tester, find.byType(SettingsSwitch).first);
    expect(boot.profile!.ipv6, isFalse);
    await tap(tester, find.byType(SettingsSwitch).last);
    expect(boot.profile!.dns, isTrue);
    await tap(tester, find.text('重启内核'));
    expect(boot.launches, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow settings share probe editing and save log preferences', (
    tester,
  ) async {
    await mount(tester, 'en');
    final edit = find.text('Test settings');
    await tester.ensureVisible(edit);
    Focus.of(tester.element(edit)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final fields = find.byType(TextBox);
    await tester.enterText(fields.first, 'https://test.example/ok');
    await tester.enterText(fields.last, '9000');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Save'));
    expect(boot.profile!.probeUrl, 'https://test.example/ok');
    expect(boot.profile!.timeout, 9000);
    await tap(tester, find.text('4'));
    await tap(tester, find.text('3').last);
    expect(boot.profile!.parallelism, 3);
    await tap(tester, find.text('Debug'));
    await tap(tester, find.text('Warning').last);
    expect(boot.monitor.logLevel, 'warning');
    expect(boot.box.get('mihomo.logLevel'), 'warning');
    await tap(tester, find.text('500'));
    await tap(tester, find.text('1000').last);
    expect(boot.monitor.logLimit, 1000);
    expect(boot.box.get('mihomo.logLimit'), 1000);
    expect(tester.takeException(), isNull);
  });
}
