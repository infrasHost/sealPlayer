#ifndef RUNNER_IME_GUARD_H_
#define RUNNER_IME_GUARD_H_

#include <windows.h>

#include <memory>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

// Suppresses the Windows IME (candidate / composition window) while a
// password field owns the keyboard focus.
//
// Flutter's Windows text-input plugin ignores TextInputType.visiblePassword:
// it parses `inputType` but never acts on it, and its WM_IME_SETCONTEXT
// handler strips only ISC_SHOWUICOMPOSITIONWINDOW while deliberately keeping
// the candidate window. Password fields therefore still raise the CJK IME
// candidate list and can commit full-width characters into a password.
//
// The runner installs a subclass on the Flutter view HWND (the window that
// actually owns the native keyboard focus). While IME is disabled it:
//   * detaches the IMM32 context with ImmAssociateContext(hwnd, nullptr),
//   * cancels any in-flight composition and closes the candidate list,
//   * swallows WM_IME_* messages so neither Windows nor the engine draws IME
//     UI or commits composing text.
// Plain WM_KEYDOWN / WM_CHAR still reach the view, so ASCII passwords work.
//
// Channel: sealplayer/windows_ime, method setEnabled(bool).
class ImeGuard {
 public:
  explicit ImeGuard(flutter::BinaryMessenger* messenger);
  ~ImeGuard();

  ImeGuard(const ImeGuard&) = delete;
  ImeGuard& operator=(const ImeGuard&) = delete;

  // `view_hwnd` is flutter_controller_->view()->GetNativeWindow(): the child
  // window that owns the focus and receives WM_IME_* messages. The runner's
  // top-level window does not receive them, so hooking MessageHandler there
  // would not work.
  void Attach(HWND view_hwnd);
  void Detach();

 private:
  void SetEnabled(bool enabled);

  static LRESULT CALLBACK SubclassProc(HWND hwnd, UINT message, WPARAM wparam,
                                       LPARAM lparam, UINT_PTR,
                                       DWORD_PTR ref_data);
  bool HandleImeMessage(UINT message, LRESULT* result);

  HWND hwnd_ = nullptr;
  HIMC saved_context_ = nullptr;
  bool ime_enabled_ = true;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  static constexpr UINT_PTR kSubclassId = 1;
};

#endif  // RUNNER_IME_GUARD_H_
