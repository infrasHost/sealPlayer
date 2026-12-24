import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sealplayer2/core/l10n/app_localizations.dart';
import 'package:sealplayer2/core/theme/tokens.dart';
import 'package:sealplayer2/features/settings/about_identity.dart';

const _label = 'Open Seal Player on GitHub';
final _card = find.byType(AboutIdentity);
final _logo = find.byType(SvgPicture);
final _dolphins = find.descendant(
  of: _card,
  matching: find.byType(CustomPaint),
);

Future<void> _show(WidgetTester tester, VoidCallback onOpen) async {
  await tester.pumpWidget(
    FluentApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        FluentLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Center(
        child: SizedBox(
          width: 520,
          child: AboutIdentity(
            onOpen: onOpen,
            logoLabel: _label,
            versions: const Text('App 1.2 (abc) · MPV 3.4 (def)'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.tap(_logo);
  }
  await tester.pump();
}

class _Pixels extends TestRecordingCanvas {
  final rects = <Rect>[];
  // A single eye pixel per dolphin, one eye color per palette.
  static const _eyeColors = {
    0xF210182E,
    0xF23A1420,
    0xF21B2540,
    0xF20F1B3D,
    0xF2E8F0FF,
  };
  int eyes = 0;
  bool blurred = false;

  _Pixels(WidgetTester tester) {
    tester
        .widget<CustomPaint>(_dolphins)
        .painter!
        .paint(this, tester.getSize(_dolphins));
  }

  @override
  void drawRect(Rect rect, Paint paint) {
    rects.add(rect);
    if (_eyeColors.contains(paint.color.toARGB32())) eyes++;
    blurred |= paint.isAntiAlias;
  }
}

void main() {
  testWidgets('logo is a button and waits 350 ms for a second tap', (t) async {
    var opens = 0;
    await _show(t, () => opens++);
    expect(t.getSize(_logo), const Size.square(88));
    expect(
      t.getSemantics(find.bySemanticsLabel(_label)),
      isSemantics(isButton: true, hasTapAction: true, isFocusable: true),
    );
    expect(find.text('Seal Player'), findsOneWidget);
    expect(find.textContaining('MPV 3.4 (def)'), findsOneWidget);
    await _tap(t, 1);
    await t.pump(const Duration(milliseconds: 349));
    expect(opens, 0);
    await t.pump(const Duration(milliseconds: 1));
    expect(opens, 1);
    await t.pump(const Duration(seconds: 3));
    expect(opens, 1);
    expect(_dolphins, findsNothing);
  });

  testWidgets('keyboard focus has a white outline and Enter opens', (t) async {
    var opens = 0;
    await _show(t, () => opens++);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    final focus = t.widget<FocusBorder>(find.byType(FocusBorder));
    expect(focus.focused, isTrue);
    expect(focus.style!.primaryBorder!.color, SealColors.accent);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump(const Duration(milliseconds: 350));
    expect(opens, 1);
  });

  testWidgets('hover brightens the logo without moving or resizing it', (
    t,
  ) async {
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await _show(t, () => fail('Unexpected open'));
    final logo = t.getRect(_logo);
    await mouse.moveTo(logo.center);
    await t.pumpAndSettle();
    expect(t.widget<SvgPicture>(_logo).colorFilter, isNotNull);
    expect(t.getRect(_logo), logo);
    expect(t.widget<FocusBorder>(find.byType(FocusBorder)).focused, isFalse);
    await mouse.removePointer();
    await t.pumpAndSettle();
    expect(t.widget<SvgPicture>(_logo).colorFilter, isNull);
  });

  testWidgets('second tap cancels opening and four taps expire after 3 s', (
    t,
  ) async {
    var opens = 0;
    await _show(t, () => opens++);
    await _tap(t, 2);
    await t.pump(const Duration(milliseconds: 500));
    await _tap(t, 2);
    await t.pump(const Duration(milliseconds: 2501));
    expect(opens, 0);
    await _tap(t, 1);
    await t.pump(const Duration(seconds: 1));
    expect(opens, 1);
    expect(_dolphins, findsNothing);
  });

  testWidgets(
    'five taps shake once then release pixel dolphins only inside the card',
    (t) async {
      var opens = 0;
      await _show(t, () => opens++);
      final center = t.getCenter(_logo);
      await _tap(t, 1);
      await t.pump(const Duration(milliseconds: 300));
      await _tap(t, 3);
      await t.pump(const Duration(seconds: 2));
      expect(opens, 0);
      expect(t.binding.transientCallbackCount, 0);
      await _tap(t, 1);
      await t.pump(const Duration(milliseconds: 75));
      expect(t.getCenter(_logo).dx, closeTo(center.dx - 6, .01));
      await _tap(t, 2);
      await t.pump(const Duration(milliseconds: 424));
      expect(_dolphins, findsNothing);
      await t.pump(const Duration(milliseconds: 1));
      expect(t.getCenter(_logo), center);
      expect(_dolphins, findsOneWidget);
      final clip = find.ancestor(
        of: _dolphins,
        matching: find.byType(ClipRRect),
      );
      expect(t.getRect(clip), t.getRect(_card));
      expect(
        t.widget<ClipRRect>(clip).borderRadius,
        BorderRadius.circular(SealRadius.lg),
      );
      expect(t.getRect(_dolphins), t.getRect(_card));
      expect(
        find.ancestor(of: _dolphins, matching: find.byType(IgnorePointer)),
        findsWidgets,
      );
      final origin = center - t.getTopLeft(_card);
      final logoBounds = Rect.fromCenter(center: origin, width: 88, height: 88);
      final start = _Pixels(t);
      expect(start.rects, isNotEmpty);
      expect(start.rects.every((r) => logoBounds.contains(r.center)), isTrue);
      expect(start.blurred, isFalse);
      expect(start.eyes, 18);
      expect(start.rects.map((r) => r.width).toSet(), {1.0, 2.0});
      await t.pump(const Duration(seconds: 1));
      final spread = _Pixels(t).rects;
      final bounds = Offset.zero & t.getSize(_card);
      expect(spread.every((r) => bounds.intersect(r) == r), isTrue);
      expect(spread.any((r) => r.right < logoBounds.left), isTrue);
      expect(spread.any((r) => r.left > logoBounds.right), isTrue);
      await t.pump(const Duration(seconds: 1));
      expect(_Pixels(t).rects, isNot(spread));
      expect(t.getCenter(_logo), center);
      expect(opens, 0);
      await _tap(t, 1);
      await t.pump(const Duration(milliseconds: 350));
      expect(opens, 1);
      await t.pumpWidget(const SizedBox.shrink());
      expect(t.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('reduced motion shows static dolphins with no shake or ticking', (
    t,
  ) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _show(t, () => fail('Unexpected open'));
    final center = t.getCenter(_logo);
    await _tap(t, 5);
    final still = _Pixels(t).rects;
    expect(still, isNotEmpty);
    expect(t.binding.transientCallbackCount, 0);
    await t.pump(const Duration(milliseconds: 75));
    expect(t.getCenter(_logo), center);
    await t.pump(const Duration(seconds: 5));
    expect(_Pixels(t).rects, still);
  });

  testWidgets('leaving cancels pending clicks and active shakes', (t) async {
    for (final taps in [1, 5]) {
      await _show(t, () => fail('Opened after leaving'));
      await _tap(t, taps);
      await t.pumpWidget(const SizedBox.shrink());
      expect(t.binding.transientCallbackCount, 0);
    }
  });

  testWidgets(
    'pushing another route cancels the pending link and stops motion',
    (t) async {
      await _show(t, () => fail('Opened under another route'));
      final nav = Navigator.of(t.element(_logo));
      for (final taps in [1, 5]) {
        await _tap(t, taps);
        if (taps == 5) {
          await t.pump(const Duration(seconds: 1));
          expect(_dolphins, findsOneWidget);
        }
        nav.push(
          PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        );
        await t.pumpAndSettle();
        await t.pump(const Duration(milliseconds: 400));
        nav.pop();
        await t.pumpAndSettle();
        expect(_dolphins, findsNothing);
      }
    },
  );

  testWidgets('enabling reduced motion stops an active animation', (t) async {
    await _show(t, () => fail('Unexpected open'));
    await _tap(t, 5);
    await t.pump(const Duration(seconds: 4));
    final before = _Pixels(t).rects;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pump();
    expect(t.binding.transientCallbackCount, 0);
    await t.pump(const Duration(seconds: 1));
    expect(_Pixels(t).rects, before);
    t.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await t.pump();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(_Pixels(t).rects, isNot(before));
  });
}
