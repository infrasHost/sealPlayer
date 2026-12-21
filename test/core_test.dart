import 'package:sealplayer2/core/widgets/glass_menu.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/app.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/log/app_log.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/pref.dart';
import 'package:sealplayer2/player/player_prefs.dart';

import 'support/fake_emby.dart';

void main() {
  late Box<Object?> box;

  // In memory: file writes started inside testWidgets' fake clock never complete.
  setUp(() async => box = await Hive.openBox<Object?>('state', bytes: Uint8List(0)));
  tearDown(Hive.close);

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [stateBoxProvider.overrideWithValue(box)]);
    addTearDown(c.dispose);
    return c;
  }

  test('English counts use the singular only for one', () {
    final l = lookupAppLocalizations(const Locale('en'));
    expect(l.libraryItemCount(1), '1 item');
    expect(l.libraryItemCount(0), '0 items');
    expect(l.danmakuLoaded('Film', 1), 'Film · 1 comment');
    expect(l.onlineSubDownloads(2), '2 downloads');
    expect(l.settingsFontsHint(1), contains('1 file in'));
    expect(l.traktPending(1), '1 watched item waiting to sync');
    expect(l.netGroupSummary(1, 2), '1 node · 2 groups');
  });

  test('Pref falls back, persists, and ignores a stored value of the wrong type', () {
    final pref = Pref<int>('volume', 100);
    expect(container().read(pref.provider), 100);

    container().read(pref.provider.notifier).set(40);
    expect(box.get('volume'), 40);
    expect(container().read(pref.provider), 40);

    box.put('volume', 'loud');
    expect(container().read(pref.provider), 100);
  });

  test('verbose mpv logs discard whole URLs, query strings, and sensitive headers', () {
    for (final line in [
      'GET /relay/abc?ticket=private HTTP/1.1',
      'Opening https://user:private@host/file',
      'Authorization: Basic private', 'X-Emby-Token: private',
      '"password":"private"', 'Cookie: private', 'api_key=private',
      'http-header-fields=custom: private', 'Bearer private',
    ]) {
      expect(AppLog.redactPlayerLog(line), isNot(contains('private')));
    }
    expect(AppLog.redactPlayerLog('[vd/v] decoded hevc frame'), contains('decoded hevc frame'));
  });

  test('redactSecrets removes tokens and shortens identifiers', () {
    const line = 'GET /Videos/1/stream?api_key=abc123&DeviceId=0123456789 '
        'X-Emby-Token: zzz authorization: Bearer aaa.bbb password=hunter2';
    final out = AppLog.redactSecrets(line);
    for (final secret in ['abc123', 'zzz', 'aaa.bbb', 'hunter2', '0123456789']) {
      expect(out, isNot(contains(secret)));
    }
    expect(out, contains('DeviceId=0123...'));
    expect(out, contains('/Videos/1/stream'));
  });

  testWidgets('shell navigates to settings and switches language', (tester) async {
    box.put(
      'servers',
      '[{"id":"s","name":"Home","username":"me","userId":"user-1","routes":[{"name":"","url":"http://example.test"}]}]',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        stateBoxProvider.overrideWithValue(box),
        cacheBoxProvider.overrideWithValue(await Hive.openBox<Object?>('cache', bytes: Uint8List(0))),
        deviceIdProvider.overrideWithValue('test-device'),
        supportDirProvider.overrideWithValue(Directory.systemTemp.path),
        // The real one loads libmpv, which tests do not have.
        audioDevicesProvider.overrideWith((ref) async => const []),
        embyProvider.overrideWithValue(stubClient(StubHttpAdapter((_) => emptyItems()))),
      ],
      child: const SealApp(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(FluentIcons.settings));
    await tester.pumpAndSettle();
    expect(find.byType(GlassCombo<String>), findsWidgets);

    final language = find.byType(GlassCombo<String>).first;
    final trigger = tester.getRect(language);
    final page = ModalRoute.of(tester.element(language))!;
    await tester.tap(language);
    await tester.pumpAndSettle();
    expect(page.secondaryAnimation!.value, 0);
    final menu = tester.getRect(find.byType(GlassMenu));
    expect(menu.left, trigger.left);
    expect(menu.width, trigger.width);
    for (final row in find.byType(GlassMenuRow).evaluate()) {
      expect(row.size!.width, menu.width - 14);
    }
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();

    expect(box.get('locale'), 'en');
    expect(find.text('Settings'), findsWidgets);
  });
}
