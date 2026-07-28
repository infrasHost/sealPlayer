import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/l10n/app_localizations.dart';
import 'package:sealplayer/ui/theme.dart';
import 'package:sealplayer/ui/widgets/adaptive_horizontal_scroller.dart';

const _backKey = ValueKey('horizontal-scroll-back');
const _forwardKey = ValueKey('horizontal-scroll-forward');

Widget _testApp({
  required ScrollController controller,
  required double width,
  required int itemCount,
  bool compact = false,
  VoidCallback? onItemTap,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: buildSealTheme(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          key: const ValueKey('horizontal-test-area'),
          width: width,
          height: 100,
          child: AdaptiveHorizontalScroller(
            key: const ValueKey('horizontal-test-rail'),
            controller: controller,
            compactControls: compact,
            builder: (context, scrollController) => ListView.separated(
              controller: scrollController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: itemCount,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) => SizedBox(
                key: ValueKey('horizontal-item-$index'),
                width: 100,
                child: Material(
                  color: SealColors.surfaceHigh,
                  child: InkWell(
                    onTap: onItemTap,
                    child: Center(child: Text('Item $index')),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('controls stay hidden when horizontal content fits',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _testApp(controller: controller, width: 420, itemCount: 3),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(_backKey), findsNothing);
    expect(find.byKey(_forwardKey), findsNothing);
  });

  testWidgets('edge controls page by 85 percent and hide at boundaries',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _testApp(controller: controller, width: 320, itemCount: 10),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(_backKey), findsNothing);
    expect(find.byKey(_forwardKey), findsOneWidget);
    final expectedPage = controller.position.viewportDimension * .85;

    await tester.tap(find.byKey(_forwardKey));
    await tester.pumpAndSettle();

    expect(controller.offset, closeTo(expectedPage, 1));
    expect(find.byKey(_backKey), findsOneWidget);
    expect(find.byKey(_forwardKey), findsOneWidget);

    controller.jumpTo(controller.position.maxScrollExtent - 40);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_forwardKey));
    await tester.pumpAndSettle();

    expect(controller.offset, closeTo(controller.position.maxScrollExtent, .5));
    expect(find.byKey(_backKey), findsOneWidget);
    expect(find.byKey(_forwardKey), findsNothing);
  });

  testWidgets('mouse dragging scrolls while a normal click still activates',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var taps = 0;

    await tester.pumpWidget(
      _testApp(
        controller: controller,
        width: 320,
        itemCount: 10,
        onItemTap: () => taps++,
      ),
    );
    await tester.pumpAndSettle();

    final start = tester.getCenter(
      find.byKey(const ValueKey('horizontal-test-area')),
    );
    final gesture = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(0));
    expect(taps, 0);

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('horizontal-item-0')));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('controls disappear after the viewport grows', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _testApp(controller: controller, width: 320, itemCount: 6),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_forwardKey), findsOneWidget);

    await tester.pumpWidget(
      _testApp(controller: controller, width: 780, itemCount: 6),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(_backKey), findsNothing);
    expect(find.byKey(_forwardKey), findsNothing);
  });

  testWidgets('controls disappear after overflowing content is removed',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _testApp(controller: controller, width: 320, itemCount: 8),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_forwardKey), findsOneWidget);

    await tester.pumpWidget(
      _testApp(controller: controller, width: 320, itemCount: 2),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(_backKey), findsNothing);
    expect(find.byKey(_forwardKey), findsNothing);
  });

  testWidgets('compact controls use the smaller button size', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _testApp(
        controller: controller,
        width: 320,
        itemCount: 8,
        compact: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byKey(_forwardKey)), const Size(32, 32));
  });
}
