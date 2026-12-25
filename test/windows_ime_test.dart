import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sealplayer2/core/widgets/windows_ime.dart';

void main() {
  late List<bool> calls;

  setUp(() {
    calls = <bool>[];
    WindowsIme.instance.debugReset();
    WindowsIme.debugOverrideSetter((enabled) async {
      calls.add(enabled);
    });
  });

  tearDown(() {
    WindowsIme.debugOverrideSetter(null);
    WindowsIme.instance.debugReset();
  });

  test('only notifies the runner when the IME state actually flips', () async {
    WindowsIme.instance.setFocused('a', true);
    await pumpEventQueue();
    expect(calls, <bool>[false]);
    expect(WindowsIme.instance.imeEnabled, isFalse);

    // A second password field taking focus must not re-enable the IME.
    WindowsIme.instance.setFocused('b', true);
    await pumpEventQueue();
    expect(calls, <bool>[false]);
    expect(WindowsIme.instance.focusedPasswordFields, 2);

    WindowsIme.instance.setFocused('a', false);
    await pumpEventQueue();
    expect(calls, <bool>[false]);

    WindowsIme.instance.setFocused('b', false);
    await pumpEventQueue();
    expect(calls, <bool>[false, true]);
    expect(WindowsIme.instance.imeEnabled, isTrue);
  });

  test('focus moving between password fields is coalesced in one microtask',
      () async {
    WindowsIme.instance.setFocused('a', true);
    await pumpEventQueue();

    // Order here is what Focus does during a focus move: old scope loses
    // focus, new scope wins it, both before the next microtask.
    WindowsIme.instance.setFocused('a', false);
    WindowsIme.instance.setFocused('b', true);
    await pumpEventQueue();
    expect(calls, <bool>[false], reason: 'IME must not flicker back on');
    expect(WindowsIme.instance.focusedPasswordFields, 1);
  });

  test('duplicate notifications are ignored', () async {
    WindowsIme.instance.setFocused('a', true);
    WindowsIme.instance.setFocused('a', true);
    await pumpEventQueue();
    expect(calls, <bool>[false]);

    WindowsIme.instance.setFocused('a', false);
    WindowsIme.instance.setFocused('a', false);
    await pumpEventQueue();
    expect(calls, <bool>[false, true]);
    expect(WindowsIme.instance.focusedPasswordFields, 0);
  });

  testWidgets('PasswordImeScope disables IME for a focused password field',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            TextField(key: Key('plain')),
            PasswordImeScope(
              child: TextField(key: Key('secret'), obscureText: true),
            ),
          ],
        ),
      ),
    ));

    expect(calls, isEmpty);

    await tester.tap(find.byKey(const Key('secret')));
    await tester.pump();
    expect(WindowsIme.instance.focusedPasswordFields, 1);
    expect(WindowsIme.instance.imeEnabled, isFalse);
    expect(calls, <bool>[false]);

    await tester.tap(find.byKey(const Key('plain')));
    await tester.pump();
    expect(WindowsIme.instance.focusedPasswordFields, 0);
    expect(WindowsIme.instance.imeEnabled, isTrue);
    expect(calls, <bool>[false, true]);
  });

  testWidgets('PasswordImeScope(enabled: false) leaves the IME alone',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: PasswordImeScope(
          enabled: false,
          child: TextField(key: Key('plain')),
        ),
      ),
    ));

    await tester.tap(find.byKey(const Key('plain')));
    await tester.pump();
    expect(calls, isEmpty);
    expect(WindowsIme.instance.imeEnabled, isTrue);
  });

  testWidgets('disposing a focused scope restores the IME', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: PasswordImeScope(
          child: TextField(key: Key('secret'), obscureText: true),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('secret')));
    await tester.pump();
    expect(calls, <bool>[false]);

    // Simulate a dialog being popped while its password field still has focus.
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    await tester.pump();
    expect(WindowsIme.instance.focusedPasswordFields, 0);
    expect(WindowsIme.instance.imeEnabled, isTrue);
    expect(calls, <bool>[false, true]);
  });
}
