import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/features/detail/detail_page.dart';

const _boundaryKey = Key('hero');


/// Pumps a white backdrop - far from the page background, so any uncovered row shows.
Future<void> _pump(WidgetTester tester, double dpr) async {
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = const Size(1000, 700);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(FluentApp(
    theme: sealTheme,
    home: ScaffoldPage(
      // The page's own colour, so a seam shows as white over it.
      content: RepaintBoundary(
        key: _boundaryKey,
        child: ColoredBox(
          color: SealColors.background,
          child: ListView(children: const [
            // Off the pixel grid at both DPIs, so the edge lands mid-row.
            HeroHeader(height: 300.3, backdrop: ColoredBox(color: Color(0xFFFFFFFF)), child: SizedBox()),
            SizedBox(height: 60),
          ]),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final dpr in [1.25, 1.5]) {
    testWidgets('the hero fade leaves no gap above the page background at $dpr x', (tester) async {
      await _pump(tester, dpr);
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_boundaryKey));
      final origin = tester.getTopLeft(find.byKey(_boundaryKey));
      final headerBottom = tester.getBottomLeft(find.byType(HeroHeader)).dy;

      final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: dpr)))!;
      final data = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      final width = image.width;
      final x = width ~/ 2;
      // The last pixels of the header, the boundary row, and a couple past it.
      final firstRow = (((headerBottom - 2) - origin.dy) * dpr).floor();
      final lastRow = (((headerBottom + 2) - origin.dy) * dpr).ceil();
      expect(lastRow, lessThan(image.height));

      var bright = 0;
      for (var row = firstRow; row <= lastRow; row++) {
        // A little antialiasing is fine, the white backdrop is not.
        final pixel = _pixel(data, width, x, row);
        // Opaque background everywhere, and its colour.
        if (pixel[3] != 255 || pixel.take(3).any((c) => (c - _bg).abs() > 12)) bright++;
      }
      // Every row straddling the edge has faded to the page background.
      expect(bright, 0, reason: 'rows $firstRow..$lastRow leak artwork (${[for (var r = firstRow; r <= lastRow; r++) _pixel(data, width, x, r)]})');
    });
  }
}

/// RGBA of one pixel; alpha is compared too.
List<int> _pixel(ByteData data, int width, int x, int row) {
  final offset = (row * width + x) * 4;
  return [for (var i = 0; i < 4; i++) data.getUint8(offset + i)];
}

const _bg = 0x20;
