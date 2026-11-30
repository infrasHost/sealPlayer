#include "app_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include "resource.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuShow = 1;
constexpr UINT kMenuQuit = 2;

std::wstring Utf16(const std::string& text) {
  const int length = ::MultiByteToWideChar(
      CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
  std::wstring wide(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(),
                        static_cast<int>(text.size()), wide.data(), length);
  return wide;
}

}  // namespace

UINT AppWindow::ShowMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"SealPlayer.Show");
  return message;
}

AppWindow::AppWindow(HWND window, flutter::BinaryMessenger* messenger)
    : window_(window),
      // Sent to every top-level window when Explorer restarts and the tray is empty.
      taskbar_created_(::RegisterWindowMessageW(L"TaskbarCreated")) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "sealplayer/window",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const std::string& method = call.method_name();
    if (method == "setCloseHandled") {
      close_handled_ = std::get<bool>(*call.arguments());
    } else if (method == "setTray") {
      const auto& arguments = std::get<flutter::EncodableList>(*call.arguments());
      tray_ = std::get<bool>(arguments[0]);
      tooltip_ = Utf16(std::get<std::string>(arguments[1]));
      show_label_ = Utf16(std::get<std::string>(arguments[2]));
      quit_label_ = Utf16(std::get<std::string>(arguments[3]));
      UpdateTray();
    } else if (method == "hide") {
      ::ShowWindow(window_, SW_HIDE);
    } else if (method == "show") {
      Show();
    } else if (method == "quit") {
      // Posted, not destroyed here: this handler runs inside the engine that the
      // window owns.
      quitting_ = true;
      ::PostMessageW(window_, WM_CLOSE, 0, 0);
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });
}

AppWindow::~AppWindow() {
  tray_ = false;
  UpdateTray();
}

std::optional<LRESULT> AppWindow::HandleMessage(UINT message, WPARAM wparam,
                                                LPARAM lparam) {
  if (message == WM_CLOSE) {
    if (!close_handled_ || quitting_) {
      return std::nullopt;
    }
    if (::IsIconic(window_)) {
      ::ShowWindow(window_, SW_RESTORE);
    }
    channel_->InvokeMethod("close", nullptr);
    return 0;
  }
  if (message == ShowMessage()) {
    Show();
    return 0;
  }
  if (message == taskbar_created_) {
    tray_added_ = false;
    UpdateTray();
    return std::nullopt;
  }
  if (message == kTrayMessage) {
    if (lparam == WM_LBUTTONUP) {
      Show();
    } else if (lparam == WM_RBUTTONUP) {
      ShowMenu();
    }
    return 0;
  }
  return std::nullopt;
}

void AppWindow::Show() {
  ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window_);
}

void AppWindow::ShowMenu() {
  HMENU menu = ::CreatePopupMenu();
  ::AppendMenuW(menu, MF_STRING, kMenuShow, show_label_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kMenuQuit, quit_label_.c_str());
  POINT cursor;
  ::GetCursorPos(&cursor);
  // Without this the menu stays open when the user clicks somewhere else.
  ::SetForegroundWindow(window_);
  const int command = ::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, cursor.x, cursor.y,
      0, window_, nullptr);
  ::DestroyMenu(menu);
  if (command == kMenuShow) {
    Show();
  } else if (command == kMenuQuit) {
    // Dart stops playback and saves before it answers with "quit".
    channel_->InvokeMethod("quit", nullptr);
  }
}

void AppWindow::UpdateTray() {
  NOTIFYICONDATAW data{};
  data.cbSize = sizeof(data);
  data.hWnd = window_;
  data.uID = kTrayId;
  if (!tray_) {
    if (tray_added_) {
      ::Shell_NotifyIconW(NIM_DELETE, &data);
      tray_added_ = false;
    }
    return;
  }
  data.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = ::LoadIconW(::GetModuleHandleW(nullptr),
                           MAKEINTRESOURCEW(IDI_APP_ICON));
  wcsncpy_s(data.szTip, tooltip_.c_str(), _TRUNCATE);
  if (::Shell_NotifyIconW(tray_added_ ? NIM_MODIFY : NIM_ADD, &data)) {
    tray_added_ = true;
  }
}
