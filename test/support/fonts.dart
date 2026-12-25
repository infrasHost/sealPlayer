import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Let the engine deliver fontsChange before the test disposes its widget tree.
Future<void> loadMiSans(
  WidgetTester tester, {
  String weight = 'Regular',
}) async {
  await tester.runAsync(() {
    final font = FontLoader('MiSans')
      ..addFont(rootBundle.load('assets/fonts/MiSans-$weight.ttf'));
    return font.load();
  });
}
