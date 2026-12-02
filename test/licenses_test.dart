import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/features/settings/licenses_page.dart';

Widget _page() => FluentApp.router(
      locale: const Locale('zh'),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: GoRouter(
        routes: [GoRoute(path: '/', builder: (context, state) => const LicensesPage())],
      ),
    );

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 40 && target.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
  }
}

void main() {
  testWidgets('the license list shows the terms, the full GPL, source and MiSans attribution', (tester) async {
    await tester.pumpWidget(_page());
    // Asset loads are real async work, which a widget test only runs inside runAsync.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('SealPlayer.txt'), findsOneWidget);
    expect(find.textContaining('GPL-3.0-only'), findsWidgets);
    expect(find.textContaining('https://github.com/infrasHost/sealPlayer'), findsOneWidget);
    // The attribution is in the first entry, which ListView can dispose after scrolling.
    expect(find.textContaining('Seal Player uses MiSans fonts'), findsWidgets);
    await _scrollTo(tester, find.textContaining('GNU GENERAL PUBLIC LICENSE'));
    expect(find.textContaining('GNU GENERAL PUBLIC LICENSE'), findsWidgets);

    for (final file in LicensesPage.files) {
      final header = file.substring('licenses/'.length);
      await _scrollTo(tester, find.text(header));
      expect(find.text(header), findsOneWidget, reason: header);
    }
    await _scrollTo(tester, find.textContaining('You shall specifically indicate'));
    expect(find.textContaining('You shall specifically indicate'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
