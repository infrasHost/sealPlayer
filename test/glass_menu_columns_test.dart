
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/widgets/glass_menu.dart';

/// A group of `size` commands under one name, as the player builds them.
MenuFlyoutSubItem group(String name, int size) => MenuFlyoutSubItem(
  text: Text(name),
  items: (_) => [
    for (var i = 0; i < size; i++)
      MenuFlyoutItem(text: Text('$name $i'), onPressed: () {}),
  ],
);

Future<void> pumpMenu(WidgetTester t, List<MenuFlyoutItemBase> items, Size size) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    FluentApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      home: ScaffoldPage(
        content: Center(child: GlassMenu(overVideo: true, items: items)),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a settled dialog menu matches both painted edges inside a scaled window', (tester) async {
    await tester.pumpWidget(Transform.scale(
      scale: .9,
      child: FluentApp(
        home: Builder(builder: (context) => Button(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => Center(
              child: SizedBox(
                width: 320,
                child: GlassCombo<String>(
                  value: 'PNG',
                  isExpanded: true,
                  items: const [
                    ComboBoxItem(value: 'PNG', child: Text('PNG')),
                    ComboBoxItem(value: 'JPG', child: Text('JPG')),
                  ],
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
          child: const Text('Open'),
        )),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final combo = find.byType(GlassCombo<String>);
    final trigger = tester.getRect(combo);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getRect(combo), trigger);
    await tester.tap(combo);
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byType(GlassMenu));
    expect(menu.left, closeTo(trigger.left, .01));
    expect(menu.right, closeTo(trigger.right, .01));
  });

  testWidgets('short selections keep room for longer options', (tester) async {
    await tester.pumpWidget(FluentApp(
      home: Center(
        child: GlassCombo<String>(
          value: 'ASSRT',
          items: const [
            ComboBoxItem(value: 'ASSRT', child: Text('ASSRT')),
            ComboBoxItem(value: 'OpenSubtitles', child: Text('OpenSubtitles')),
          ],
          onChanged: (_) {},
        ),
      ),
    ));
    final trigger = tester.getRect(find.byType(GlassCombo<String>));
    final arrow = find.descendant(of: find.byType(FlyoutChevron), matching: find.byType(RotationTransition));
    double turns() => tester.widget<RotationTransition>(arrow).turns.value;
    expect(turns(), 0);
    await tester.tap(find.text('ASSRT'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(turns(), inExclusiveRange(0, .5));
    await tester.pumpAndSettle();
    expect(turns(), .5);
    final menu = tester.getRect(find.byType(GlassMenu));
    expect(menu.width, trigger.width);
    expect(menu.left, trigger.left);
    final option = find.text('OpenSubtitles').hitTestable();
    expect(tester.getSize(option).height, tester.getSize(find.text('ASSRT').last).height);
    await tester.tapAt(menu.bottomRight - const Offset(12, 24));
    await tester.pumpAndSettle();
    expect(turns(), 0);
    expect(find.byType(GlassMenu), findsNothing);
  });

  testWidgets('narrow tool entries split 3/2, wider entries stay in one column', (tester) async {
    final tools = [for (final name in ['Speed', 'Audio', 'Episodes', 'Version', 'Route']) group(name, 25)];
    await pumpMenu(tester, tools, const Size(400, 600));
    Offset top(String label) => tester.getTopLeft(find.text(label));
    expect(top('Speed').dx, top('Episodes').dx);
    expect(top('Speed').dy, top('Version').dy);
    expect(top('Route').dx, greaterThan(top('Audio').dx));
    expect(find.text('Episodes').hitTestable(), findsOneWidget);
    await pumpMenu(tester, tools, const Size(800, 600));
    expect(top('Speed').dx, top('Route').dx);
  });

  testWidgets('over video a group opens as a page inside the same menu', (t) async {
    await pumpMenu(t, [group('Speed', 7), group('Audio', 2)], const Size(400, 800));
    expect(t.takeException(), isNull);
    // One row per group, however many commands it holds.
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Speed 0'), findsNothing);
    await t.tap(find.text('Speed'));
    await t.pumpAndSettle();
    // The page replaces the rows in the same surface, which stays open.
    expect(find.byType(GlassMenu), findsOneWidget);
    expect(find.text('Speed 6'), findsOneWidget);
    expect(find.text('Audio'), findsNothing);
    await t.tap(find.text('Back'));
    await t.pumpAndSettle();
    expect(find.text('Speed 6'), findsNothing);
    expect(find.text('Audio'), findsOneWidget);
  });

  testWidgets('a page of any length stays inside the window', (t) async {
    await pumpMenu(t, [group('Speed', 40)], const Size(400, 800));
    await t.tap(find.text('Speed'));
    await t.pumpAndSettle();
    final menu = t.getRect(find.byType(GlassMenu));
    expect(menu.width, lessThanOrEqualTo(400));
    expect(menu.height, lessThanOrEqualTo(800 * .7));
    expect(find.text('Speed 0').hitTestable(), findsOneWidget);
  });

  testWidgets('a browsing menu keeps the Fluent cascade', (t) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final controller = FlyoutController();
    await t.pumpWidget(
      FluentApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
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
