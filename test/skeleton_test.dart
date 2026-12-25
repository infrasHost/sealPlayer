import 'dart:ui' as ui;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Theme, ThemeData;
import 'package:sealplayer2/core/widgets/skeleton.dart';

void main() {
  testWidgets(
    'card and neighboring boxes share one shader and ticker, disposed with the group',
    (t) async {
      await t.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SkeletonGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SkeletonCard(width: 100),
                  SkeletonBox(width: 80, height: 16, borderRadius: 3),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(SkeletonBox), findsNWidgets(5));
      expect(t.getSize(find.byType(SkeletonBox).first), const Size(100, 150));
      expect(t.getSize(find.byType(SkeletonBox).last), const Size(80, 16));
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(t.binding.transientCallbackCount, 1);
      await t.pumpWidget(const SizedBox());
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'wave moves from left to right, pulses and loops; static variants honor brightness',
    (t) async {
      final key = GlobalKey();
      Future<void> frame({
        bool motion = true,
        bool tick = true,
        Brightness material = Brightness.dark,
        Brightness? fluent,
      }) async {
        Widget box = const SkeletonBox(width: 100, height: 20, borderRadius: 0);
        if (fluent != null) {
          box = FluentTheme(
            data: FluentThemeData(brightness: fluent),
            child: box,
          );
        }
        await t.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: !motion),
              child: TickerMode(
                enabled: tick,
                child: Theme(
                  data: ThemeData(brightness: material),
                  child: Center(
                    child: RepaintBoundary(key: key, child: box),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      Future<List<int>> pixels() async => (await t.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final row = [
          for (var x = 0; x < 100; x++)
            bytes.getUint8((image.width * 10 + x) * 4),
        ];
        image.dispose();
        return row;
      }))!;
      await frame();
      final start = await pixels();
      await t.pump(const Duration(milliseconds: 600));
      final first = await pixels();
      await t.pump(const Duration(milliseconds: 300));
      final second = await pixels();
      int peak(List<int> row) =>
          row.indexOf(row.reduce((a, b) => a > b ? a : b));
      expect(peak(first), lessThan(peak(second)));
      expect(
        first.last,
        greaterThan(start.last),
        reason: 'base fill breathes outside the crest',
      );
      await t.pump(const Duration(milliseconds: 600));
      expect(await pixels(), start);
      await frame(motion: false);
      final dark = await pixels();
      expect(find.byType(ShaderMask), findsNothing);
      expect(t.binding.transientCallbackCount, 0);
      await frame(tick: false, fluent: Brightness.light);
      expect((await pixels()).first, greaterThan(dark.first));
      expect(t.binding.transientCallbackCount, 0);
      await frame(motion: false, material: Brightness.light);
      expect((await pixels()).first, greaterThan(dark.first));
    },
  );
}
