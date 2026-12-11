
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';

/// A group of `size` commands under one name, as the player builds them.
MenuFlyoutSubItem group(String name, int size) => MenuFlyoutSubItem(
  text: Text(name),
  items: (_) => [
    for (var i = 0; i < size; i++)
      MenuFlyoutItem(text: Text('$name $i'), onPressed: () {}),
  ],
);

/// Left edges of every row, grouped into columns: rows in one column share a
/// left edge, so the cluster count is the column count.
Set<int> columnEdges(WidgetTester t, List<String> texts) => {
  for (final text in texts) t.getTopLeft(find.text(text)).dx.round(),
};

int columnOf(WidgetTester t, String text) {
  final edges = columnEdges(t, [text]).single;
  return edges;
}

Future<void> pumpMenu(WidgetTester t, List<MenuFlyoutItemBase> items, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    FluentApp(
      home: ScaffoldPage(
        content: Center(child: GlassMenu(overVideo: true, items: items)),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a narrow player menu splits into two columns without tearing a group', (
    t,
  ) async {
    // Uneven groups: the cut has to land between groups, not inside one.
    await pumpMenu(t, [group('Speed', 7), group('Audio', 2), group('Chapters', 4)], const Size(400, 800));

    expect(t.takeException(), isNull);
    // Every command is on screen without scrolling.
    for (final name in ['Speed 0', 'Speed 6', 'Audio 1', 'Chapters 3']) {
      expect(find.text(name), findsOneWidget);
    }
    // Exactly two columns, and every row of a group shares one left edge.
    final all = [
      for (final name in ['Speed', 'Audio', 'Chapters'])
        for (var i = 0; i < 7; i++)
          if (find.text('$name $i').evaluate().isNotEmpty) '$name $i',
    ];
    expect(columnEdges(t, all).length, 2);
    for (final name in ['Speed', 'Audio', 'Chapters']) {
      final edges = columnEdges(t, [
        for (var i = 0; i < 7; i++)
          if (find.text('$name $i').evaluate().isNotEmpty) '$name $i',
      ]);
      expect(edges.length, 1, reason: '$name is torn across columns');
    }
  });

  testWidgets('the two columns stay balanced and both fit the window', (t) async {
    await pumpMenu(t, [group('Speed', 7), group('Audio', 2), group('Chapters', 4)], const Size(400, 800));
    final menu = t.getRect(find.byType(GlassMenu));
    expect(menu.width, lessThanOrEqualTo(400 - 24));
    expect(menu.height, lessThanOrEqualTo(800 * .7));
    // The cut lands near the middle, so neither column dwarfs the other.
    final rows = [
      for (final name in ['Speed', 'Audio', 'Chapters'])
        for (var i = 0; i < 7; i++)
          if (find.text('$name $i').evaluate().isNotEmpty) '$name $i',
    ];
    final lefts = {for (final text in rows) t.getTopLeft(find.text(text)).dx.round()};
    final counts = <int, int>{for (final x in lefts) x: 0};
    for (final text in rows) {
      counts[t.getTopLeft(find.text(text)).dx.round()] =
          counts[t.getTopLeft(find.text(text)).dx.round()]! + 1;
    }
    final sizes = counts.values.toList()..sort();
    expect(sizes.length, 2);
    expect(sizes[1] - sizes[0], lessThanOrEqualTo(4));
  });

  testWidgets('a wide window keeps one column', (t) async {
    await pumpMenu(t, [group('Speed', 7), group('Audio', 2)], const Size(900, 800));
    final rows = [
      for (final name in ['Speed', 'Audio'])
        for (var i = 0; i < 7; i++)
          if (find.text('$name $i').evaluate().isNotEmpty) '$name $i',
    ];
    expect(columnEdges(t, rows).length, 1);
  });

  testWidgets('a browsing menu keeps the Fluent cascade', (t) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final controller = FlyoutController();
    await t.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: Center(
            child: FlyoutTarget(
              controller: controller,
              child: Button(
                onPressed: () => controller.showFlyout<void>(
                  builder: (_) => GlassMenu(items: [group('Speed', 3)]),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(MenuFlyout), findsOneWidget);
  });

  testWidgets('over video the menu never blurs or shadows', (t) async {
    await pumpMenu(t, [group('Speed', 7), group('Audio', 2)], const Size(400, 800));
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(PhysicalModel), findsNothing);
  });
}
