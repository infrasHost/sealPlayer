import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/emby/models/base_item.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/router/window_chrome.dart';
import 'package:sealplayer2/core/servers/servers.dart';
import 'package:sealplayer2/core/widgets/media.dart';

import 'package:sealplayer2/core/storage/library_prefs.dart';

import 'support/fake_emby.dart';

BaseItem _item({bool played = false, int? unplayed}) => BaseItem(
  id: 'm1',
  name: 'Movie',
  type: 'Movie',
  userData: UserItemData(played: played, unplayedItemCount: unplayed),
);

Future<void> _pump(WidgetTester tester, BaseItem item) async {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefHideCount.provider.overrideWithBuild((_, _) => prefHideCount.fallback),
        embyProvider.overrideWithValue(
          stubClient(StubHttpAdapter((_) => emptyItems())),
        ),
      ],
      child: FluentApp.router(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          FluentLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => ScaffoldPage(
                content: Center(
                  child: SizedBox(
                    width: 148,
                    height: MediaCard.heightFor(context, 148),
                    child: MediaCard(item: item, onPressed: () {}),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _badge() => find.descendant(
  of: find.byType(MediaCard),
  matching: find.byType(WindowGlass),
);

void main() {
  testWidgets('the played tick sits in the same glass circle as the count', (
    tester,
  ) async {
    await _pump(tester, _item(played: true));
    expect(find.byIcon(FluentIcons.check_mark), findsOneWidget);
    expect(tester.getSize(find.byType(MediaCard)), isNot(Size.zero));

    final played = tester.getSize(_badge());
    expect(played, const Size.square(24));
    expect(tester.widget<WindowGlass>(_badge()).radius, 12);

    await _pump(tester, _item(unplayed: 5));
    expect(find.text('5'), findsOneWidget);
    expect(tester.getSize(_badge()), played);
    expect(tester.widget<WindowGlass>(_badge()).radius, 12);
  });

  testWidgets('the count keeps its 11 px type and its semantics', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, _item(unplayed: 1237));

    final rich = tester.widget<RichText>(
      find.descendant(of: _badge(), matching: find.byType(RichText)),
    );
    expect(rich.text.style?.fontSize, 11);
    expect(rich.textScaler.scale(11), 11);
    expect(find.bySemanticsLabel(RegExp('1237 项未看')), findsOneWidget);
    // Only the badge gets a filter, never the whole card.
    expect(
      find.descendant(
        of: find.byType(MediaCard),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _badge(), matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
  });

  testWidgets('four-digit counts clamp to 999 and the played tick still wins', (
    tester,
  ) async {
    for (final count in [1, 99, 999, 1000, 1234]) {
      await _pump(tester, _item(unplayed: count));
      expect(find.text('${count.clamp(0, 999)}'), findsOneWidget);
      expect(tester.getSize(_badge()), const Size.square(24));
    }

    await _pump(tester, _item(played: true, unplayed: 1234));
    expect(find.byIcon(FluentIcons.check_mark), findsOneWidget);
    expect(find.text('999'), findsNothing);
    expect(_badge(), findsOneWidget);
  });
}
