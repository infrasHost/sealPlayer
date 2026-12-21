import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/storage/watch_history.dart';
import 'package:sealplayer2/features/servers/server_avatar.dart';
import 'package:sealplayer2/features/servers/server_picker.dart';

const _servers =
    '[{"id":"s1:u1","name":"Alpha","username":"ann","userId":"u1","routes":[{"name":"","url":"http://a.test"}],"route":0},'
    '{"id":"s2:u2","name":"Beta","username":"bob","note":"备注","userId":"u2","routes":[{"name":"","url":"http://b.test"}],"route":0}]';

Finder byKey(String key) => find.byKey(Key(key));

Future<void> press(WidgetTester tester, String key) async {
  final button = byKey(key);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  late Box<Object?> state;
  late FlyoutController controller;
  final selected = <String>[];
  final removed = <String>[];
  const alpha = 'serverRow.s1:u1';
  const beta = 'serverRow.s2:u2';
  const prefs = 'serverListPrefs';
  const panel = 'serverPickerFlyout';
  const more = 'serverMore.s2:u2';

  setUp(() async {
    selected.clear();
    removed.clear();
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    await state.put('servers', _servers);
    await state.put('currentServer', 's1:u1');
  });
  tearDown(Hive.close);

  Future<ProviderContainer> openPicker(
    WidgetTester tester, {
    Size size = const Size(1000, 700),
    String locale = 'zh',
    VoidCallback? debug,
    VoidCallback? add,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stateBoxProvider.overrideWithValue(state),
          deviceIdProvider.overrideWithValue('fixture'),
          lastWatchedProvider(
            's2:u2',
          ).overrideWithValue(DateTime(now.year, now.month, now.day - 6)),
        ],
        child: FluentApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ScaffoldPage(
            content: Center(
              child: ServerPicker(
                buttonBuilder: (context, open, flyout) {
                  controller = flyout;
                  return Button(
                    key: const Key('bar'),
                    onPressed: open,
                    child: const Text('bar'),
                  );
                },
                onSelect: (server) => selected.add(server.id),
                onEdit: (_) {},
                onRoutes: (_) {},
                onRemove: (server) => removed.add(server.id),
                onAdd: add ?? () {},
                onDebug: debug,
              ),
            ),
          ),
        ),
      ),
    );
    await press(tester, 'bar');
    return ProviderScope.containerOf(
      tester.element(find.byType(ServerPicker)),
      listen: false,
    );
  }

  testWidgets('local playback updates the picker and its history dialog', (
    tester,
  ) async {
    final root = await openPicker(tester);
    final episode = BaseItem(
      id: 'ep',
      type: 'Episode',
      name: 'Episode',
      seriesName: 'Show',
    );
    final tracker = root.read(watchHistoryProvider.notifier).track('s1:u1');
    tracker.advance(episode, 42, 600);
    tracker.advance(episode, 43, 600);
    await tester.pumpAndSettle();
    expect(find.text('今天看过'), findsOneWidget);
    await press(tester, 'serverMore.s1:u1');
    await press(tester, 'serverHistory');
    expect(byKey('history.ep'), findsOneWidget);
    expect(find.text('Show'), findsOneWidget);
  });

  testWidgets('sort, watch dates and callbacks keep picker and focus in sync', (
    tester,
  ) async {
    var added = 0;
    var debugged = 0;
    final root = await openPicker(
      tester,
      debug: () => debugged++,
      add: () => added++,
    );
    expect(controller.isOpen, isTrue);
    expect(byKey('serverPickerList'), findsOneWidget);
    final bounds = tester.getRect(byKey(panel));
    expect(bounds.width, 352);
    for (final key in [alpha, beta, 'serverAdd']) {
      final rect = tester.getRect(byKey(key));
      expect(rect.left, bounds.left + 12);
      expect(rect.right, bounds.right - 12);
    }
    expect(
      tester.getSize(find.byType(ServerAvatar).first),
      const Size.square(32),
    );
    expect(
      tester.getTopLeft(find.byType(ServerAvatar).first).dx,
      bounds.left + 24,
    );
    expect(tester.getTopRight(byKey(more)).dx, bounds.right - 24);
    expect(find.text('ann'), findsNothing);
    expect(find.text('备注 · 6 天前看过'), findsOneWidget);
    expect(
      tester.getSemantics(byKey(more)).getSemanticsData().label,
      contains('bob'),
    );
    for (final (key, mode) in [
      ('listNameDesc', ServerSort.nameDesc),
      ('listNameAsc', ServerSort.nameAsc),
      ('listRecent', ServerSort.recent),
    ]) {
      await press(tester, prefs);
      expect(byKey('listCompact'), findsNothing);
      await press(tester, key);
      expect(root.read(serverSortProvider), mode);
      expect(state.get('serverPicker.sort'), mode.name);
      expect(
        tester.getTopLeft(byKey(beta)).dy < tester.getTopLeft(byKey(alpha)).dy,
        mode != ServerSort.nameAsc,
      );
    }
    await press(tester, prefs);
    await press(tester, 'listHideWatchDate');
    expect(state.get(prefHideWatchDate.key), true);
    expect(find.text('备注'), findsOneWidget);
    expect(find.textContaining('天前看过'), findsNothing);
    await press(tester, alpha);
    expect(selected, ['s1:u1']);
    expect(controller.isOpen, isFalse);
    await press(tester, 'bar');
    await press(tester, more);
    await press(tester, 'serverRemoveLocal');
    expect(removed, ['s2:u2']);
    expect(controller.isOpen, isFalse);
    await press(tester, 'bar');
    await press(tester, 'serverAdd');
    await press(tester, 'bar');
    await press(tester, prefs);
    await press(tester, 'serverDebug');
    expect([added, debugged], [1, 1]);
    await press(tester, 'bar');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(byKey(panel), findsNothing);
    expect(selected, ['s1:u1']);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(byKey(panel), findsOneWidget);
  });

  testWidgets(
    'only duplicate visible names show an account, even in a narrow window',
    (tester) async {
      final root = await openPicker(tester, size: const Size(300, 400));
      final store = root.read(serversProvider.notifier);
      final servers = root.read(serversProvider);
      const name = '这是一台名称很长的家庭媒体服务器';
      store.put(servers.first.copyWith(alias: name));
      store.put(servers.last.copyWith(alias: name, isPrivate: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('@'), findsNothing);
      await press(tester, prefs);
      await press(tester, 'listShowPrivate');
      expect(find.text('@ann'), findsOneWidget);
      final account = find.text('@bob');
      expect(
        tester.renderObject<RenderParagraph>(account).didExceedMaxLines,
        isFalse,
      );
      expect(
        tester.getTopRight(account).dx,
        lessThan(tester.getTopLeft(byKey(more)).dx),
      );
      expect(find.text('备注 · 6 天前看过'), findsOneWidget);
      expect(
        tester.getSemantics(account).getSemanticsData().label,
        '$name · bob · 备注 · 6 天前看过',
      );
      await press(tester, prefs);
      await press(tester, 'listShowPrivate');
      expect(find.textContaining('@'), findsNothing);
    },
  );

  testWidgets('manual drag and keyboard moves do not switch accounts', (
    tester,
  ) async {
    final root = await openPicker(tester);
    await press(tester, prefs);
    await press(tester, 'listManual');
    final first = byKey(alpha);
    final second = byKey(beta);
    final distance = tester.getCenter(second) - tester.getCenter(first);
    final drag = await tester.startGesture(
      tester.getCenter(first),
      kind: PointerDeviceKind.mouse,
    );
    for (var step = 0; step < 4; step++) {
      await drag.moveBy(distance / 4);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(first).dy,
      greaterThan(tester.getCenter(second).dy),
    );
    expect(root.read(currentServerProvider)?.id, 's1:u1');
    expect(selected, isEmpty);
    final focus = find
        .descendant(of: second, matching: find.byType(FocusableActionDetector))
        .first;
    tester.widget<FocusableActionDetector>(focus).focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(tester.getCenter(first).dy, lessThan(tester.getCenter(second).dy));
    expect(root.read(currentServerProvider)?.id, 's1:u1');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(selected, ['s2:u2']);
  });

  testWidgets(
    'flags apply to just one account and notes open after both menus close',
    (tester) async {
      final root = await openPicker(tester);
      for (final key in [
        'serverStrmDirect',
        'serverDisableImagePreload',
        'serverPrivate',
      ]) {
        await press(tester, more);
        await press(tester, key);
      }
      final edited = root
          .read(serversProvider)
          .singleWhere((server) => server.id == 's2:u2');
      expect(
        edited.strmDirect && edited.disableImagePreload && edited.isPrivate,
        isTrue,
      );
      expect(root.read(currentServerProvider)?.strmDirect, isFalse);
      expect(byKey(beta), findsNothing);
      await press(tester, prefs);
      await press(tester, 'listShowPrivate');
      await press(tester, more);
      await press(tester, 'serverNote');
      expect(byKey(panel), findsNothing);
      expect(byKey('editServerNote'), findsOneWidget);
      expect(selected, isEmpty);
    },
  );

  testWidgets('server menu dividers sit midway between row highlights', (
    tester,
  ) async {
    await openPicker(tester);
    await press(tester, more);
    Rect painted(Finder target) => tester.getRect(
      find.descendant(of: target, matching: find.byType(DecoratedBox)).first,
    );
    const pairs = [
      ('serverPrivate', 'serverStats'),
      ('serverHistory', 'serverStrmDirect'),
      ('serverDisableImagePreload', 'serverPassword'),
    ];
    for (final (index, (above, below)) in pairs.indexed) {
      final line = painted(find.byType(Divider).at(index));
      final gap = line.top - painted(byKey(above)).bottom;
      expect(gap, painted(byKey(below)).top - line.bottom);
      expect(gap, greaterThan(1));
    }
  });

  testWidgets('short English menus stay scrollable and inside the window', (
    tester,
  ) async {
    await openPicker(tester, size: const Size(300, 320), locale: 'en');
    final rect = tester.getRect(byKey(panel));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(300));
    expect(rect.bottom, lessThanOrEqualTo(320));
    await press(tester, more);
    expect(find.text('Watch history'), findsOneWidget);
    await press(tester, 'serverRemoveLocal');
    expect(removed, ['s2:u2']);
    expect(selected, isEmpty);
  });
}
