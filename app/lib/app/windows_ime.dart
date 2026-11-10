/// Windows IME suppression for password fields.
///
/// `obscureText` only masks the glyphs. On Windows the Flutter text-input
/// plugin neither reads `TextInputType.visiblePassword` nor hides the IME
/// candidate window, so a CJK input method keeps popping its candidate list
/// over a password field and can commit full-width characters.
///
/// [PasswordImeScope] reports focus to the runner through
/// `sealplayer/windows_ime`; `app/windows/runner/ime_guard.cpp` then detaches
/// the IMM32 context and swallows WM_IME_* messages until focus leaves.
/// A reference-counted set plus a microtask keeps focus moving *between* two
/// password fields (e.g. "change password") from briefly re-enabling the IME.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Sends the desired IME state to the Windows runner.
typedef ImeStateSetter = Future<void> Function(bool enabled);

/// Bridges password-field focus to the Windows runner.
///
/// Constructed as a static singleton because there is exactly one native
/// window; the setter is injectable so widget tests can assert focus handling
/// without a platform channel.
class WindowsIme {
  WindowsIme._();

  static const MethodChannel _channel =
      MethodChannel('sealplayer/windows_ime');

  static ImeStateSetter _setter = _sendToRunner;

  final Set<Object> _owners = <Object>{};
  bool _imeEnabled = true;
  bool _flushScheduled = false;

  /// The single instance used by [PasswordImeScope].
  static final WindowsIme instance = WindowsIme._();

  /// Current desired state, exposed for tests.
  @visibleForTesting
  bool get imeEnabled => _imeEnabled;

  /// Number of password scopes that currently own the focus.
  @visibleForTesting
  int get focusedPasswordFields => _owners.length;

  /// Replace the platform call in tests. Pass `null` to restore the default.
  @visibleForTesting
  static void debugOverrideSetter(ImeStateSetter? setter) {
    _setter = setter ?? _sendToRunner;
  }

  /// Reset all state between tests.
  @visibleForTesting
  void debugReset() {
    _owners.clear();
    _imeEnabled = true;
    _flushScheduled = false;
  }

  static Future<void> _sendToRunner(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setEnabled', enabled);
    } on MissingPluginException {
      // No Windows runner (unit tests, or the shell running without it).
    } on PlatformException {
      // The runner failed to apply the state. Keep the Dart side authoritative
      // so we do not spam the channel on every focus change.
    }
  }

  /// Register or unregister [owner] as a focused password field.
  void setFocused(Object owner, bool focused) {
    final changed =
        focused ? _owners.add(owner) : _owners.remove(owner);
    if (!changed || _flushScheduled) {
      return;
    }
    _flushScheduled = true;
    scheduleMicrotask(_flush);
  }

  void _flush() {
    _flushScheduled = false;
    final shouldEnable = _owners.isEmpty;
    if (shouldEnable == _imeEnabled) {
      return;
    }
    _imeEnabled = shouldEnable;
    unawaited(_setter(shouldEnable));
  }
}

/// Disables the Windows IME while [child] (or one of its descendants) owns the
/// keyboard focus. [enabled] is false for plain text fields that share the
/// same widget, so their IME keeps working normally.
class PasswordImeScope extends StatefulWidget {
  const PasswordImeScope({
    super.key,
    this.enabled = true,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  State<PasswordImeScope> createState() => _PasswordImeScopeState();
}

class _PasswordImeScopeState extends State<PasswordImeScope> {
  @override
  void dispose() {
    // A dialog can be popped while its password field still has focus; make
    // sure the IME is not left disabled for the rest of the app.
    WindowsIme.instance.setFocused(this, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }
    return Focus(
      // The scope is only an observer: it must not add a focus stop of its
      // own, and must not change the semantics tree.
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (focused) =>
          WindowsIme.instance.setFocused(this, focused),
      child: widget.child,
    );
  }
}
