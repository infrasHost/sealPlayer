import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/features/detail/detail_page.dart' show HeroHeader;
import 'package:sealplayer2/features/detail/detail_summary.dart';

void main() {
  for (final (height, expected) in [(720.0, 489.6), (900.0, 747.0)]) {
    testWidgets('detail summary header scales at $height px', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(1280, height);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            embyProvider.overrideWithValue(null),
            currentServerProvider.overrideWithValue(null),
          ],
          child: FluentApp(
            home: Center(
              child: DetailSummary(
                item: BaseItem(id: 'series', name: 'Series', type: 'Series'),
                identity: const SizedBox(height: 100),
                information: const SizedBox(height: 120),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        tester.widget<HeroHeader>(find.byType(HeroHeader)).height,
        closeTo(expected, .1),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
