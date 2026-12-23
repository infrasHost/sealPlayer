import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/net/core_process.dart';
import 'package:sealplayer2/core/net/network_boot.dart';
import 'package:sealplayer2/core/net/network_geo.dart';
import 'package:sealplayer2/core/net/network_profile.dart';
import 'package:sealplayer2/core/net/proxy.dart';
import 'package:sealplayer2/core/net/subscription_policy.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/network_advanced.dart';
import 'package:sealplayer2/features/settings/settings_widgets.dart';

class _Core extends Fake implements CoreProcess {
  _Core(this.authority);
  @override
  final String authority;
  final _exit = Completer<int>();
  @override
  bool get alive => !_exit.isCompleted;
  @override
  Future<int> get exited => _exit.future;
  @override
  Future<void> stop() async {
    if (alive) _exit.complete(0);
  }
}

class _Geo extends Fake implements NetworkGeo {
  final hashes = {'GeoIP.dat': 'next-ip', 'GeoSite.dat': 'next-site'};
  int published = 0;

  @override
  Future<DateTime?> updated() async => null;

  @override
  Future<void> update(
    HttpClient client, {
    Future<void> Function(Map<String, String>, void Function())? validate,
  }) => validate!(hashes, () => published++);
}

class _Boot extends NetworkBoot {
  _Boot(Box<Object?> box, bool Function() playing, VoidCallback save)
    : super(
        box,
        () async => null,
        (_) async => save(),
        Directory('.'),
        isPlaying: playing,
      );
  final cores = <_Core>[];
  int get launches => cores.length;
  bool failLaunch = false;
  @override
  final _Geo geo = _Geo();
  @override
  Future<CoreProcess> launchWithGeo(
    NetworkProfile profile,
    Map<String, String>? hashes,
  ) async {
    if (hashes != null) {
      expect(hashes, geo.hashes);
      if (failLaunch) throw const FormatException('geo');
    }
    final core = _Core('127.0.0.1:${10001 + launches}');
    cores.add(core);
    return core;
  }
}

void main() {
  late _Boot boot;
  bool playing = false;
  VoidCallback? onSave;
  setUp(() async {
    playing = false;
    onSave = null;
    boot = _Boot(
      await Hive.openBox<Object?>('advanced', bytes: Uint8List(0)),
      () => playing,
      () => onSave?.call(),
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

  test('Geo update publishes only after a successful core switch', () async {
    final policy = await readSubscriptionPolicy('''
proxies: [{name: West, type: http, server: west.example}]
rules: ['GEOIP,CN,DIRECT', 'GEOSITE,CN,DIRECT', 'MATCH,West']
''', fetch: (_) async => throw StateError('unexpected request'));
    final feed = NetworkFeed(
      'local:rules',
      policy.nodes,
      policy: policy,
      useRules: true,
    );
    await boot.apply(
      NetworkProfile(
        NetworkMode.subscription,
        address: feed.url,
        selected: 'West',
        nodes: feed.nodes,
        feeds: [feed],
      ),
      save: false,
    );
    final original = boot.cores.last;
    Future<void> rejected(String reason) async {
      await expectLater(boot.updateGeo(), throwsA(isA<SubscriptionFailure>()));
      expect(boot.notice, reason);
      expect(boot.geo.published, 0);
      expect(currentCoreAuthority, original.authority);
      expect(boot.cores.where((core) => core.alive), [original]);
    }

    boot.failLaunch = true;
    await rejected('geo');
    boot.failLaunch = false;
    onSave = () => playing = true;
    await rejected('playing');
    playing = false;
    onSave = () => throw StateError('save');
    await rejected('save');
    onSave = null;
    await boot.updateGeo();
    expect(boot.geo.published, 1);
    expect(original.alive, isFalse);
    expect(boot.cores.last.alive, isTrue);
    expect(currentCoreAuthority, boot.cores.last.authority);
  });

  testWidgets(
    'advanced allows global Geo updates but blocks restarts during playback',
    (tester) async {
      playing = true;
      await mount(tester, 'zh');
      await tap(tester, find.text('立即更新'));
      expect(boot.geo.published, 1);
      expect(boot.launches, 1);
      await tap(tester, find.text('重启网络服务'));
      expect(find.textContaining('停止播放后'), findsOneWidget);
      expect(boot.launches, 1);
      await tap(tester, find.byType(SettingsSwitch).first);
      expect(boot.profile!.ipv6, isTrue);
      playing = false;
      await tap(tester, find.byType(SettingsSwitch).first);
      expect(boot.profile!.ipv6, isFalse);
      await tap(tester, find.byType(SettingsSwitch).last);
      expect(boot.profile!.dns, isTrue);
      await tap(tester, find.text('重启网络服务'));
      expect(boot.launches, 4);
      expect(tester.takeException(), isNull);
    },
  );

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
