// The shared rail: arrows and drag page horizontally; the wheel scrolls the page.
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/window_chrome.dart' show WindowGlass;
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/widgets/media.dart';
import 'package:sealplayer2/core/widgets/section_rail.dart';

import 'support/fake_emby.dart';

Widget _page(Widget child, {ScrollController? page}) => ProviderScope(
      overrides: [embyProvider.overrideWithValue(stubClient(StubHttpAdapter((_) => emptyItems())))],
      child: FluentApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => ScaffoldPage(
              content: page == null
                  ? SingleChildScrollView(child: child)
                  : SingleChildScrollView(controller: page, child: child),
            ),
          ),
        ]),
      ),
    );

double _opacity(WidgetTester tester, IconData icon) => tester
    .widget<AnimatedOpacity>(find.ancestor(of: find.byIcon(icon), matching: find.byType(AnimatedOpacity)))
    .opacity;

ScrollableState _rail(WidgetTester tester) => tester.state<ScrollableState>(
      find.descendant(of: find.byType(SectionRail), matching: find.byType(Scrollable)),
    );

Widget _row({bool pagerAlways = false}) => MediaRow(
      title: 'Row',
      pager: true,
      pagerAlways: pagerAlways,
      items: [for (var i = 0; i < 12; i++) BaseItem(id: '$i', name: 'Item $i')],
    );

Future<void> _pump(WidgetTester tester, Widget child, {ScrollController? page}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_page(child, page: page));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('always-show arrows need no hover, stay only on the movable side, and are 48/24', (tester) async {
    await _pump(tester, _row(pagerAlways: true));
    expect(_opacity(tester, FluentIcons.chevron_right), 1);
    expect(_opacity(tester, FluentIcons.chevron_left), 0);

    final arrow = find.byIcon(FluentIcons.chevron_right);
    final button = find.ancestor(of: arrow, matching: find.byType(IconButton));
    expect(tester.getSize(button), const Size.square(48));
    expect(tester.getSize(arrow), const Size.square(24));
    final glass = find.ancestor(of: arrow, matching: find.byType(WindowGlass));
    expect(tester.getRect(glass), tester.getRect(button));
    expect(tester.widget<WindowGlass>(glass).radius, 24);
    final focus = FocusTheme.of(tester.element(button));
    expect(focus.borderRadius, BorderRadius.circular(24));
    expect(focus.renderOutside, isFalse);

    await tester.tapAt(tester.getCenter(button) + const Offset(21, 0));
    await tester.pumpAndSettle();
    expect(_rail(tester).position.pixels, greaterThan(500));
    expect(_opacity(tester, FluentIcons.chevron_left), 1);

    final rail = _rail(tester);
    rail.position.jumpTo(rail.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(_opacity(tester, FluentIcons.chevron_right), 0);
    expect(_opacity(tester, FluentIcons.chevron_left), 1);
  });

  testWidgets('the wheel scrolls the page even when the rail can move both ways', (tester) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await _pump(
      tester,
      Column(children: [const SizedBox(height: 200), _row(pagerAlways: true), const SizedBox(height: 2000)]),
      page: page,
    );

    final rail = _rail(tester);
    rail.position.jumpTo(100);
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(
      PointerScrollEvent(position: tester.getCenter(find.byType(SectionRail)), scrollDelta: const Offset(0, 120)),
    );
    await tester.pumpAndSettle();
    expect(page.offset, greaterThan(0));
    expect(rail.position.pixels, 100);
    await tester.sendEventToBinding(
      PointerScrollEvent(position: tester.getCenter(find.byType(SectionRail)), scrollDelta: const Offset(0, -120)),
    );
    await tester.pumpAndSettle();
    expect(page.offset, 0);
    expect(rail.position.pixels, 100);
  });

  testWidgets('MediaRow without pagerAlways keeps the home hover behaviour', (tester) async {
    await _pump(tester, _row());
    expect(_opacity(tester, FluentIcons.chevron_right), 0);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(MediaCard).first));
    await tester.pumpAndSettle();
    expect(_opacity(tester, FluentIcons.chevron_right), 1);
  });
}
