import 'dart:typed_data';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/storage/app_storage.dart';
import 'package:sealplayer2/core/theme/theme.dart';
import 'package:sealplayer2/features/settings/settings_page.dart';

void main() {
  late Box<Object?> state;
  late Box<Object?> cache;
  setUp(() async {
    state = await Hive.openBox<Object?>('state', bytes: Uint8List(0));
    cache = await Hive.openBox<Object?>('cache', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    testWidgets(
      'settings navigation labels are distinct: ${locale.languageCode}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1200, 900);
        addTearDown(tester.view.reset);
        final router = GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const SettingsPage(),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              stateBoxProvider.overrideWithValue(state),
              cacheBoxProvider.overrideWithValue(cache),
              supportDirProvider.overrideWithValue('build'),
            ],
            child: FluentApp.router(
              theme: sealTheme,
              locale: locale,
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                FluentLocalizations.delegate,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(locale.languageCode == 'zh' ? '应用' : 'App'),
          findsOneWidget,
        );
        expect(
          find.text(
            locale.languageCode == 'zh' ? '播放体验' : 'Playback experience',
          ),
          findsOneWidget,
        );
        expect(
          find.text(locale.languageCode == 'zh' ? '关于' : 'About'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
