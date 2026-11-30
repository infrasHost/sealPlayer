#include "ime_guard.h"

#include <commctrl.h>
#include <imm.h>

#include <variant>

#include <flutter/method_call.h>
#include <flutter/method_result.h>
#include <flutter/standard_method_codec.h>

namespace {

constexpr char kChannelName[] = "sealplayer/windows_ime";
constexpr char kSetEnabledMethod[] = "setEnabled";

}  // namespace

ImeGuard::ImeGuard(flutter::BinaryMessenger* messenger)
    : channel_(std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger,
          kChannelName,
          &flutter::StandardMethodCodec::GetInstance())) {
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != kSetEnabledMethod) {
          result->NotImplemented();
          return;
        }
        const auto* enabled = std::get_if<bool>(call.arguments());
        if (enabled == nullptr) {
          result->Error("invalid_argument", "setEnabled expects a bool");
          return;
        }
        SetEnabled(*enabled);
        result->Success();
      });
}

ImeGuard::~ImeGuard() {
  Detach();
  // The handler captures `this`; unregister before the channel is destroyed.
  channel_->SetMethodCallHandler(nullptr);
}

void ImeGuard::Attach(HWND view_hwnd) {
  if (view_hwnd == nullptr || hwnd_ == view_hwnd) {
    return;
  }
  Detach();
  hwnd_ = view_hwnd;
  ::SetWindowSubclass(hwnd_, &ImeGuard::SubclassProc, kSubclassId,
                      reinterpret_cast<DWORD_PTR>(this));
}

void ImeGuard::Detach() {
  if (hwnd_ == nullptr) {
    return;
  }
  // Always restore the IME before removing the subclass, otherwise a password
  // dialog closed by the window manager would leave IME disabled globally.
  SetEnabled(true);
  ::RemoveWindowSubclass(hwnd_, &ImeGuard::SubclassProc, kSubclassId);
  hwnd_ = nullptr;
}

void ImeGuard::SetEnabled(bool enabled) {
  if (ime_enabled_ == enabled) {
    return;
  }
  if (hwnd_ == nullptr) {
    ime_enabled_ = enabled;
    return;
  }

  if (!enabled) {
    // Abort an in-flight composition *while IME messages still flow*: the
    // engine must see WM_IME_ENDCOMPOSITION to reset its composing state, so
    // a half-typed CJK string is not committed into the password later on.
    // Only then do we flip the guard and detach the context.
    if (HIMC context = ::ImmGetContext(hwnd_)) {
      ::ImmNotifyIME(context, NI_COMPOSITIONSTR, CPS_CANCEL, 0);
      ::ImmNotifyIME(context, NI_CLOSECANDIDATE, 0, 0);
      ::ImmReleaseContext(hwnd_, context);
    }
    ime_enabled_ = false;
    saved_context_ = ::ImmAssociateContext(hwnd_, nullptr);
  } else {
    ime_enabled_ = true;
    if (saved_context_ != nullptr) {
      ::ImmAssociateContext(hwnd_, saved_context_);
      saved_context_ = nullptr;
    } else {
      // A few IME implementations hand back a null default context. Ask the
      // IMM to restore its per-thread default instead of leaking a freshly
      // created context that the window would never release.
      ::ImmAssociateContextEx(hwnd_, nullptr, IACE_DEFAULT);
    }
    // All WM_IME_SETCONTEXT messages were swallowed while disabled and the
    // native focus window never changed (Flutter keeps every text field in
    // one HWND), so Windows will not re-send it by itself. Nudge the engine
    // to re-create its IME window, otherwise normal fields lose their
    // candidate list after the first password field.
    ::PostMessage(hwnd_, WM_IME_SETCONTEXT, TRUE, ISC_SHOWUIALL);
  }
}

// static
LRESULT CALLBACK ImeGuard::SubclassProc(HWND hwnd, UINT message,
                                        WPARAM wparam, LPARAM lparam,
                                        UINT_PTR, DWORD_PTR ref_data) {
  auto* self = reinterpret_cast<ImeGuard*>(ref_data);
  LRESULT result = 0;
  if (self != nullptr && self->HandleImeMessage(message, &result)) {
    return result;
  }
  return ::DefSubclassProc(hwnd, message, wparam, lparam);
}

bool ImeGuard::HandleImeMessage(UINT message, LRESULT* result) {
  if (ime_enabled_) {
    return false;
  }
  switch (message) {
    case WM_IME_SETCONTEXT: {
      // Windows re-sends this whenever the window is (re)activated and may
      // re-associate a default context behind our back. Detach it again and
      // answer with wParam=FALSE / no ISC_SHOWUI* flags, so the system keeps
      // every IME UI surface hidden. Swallowing the message also prevents the
      // engine from calling CreateImeWindow() and re-positioning the
      // candidate list over the password field.
      if (HIMC context = ::ImmGetContext(hwnd_)) {
        ::ImmNotifyIME(context, NI_CLOSECANDIDATE, 0, 0);
        ::ImmReleaseContext(hwnd_, context);
      }
      const HIMC context_to_restore = ::ImmAssociateContext(hwnd_, nullptr);
      if (saved_context_ == nullptr) {
        saved_context_ = context_to_restore;
      }
      // wParam=0 tells the engine's OnImeSetContext not to create the caret /
      // IME window; lParam=0 hides every ISC_SHOWUI* surface. Passing this on
      // through DefSubclassProc keeps the subclass chain intact.
      *result = ::DefSubclassProc(hwnd_, message, 0, 0);
      return true;
    }
    case WM_IME_STARTCOMPOSITION:
    case WM_IME_COMPOSITION:
    case WM_IME_ENDCOMPOSITION:
    case WM_IME_NOTIFY:
    case WM_IME_REQUEST:
    case WM_IME_CHAR:
      // No composing text may reach the Flutter text input plugin. Ordinary
      // WM_CHAR / WM_KEYDOWN messages are not IME messages and pass through,
      // so typing an ASCII password is unaffected.
      *result = TRUE;
      return true;
    default:
      return false;
  }
}
