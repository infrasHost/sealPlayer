import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/core/servers/servers.dart';

import 'support/fake_emby.dart';

Widget _page(Widget child) => ProviderScope(
      overrides: [
        currentServerProvider.overrideWithValue(null),
        embyProvider.overrideWithValue(stubClient(StubHttpAdapter((_) => emptyItems()))),
      ],
      child: FluentApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (context, state) => ScaffoldPage(content: SingleChildScrollView(child: child))),
          GoRoute(path: '/item/:id', builder: (context, state) => const ScaffoldPage()),
        ]),
      ),
    );

Future<void> _pumpRow(WidgetTester tester, [Widget? child]) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_page(child ?? MediaRow(
    title: 'Row',
    pager: true,
    items: [for (var i = 0; i < 12; i++) BaseItem(id: '$i', name: 'Item $i')],
  )));
  await tester.pumpAndSettle();
}

double _opacity(WidgetTester tester, IconData icon) => tester
    .widget<AnimatedOpacity>(find.ancestor(of: find.byIcon(icon), matching: find.byType(AnimatedOpacity)))
    .opacity;

ScrollableState _row(WidgetTester tester) => tester.state<ScrollableState>(
      find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)),
    );

void main() {
  testWidgets('a long result list only warms the first batch before scrolling', (tester) async {
    final items = List.generate(400, (index) => BaseItem(id: '$index', name: 'Item $index'));
    final requested = <BaseItem>[];
    await _pumpRow(tester, AsyncItems(
      value: AsyncData(items),
      onRetry: () {},
      artwork: (item) {
        requested.add(item);
        return EmbyImage.card(item);
      },
      builder: (items) => MediaRow(title: 'Results', items: items),
    ));
    expect(requested, items.take(24));
    expect(find.text('Item 23').hitTestable(), findsNothing);
    final position = _row(tester).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Item 399').hitTestable(), findsOneWidget);
    expect(find.text('Item 390', skipOffstage: false), findsOneWidget);
  });

  testWidgets('no scrollbar, and the arrows only show on hover, on the side that can still move', (tester) async {
    await _pumpRow(tester);
    expect(find.byType(Scrollbar), findsNothing);
    expect(_opacity(tester, FluentIcons.chevron_right), 0);
    expect(_opacity(tester, FluentIcons.chevron_left), 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(MediaCard).first));
    await tester.pumpAndSettle();
    expect(_opacity(tester, FluentIcons.chevron_right), 1);
    expect(_opacity(tester, FluentIcons.chevron_left), 0);

    final arrow = find.byIcon(FluentIcons.chevron_right);
    final button = find.ancestor(of: arrow, matching: find.byType(IconButton));
    expect(tester.getSize(button), const Size.square(48));
    expect(tester.getSize(arrow), const Size.square(24));
    await tester.tapAt(tester.getCenter(button) + const Offset(21, 0));
    await tester.pumpAndSettle();
    expect(_row(tester).position.pixels, greaterThan(500));
    expect(_opacity(tester, FluentIcons.chevron_left), 1);

    // To the far end: the forward arrow goes away again.
    final scrollable = _row(tester);
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(_opacity(tester, FluentIcons.chevron_right), 0);
    expect(_opacity(tester, FluentIcons.chevron_left), 1);
  });

  testWidgets('keyboard focus on the arrows shows them without the pointer', (tester) async {
    await _pumpRow(tester);
    // Park in the middle so both arrows can act.
    final row = _row(tester);
    row.position.jumpTo(row.position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    expect(_opacity(tester, FluentIcons.chevron_left), 0);
    expect(_opacity(tester, FluentIcons.chevron_right), 0);

    IconData? focusedIcon() {
      final button = FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<IconButton>();
      return (button?.child as Icon?)?.icon;
    }

    // Tab past the page chrome; the first arrow in the order stops the walk.
    for (var i = 0; i < 8 && focusedIcon() != FluentIcons.chevron_left; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(focusedIcon(), FluentIcons.chevron_left);
    // Once the keyboard is in the row, both available arrows show.
    expect(_opacity(tester, FluentIcons.chevron_left), 1);
    expect(_opacity(tester, FluentIcons.chevron_right), 1);

    final before = _row(tester).position.pixels;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_row(tester).position.pixels, lessThan(before));
  });
}
