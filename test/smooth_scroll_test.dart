import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/widgets/smooth_scroll.dart';

Widget _page({
  double height = 2000,
  bool disableAnimations = false,
  Widget? child,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: SmoothScroll(
      child: SingleChildScrollView(
        child: SizedBox(height: height, width: 800, child: child),
      ),
    ),
  ),
);

Future<void> _scroll(
  WidgetTester tester,
  double delta, {
  PointerDeviceKind kind = PointerDeviceKind.mouse,
}) => tester.sendEventToBinding(
  PointerScrollEvent(
    kind: kind,
    position: const Offset(100, 100),
    scrollDelta: Offset(0, delta),
  ),
);

void main() {
  testWidgets(
    'the Windows scrollbar fades after scrolling and wakes up for dragging',
    (tester) async {
      await tester.pumpWidget(
        FluentApp(scrollBehavior: const SealScrollBehavior(), home: _page()),
      );
      await tester.pumpAndSettle();
      final opacity = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((paint) => paint.foregroundPainter)
          .whereType<ScrollbarPainter>()
          .single
          .fadeoutOpacityAnimation;
      expect(opacity.value, 0);
      await _scroll(tester, 120);
      await tester.pumpAndSettle();
      expect(opacity.value, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(opacity.value, 0);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      const thumb = Offset(795, 100);
      await mouse.moveTo(thumb);
      await tester.pumpAndSettle();
      expect(opacity.value, 1);
      await mouse.down(thumb);
      await mouse.moveBy(const Offset(0, 50));
      await mouse.up();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final page = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(page.position.pixels, greaterThan(120));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('the inner list takes the wheel until it reaches its edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _page(
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 200,
            child: SmoothScroll(
              child: ListView(children: const [SizedBox(height: 300)]),
            ),
          ),
        ),
      ),
    );
    final positions = tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    );
    final outer = positions.first.position;
    final inner = positions.last.position;
    await _scroll(tester, 120);
    await tester.pumpAndSettle();
    expect(inner.pixels, 100);
    expect(outer.pixels, 0);
    await _scroll(tester, 120);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(outer.pixels, inExclusiveRange(0, 120));
    await tester.pumpAndSettle();
    expect(inner.pixels, 100);
    expect(outer.pixels, 120);
  });

  testWidgets('opposite ticks before the first frame cancel at both edges', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    final page = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    await _scroll(tester, 120);
    await _scroll(tester, -120);
    await tester.pumpAndSettle();
    expect(page.pixels, 0);
    page.jumpTo(page.maxScrollExtent);
    await _scroll(tester, -120);
    await _scroll(tester, 120);
    await tester.pumpAndSettle();
    expect(page.pixels, page.maxScrollExtent);
  });

  testWidgets('a shorter list and an explicit jump interrupt wheel motion', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    final page = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    await _scroll(tester, 600);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(page.pixels, greaterThan(100));
    await tester.pumpWidget(_page(height: 700));
    await tester.pumpAndSettle();
    expect(page.pixels, page.maxScrollExtent);
    await _scroll(tester, -120);
    await tester.pump();
    page.jumpTo(50);
    await tester.pumpAndSettle();
    expect(page.pixels, 50);
  });

  testWidgets('trackpad signals and reduced motion keep native scrolling', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    final page = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    await _scroll(tester, 14, kind: PointerDeviceKind.trackpad);
    expect(page.pixels, 14);
    await tester.pumpWidget(_page(disableAnimations: true));
    await _scroll(tester, 120);
    expect(page.pixels, 134);
    expect(page.isScrollingNotifier.value, isFalse);
  });
}
