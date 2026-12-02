import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/features/servers/server_picker.dart';

const _servers =
    '[{"id":"s1:u1","name":"Alpha","username":"ann","userId":"u1","routes":[{"name":"","url":"http://a.test"}],"route":0},'
    '{"id":"s2:u2","name":"Beta","username":"bob","userId":"u2","routes":[{"name":"","url":"http://b.test"}],"route":0}]';

void main() {
  late Box<Object?> state;

  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    state.put('locale', 'zh');
    state.put('servers', _servers);
  });
  tearDown(Hive.close);

  Widget app(Widget child) => ProviderScope(
    overrides: [stateBoxProvider.overrideWithValue(state)],
    child: FluentApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ScaffoldPage(content: Center(child: child)),
    ),
  );

  testWidgets('opens, selects, hands off remove and applies list prefs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final selected = <String>[];
    final removed = <String>[];
    var added = 0;
    var debugged = 0;

    await tester.pumpWidget(
      app(
        ServerPicker(
          buttonBuilder: (context, open) => Button(
            key: const Key('bar'),
            onPressed: open,
            child: const Text('bar'),
          ),
          onSelect: (s) => selected.add(s.id),
          onEdit: (_) {},
          onRoutes: (_) {},
          onRemove: (s) => removed.add(s.id),
          onAdd: () => added++,
          onDebug: () => debugged++,
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('bar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('serverPickerList')), findsOneWidget);

    // Name ascending by default.
    final alpha = tester.getTopLeft(find.byKey(const Key('serverRow.s1:u1')));
    final beta = tester.getTopLeft(find.byKey(const Key('serverRow.s2:u2')));
    expect(alpha.dy, lessThan(beta.dy));

    // Gear flips the local order and compact density without touching servers.
    await tester.tap(find.byKey(const Key('serverListPrefs')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('listNameDesc')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('serverListPrefs')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('listCompact')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('serverRow.s2:u2'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('serverRow.s1:u1'))).dy),
    );
    expect(state.get('serverPicker.nameDescending'), true);
    expect(state.get('serverPicker.compact'), true);

    expect(find.byKey(const Key('serverPickerFlyout')), findsOneWidget);
    // Row tap closes and hands off the selection.
    await tester.tap(find.byKey(const Key('serverRow.s1:u1')));
    await tester.pumpAndSettle();
    expect(selected, ['s1:u1']);
    expect(find.byKey(const Key('serverPickerFlyout')), findsNothing);

    // Ellipsis does not select; remove hands off without switching.
    await tester.tap(find.byKey(const Key('bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('serverMore.s1:u1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('serverRemoveLocal')));
    await tester.pumpAndSettle();
    expect(selected, ['s1:u1']);
    expect(removed, ['s1:u1']);
    expect(find.byKey(const Key('serverPickerFlyout')), findsNothing);

    // Footer entries are equal-width, close first and then run.
    await tester.tap(find.byKey(const Key('bar')));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const Key('serverAdd'))).width,
      tester.getSize(find.byKey(const Key('serverDebug'))).width,
    );
    await tester.tap(find.byKey(const Key('serverAdd')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('serverDebug')));
    await tester.pumpAndSettle();
    expect([added, debugged], [1, 1]);

    // Esc closes without an action.
    await tester.tap(find.byKey(const Key('bar')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('serverPickerFlyout')), findsNothing);
    expect(selected, ['s1:u1']);

    // Focus came back to the bar: Enter opens again.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('serverPickerFlyout')), findsOneWidget);
  });

  testWidgets('fits a narrow window', (tester) async {
    tester.view.physicalSize = const Size(300, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      app(
        ServerPicker(
          buttonBuilder: (context, open) => Button(
            key: const Key('bar'),
            onPressed: open,
            child: const Text('bar'),
          ),
          onSelect: (_) {},
          onEdit: (_) {},
          onRoutes: (_) {},
          onRemove: (_) {},
          onAdd: () {},
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('bar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('serverPickerFlyout')), findsOneWidget);
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byKey(const Key('serverPickerFlyout')));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(300));
    expect(rect.bottom, lessThanOrEqualTo(500));
  });
}
