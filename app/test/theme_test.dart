import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer/app/app_preferences.dart';
import 'package:sealplayer/ui/theme.dart';

void main() {
  test('dark and light themes expose matching palettes', () {
    final dark = buildSealTheme();
    final light = buildSealTheme(brightness: Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.brightness, Brightness.light);
    final darkSeal = dark.extension<SealPalette>()!;
    final lightSeal = light.extension<SealPalette>()!;
    expect(darkSeal.textPrimary, SealColors.textPrimary);
    expect(lightSeal.isDark, isFalse);
    expect(lightSeal.background.computeLuminance(),
        greaterThan(darkSeal.background.computeLuminance()));
    expect(lightSeal.textPrimary.computeLuminance(),
        lessThan(lightSeal.background.computeLuminance()));
    // The user's accent is honoured in both.
    const accent = Color(0xFF00AA88);
    expect(buildSealTheme(accent: accent).extension<SealPalette>()!.accent,
        accent);
    expect(
        buildSealTheme(accent: accent, brightness: Brightness.light)
            .colorScheme
            .primary,
        accent);
  });

  testWidgets('context.seal follows the active theme', (tester) async {
    late SealPalette seen;
    Widget probe() => Builder(builder: (context) {
          seen = context.seal;
          return const SizedBox();
        });
    await tester.pumpWidget(MaterialApp(
      theme: buildSealTheme(brightness: Brightness.light),
      home: probe(),
    ));
    expect(seen.isDark, isFalse);
    await tester
        .pumpWidget(MaterialApp(theme: buildSealTheme(), home: probe()));
    await tester.pumpAndSettle(); // theme change animates
    expect(seen.isDark, isTrue);
    // No theme extension at all: dark fallback keeps widgets readable.
    await tester.pumpWidget(MaterialApp(home: probe()));
    await tester.pumpAndSettle();
    expect(seen, SealPalette.dark);
  });

  test('theme mode preference round-trips and defaults to dark', () {
    expect(const AppPreferences().themeMode, AppThemeMode.dark);
    final json = const AppPreferences(themeMode: AppThemeMode.light).toJson();
    expect(json['themeMode'], 'light');
    expect(AppPreferences.fromJson(json).themeMode, AppThemeMode.light);
    expect(AppPreferences.fromJson({}).themeMode, AppThemeMode.dark);
  });
}
