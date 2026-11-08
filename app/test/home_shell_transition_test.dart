import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sealplayer/app/app_state.dart';
import 'package:sealplayer/app/server_profile.dart';
import 'package:sealplayer/l10n/app_localizations.dart';
import 'package:sealplayer/ui/home_shell.dart';
import 'package:sealplayer/ui/theme.dart';

import 'support/fake_emby.dart';

/// Regression coverage for the shell's root destination transition.
///
/// The destination pages have no Scaffold/background of their own. Prior to
/// the fix the incoming route faded in from 0 opacity over a fully opaque old
/// route, so both pages were visible at once for the whole 160ms. The fix
/// paints an opaque ColoredBox *outside* the FadeTransition, at t=0.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget app({
    required AppState state,
    Brightness brightness = Brightness.dark,
  }) =>
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: buildSealTheme(brightness: brightness),
          home: const Material(
            color: SealColors.background,
            child: HomeShell(),
          ),
        ),
      );

  AppState stateWithServer() {
    final adapter = StubHttpAdapter((request) => emptyItems());
    final client = stubClient(adapter, server: 'http://a.test');
    final session = ServerSession(
      profile: const ServerProfile(
        id: 'a',
        displayName: 'Server A',
        serverUrl: 'http://a.test',
        username: 'tester',
        userId: 'user',
      ),
      status: ServerSessionStatus.online,
      client: client,
    );
    return AppState.test(sessions: [session], activeServerId: 'a');
  }

  void useDesktopView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 900);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  testWidgets('destination transition paints an opaque layer outside the fade',
      (tester) async {
    useDesktopView(tester);
    final state = stateWithServer();
    await tester.pumpWidget(app(state: state));
    await tester.pumpAndSettle();

    // Switch destination; do NOT settle so we stay inside the 160ms window.
    await tester.tap(
      find.descendant(
        of: find.byType(ServerSidebar),
        matching: find.text('收藏'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));

    // The shell wraps itself in a ColoredBox *outside* the Navigator, so scope
    // the lookup to the Navigator: only the route transition contributes one.
    final routeBackgrounds = find.descendant(
      of: find.byType(Navigator),
      matching: find.byType(ColoredBox),
    );
    expect(routeBackgrounds, findsWidgets,
        reason: 'incoming route must paint an opaque background at t=0');

    ColoredBox? opaqueBackground;
    for (final element in routeBackgrounds.evaluate()) {
      final box = element.widget as ColoredBox;
      if (box.color.a == 1.0 && box.color == SealColors.background) {
        opaqueBackground = box;
        break;
      }
    }
    expect(opaqueBackground, isNotNull,
        reason: 'background must be fully opaque and use the semantic colour');

    // The ColoredBox must be an ANCESTOR of the FadeTransition (outside it),
    // otherwise it would fade in with the content and the old page would show.
    expect(
      find.descendant(
        of: routeBackgrounds,
        matching: find.byType(FadeTransition),
      ),
      findsWidgets,
    );

    // During pushAndRemoveUntil both the outgoing (already settled) and the
    // incoming route can be in the tree. At least one fade must still be in
    // progress, proving the transition was kept rather than made instant.
    final fades = find
        .descendant(
          of: routeBackgrounds,
          matching: find.byType(FadeTransition),
        )
        .evaluate()
        .map((element) => (element.widget as FadeTransition).opacity.value)
        .toList();
    expect(fades, isNotEmpty);
    expect(fades.any((value) => value < 1.0), isTrue,
        reason: 'incoming content must still be fading in mid-transition');

    // Let the animation finish without exceptions.
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('transition background follows the light theme', (tester) async {
    useDesktopView(tester);
    final state = stateWithServer();
    await tester.pumpWidget(
      app(state: state, brightness: Brightness.light),
    );
    await tester.pumpAndSettle();

    final routeBackgrounds = find.descendant(
      of: find.byType(Navigator),
      matching: find.byType(ColoredBox),
    );
    expect(routeBackgrounds, findsWidgets);

    final colors = routeBackgrounds
        .evaluate()
        .map((element) => (element.widget as ColoredBox).color)
        .toSet();
    expect(colors, contains(const Color(0xFFF3F3F3)),
        reason: 'light theme must not hard-code the dark background');
  });
}
