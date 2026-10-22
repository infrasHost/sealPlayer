/// SealPlayer desktop shell entry point.
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/app_state.dart';
import 'app/app_preferences.dart';
import 'app/desktop_window.dart';
import 'l10n/app_localizations.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appState = AppState();
  await Future.wait([
    appState.initialize(),
    DesktopWindowController.instance.initialize(),
  ]);
  await DesktopWindowController.instance
      .setCloseToTray(appState.preferences.closeToTray);

  runApp(
    ChangeNotifierProvider<AppState>.value(
      value: appState,
      child: const SealPlayerApp(),
    ),
  );
}

class SealPlayerApp extends StatelessWidget {
  const SealPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final preferences = context.select<AppState, AppPreferences>(
      (state) => state.preferences,
    );
    return MaterialApp(
      title: 'SealPlayer',
      debugShowCheckedModeBanner: false,
      locale: preferences.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      themeMode: switch (preferences.themeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.dark => ThemeMode.dark,
        AppThemeMode.light => ThemeMode.light,
      },
      theme: buildSealTheme(
        accent: preferences.accentColor,
        compact: preferences.compactUi,
        brightness: Brightness.light,
      ),
      darkTheme: buildSealTheme(
        accent: preferences.accentColor,
        compact: preferences.compactUi,
      ),
      home: const HomeShell(),
    );
  }
}
