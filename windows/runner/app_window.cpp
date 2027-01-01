#include "app_window.h"

#include <flutter/standard_method_codec.h>
#include <commctrl.h>
#include <shellapi.h>
#include <windowsx.h>

#include <thread>

#include "resource.h"

namespace {

constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayId = 1;
constexpr UINT kMenuShow = 1;
constexpr UINT kMenuQuit = 2;

double NumberAt(const flutter::EncodableList& values, size_t index) {
  if (const auto* number = std::get_if<double>(&values[index])) {
    return *number;
  }
  if (const auto* integer = std::get_if<int32_t>(&values[index])) {
    return *integer;
  }
  return 0;
}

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
  // The Flutter view is a child HWND covering the client area. Let real
  // pointer input reach the parent only in its native non-client regions.
  if (HWND view = ::GetWindow(window_, GW_CHILD)) {
    ::SetWindowSubclass(view, ViewHitTest, 1, reinterpret_cast<DWORD_PTR>(this));
  }
  events_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "sealplayer/window_chrome",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const std::string& method = call.method_name();
    if (method == "buildNumber") {
      result->Success(flutter::EncodableValue(FLUTTER_VERSION_BUILD));
      return;
    } else if (method == "openStoreUpdates") {
      const auto status = ::ShellExecuteW(
          window_, L"open", L"ms-windows-store://downloadsandupdates",
          nullptr, nullptr, SW_SHOWNORMAL);
      const bool opened = reinterpret_cast<INT_PTR>(status) > 32;
      result->Success(flutter::EncodableValue(opened));
      return;
    } else if (method == "setCloseHandled") {
      close_handled_ = std::get<bool>(*call.arguments());
    } else if (method == "setTray") {
      const auto& arguments = std::get<flutter::EncodableList>(*call.arguments());
      tray_ = std::get<bool>(arguments[0]);
      tooltip_ = Utf16(std::get<std::string>(arguments[1]));
      show_label_ = Utf16(std::get<std::string>(arguments[2]));
      quit_label_ = Utf16(std::get<std::string>(arguments[3]));
      UpdateTray();
    } else if (method == "chromeEnable") {
      const auto* token = std::get_if<int32_t>(call.arguments());
      if (!token) {
        result->Error("bad_args", "token expected");
        return;
      }
      if (chrome_token_ != *token) ClearChrome();
      chrome_token_ = *token;
      chrome_enabled_ = true;
      SendMaximized(true);
      SendPinned(true);
    } else if (method == "chromeTogglePin") {
      const auto* token = std::get_if<int32_t>(call.arguments());
      if (chrome_enabled_ && token && *token == chrome_token_) {
        const bool pinned = (::GetWindowLongPtrW(window_, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
        if (::SetWindowPos(window_, pinned ? HWND_NOTOPMOST : HWND_TOPMOST, 0, 0, 0, 0,
                           SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE)) {
          player_set_pin_ = !pinned;
        }
        SendPinned(true);
      }
    } else if (method == "chromeButton") {
      const auto* index = std::get_if<int32_t>(call.arguments());
      if (chrome_enabled_ && index && *index >= 0 && *index < 3) {
        const int commands[] = {SC_MINIMIZE, ::IsZoomed(window_) ? SC_RESTORE : SC_MAXIMIZE, SC_CLOSE};
        ::PostMessageW(window_, WM_SYSCOMMAND, commands[*index], 0);
      }
    } else if (method == "chromeDisable") {
      const auto* token = std::get_if<int32_t>(call.arguments());
      // A new page may have enabled its own chrome before this page is disposed.
      if (token && *token == chrome_token_ && chrome_enabled_) {
        chrome_enabled_ = false;
        ClearChrome();
      }
    } else if (method == "chromeDrag" || method == "chromeBounds") {
      const auto* arguments =
          std::get_if<flutter::EncodableList>(call.arguments());
      const auto* token =
          arguments && !arguments->empty() ? std::get_if<int32_t>(&(*arguments)[0])
                                           : nullptr;
      // Token alone clears the drag region.
      if (token && *token == chrome_token_ && chrome_enabled_) {
        if (method == "chromeBounds") {
          if (arguments->size() == 5) {
            caption_left_ = NumberAt(*arguments, 1);
            caption_top_ = NumberAt(*arguments, 2);
            caption_right_ = NumberAt(*arguments, 3);
            caption_bottom_ = NumberAt(*arguments, 4);
          } else {
            caption_right_ = caption_left_;
          }
        } else {
          chrome_drag_.clear();
          if ((arguments->size() - 1) % 4 == 0) {
            for (size_t i = 1; i < arguments->size(); i += 4) {
              chrome_drag_.push_back({NumberAt(*arguments, i), NumberAt(*arguments, i+1),
                                      NumberAt(*arguments, i+2), NumberAt(*arguments, i+3)});
            }
          }
        }
      }
    } else if (method == "hideToTray" || method == "notifyTray") {
      if (method == "hideToTray") {
        // A one-off background download must outlive changes to setTray.
        hidden_ = true;
        UpdateTray();
        if (tray_added_) ::ShowWindow(window_, SW_HIDE);
      }
      if (hidden_ && tray_added_) {
        NOTIFYICONDATAW data{};
        data.cbSize = sizeof(data);
        data.hWnd = window_;
        data.uID = kTrayId;
        data.uFlags = NIF_INFO | NIF_REALTIME;
        data.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON | NIIF_RESPECT_QUIET_TIME;
        data.hBalloonIcon = ::LoadIconW(::GetModuleHandleW(nullptr),
                                        MAKEINTRESOURCEW(IDI_APP_ICON));
        wcsncpy_s(data.szInfoTitle, tooltip_.c_str(), _TRUNCATE);
        const auto message = Utf16(std::get<std::string>(*call.arguments()));
        wcsncpy_s(data.szInfo, message.c_str(), _TRUNCATE);
        // Explorer can be slow. The task owns its data and no AppWindow pointer.
        std::thread([data]() mutable {
          if (::IsWindow(data.hWnd) && !::IsWindowVisible(data.hWnd)) {
            ::Shell_NotifyIconW(NIM_MODIFY, &data);
          }
        }).detach();
      }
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

LRESULT CALLBACK AppWindow::ViewHitTest(HWND view, UINT message, WPARAM wparam,
                                        LPARAM lparam, UINT_PTR id, DWORD_PTR data) {
  const auto* owner = reinterpret_cast<const AppWindow*>(data);
  if (message == WM_NCHITTEST && owner->chrome_enabled_) {
    const POINTS p = MAKEPOINTS(lparam);
    if (owner->HitTest(POINT{p.x, p.y}) != HTCLIENT) return HTTRANSPARENT;
  }
  if (message == WM_NCDESTROY) ::RemoveWindowSubclass(view, ViewHitTest, id);
  return ::DefSubclassProc(view, message, wparam, lparam);
}

AppWindow::~AppWindow() {
  if (HWND view = ::GetWindow(window_, GW_CHILD)) {
    ::RemoveWindowSubclass(view, ViewHitTest, 1);
  }
  tray_ = false;
  hidden_ = false;
  UpdateTray();
}

std::optional<LRESULT> AppWindow::HandleMessage(UINT message, WPARAM wparam,
                                                LPARAM lparam) {
  if (chrome_enabled_) {
    if (message == WM_WINDOWPOSCHANGED) SendPinned();
    if (message == WM_NCHITTEST) {
      const POINTS point = MAKEPOINTS(lparam);
      return HitTest(POINT{point.x, point.y});
    }
    if (message == WM_MOUSEMOVE && chrome_down_ >= 0) {
      const POINT point{GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
      const bool inside = ButtonAt(point) == chrome_down_;
      SetHover(inside ? chrome_down_ : -1);
      SetPressed(inside);
      return 0;
    }
    if (message == WM_NCMOUSEMOVE) {
      const POINTS point = MAKEPOINTS(lparam);
      POINT client{point.x, point.y};
      ::ScreenToClient(window_, &client);
      SetHover(ButtonAt(client));
      TRACKMOUSEEVENT track{sizeof(track), TME_LEAVE | TME_NONCLIENT, window_,
                            0};
      ::TrackMouseEvent(&track);
      return std::nullopt;
    }
    if (message == WM_NCMOUSELEAVE) {
      SetHover(-1);
      return std::nullopt;
    }
    if (message == WM_NCLBUTTONDOWN &&
        (wparam == HTMINBUTTON || wparam == HTMAXBUTTON || wparam == HTCLOSE)) {
      chrome_down_ = wparam == HTMINBUTTON ? 0 : wparam == HTMAXBUTTON ? 1 : 2;
      ::SetCapture(window_);
      SetHover(chrome_down_);
      SetPressed(true);
      return 0;
    }
    if ((message == WM_LBUTTONUP || message == WM_NCLBUTTONUP) && chrome_down_ >= 0) {
      POINT point{};
      ::GetCursorPos(&point);
      ::ScreenToClient(window_, &point);
      RECT area{};
      ::GetClientRect(window_, &area);
      const int button = chrome_down_;
      chrome_down_ = -1;
      ::ReleaseCapture();
      SetPressed(false);
      if (::PtInRect(&area, point) && ButtonAt(point) == button) {
        const int commands[] = {SC_MINIMIZE, ::IsZoomed(window_) ? SC_RESTORE : SC_MAXIMIZE, SC_CLOSE};
        ::PostMessageW(window_, WM_SYSCOMMAND, commands[button], 0);
      }
      return 0;
    }
    if (message == WM_CAPTURECHANGED || message == WM_CANCELMODE) {
      chrome_down_ = -1;
      SetPressed(false);
    }
    if (message == WM_NCLBUTTONDOWN || message == WM_NCLBUTTONDBLCLK ||
        message == WM_NCRBUTTONUP) {
      // Flutter's top-level handler may consume these before DefWindowProc.
      // Let Windows track the caption click (including drag-off cancellation),
      // start the native move/resize loop, or show the system menu.
      if (message == WM_NCLBUTTONDOWN) SetPressed(true);
      const auto handled = ::DefWindowProcW(window_, message, wparam, lparam);
      if (message == WM_NCLBUTTONDOWN) SetPressed(false);
      return handled;
    }
    if (message == WM_NCLBUTTONUP || message == WM_CANCELMODE) {
      SetPressed(false);
      return std::nullopt;
    }
    if (message == WM_SIZE || message == WM_DPICHANGED) {
      // The rect is stale; no drag until Flutter reports the new layout, so a
      // stale rect cannot swallow a click on a control that moved.
      chrome_drag_.clear();
      caption_right_ = caption_left_;
      events_->InvokeMethod("chromeLayout", nullptr);
      if (message == WM_SIZE) SendMaximized();
      return std::nullopt;
    }
  }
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
    if (lparam == WM_LBUTTONUP || lparam == NIN_BALLOONUSERCLICK) {
      Show();
    } else if (lparam == WM_RBUTTONUP) {
      ShowMenu();
    }
    return 0;
  }
  return std::nullopt;
}

UINT AppWindow::Dpi() const {
  const UINT dpi = ::GetDpiForWindow(window_);
  return dpi == 0 ? 96 : dpi;
}

LONG AppWindow::Dips(double dips) const {
  return static_cast<LONG>(dips * Dpi() / 96.0 + 0.5);
}

int AppWindow::ButtonAt(POINT client) const {
  RECT buttons{Dips(caption_left_), Dips(caption_top_), Dips(caption_right_), Dips(caption_bottom_)};
  if (!::PtInRect(&buttons, client)) return -1;
  return static_cast<int>((client.x - buttons.left) * 3 / (buttons.right - buttons.left));
}

LRESULT AppWindow::HitTest(POINT screen) const {
  POINT point = screen;
  ::ScreenToClient(window_, &point);
  RECT bounds;
  ::GetClientRect(window_, &bounds);
  if (!::PtInRect(&bounds, point)) {
    return HTNOWHERE;
  }

  // Resize borders first, so the caption never steals the window edge.
  if (!::IsZoomed(window_) && (::GetWindowLongPtr(window_, GWL_STYLE) & WS_THICKFRAME)) {
    const LONG border_x = ::GetSystemMetricsForDpi(SM_CXSIZEFRAME, Dpi()) +
                          ::GetSystemMetricsForDpi(SM_CXPADDEDBORDER, Dpi());
    const LONG border_y = ::GetSystemMetricsForDpi(SM_CYSIZEFRAME, Dpi()) +
                          ::GetSystemMetricsForDpi(SM_CXPADDEDBORDER, Dpi());
    const bool left = point.x < border_x;
    const bool right = point.x >= bounds.right - border_x;
    const bool top = point.y < border_y;
    const bool bottom = point.y >= bounds.bottom - border_y;
    if (top && left) return HTTOPLEFT;
    if (top && right) return HTTOPRIGHT;
    if (bottom && left) return HTBOTTOMLEFT;
    if (bottom && right) return HTBOTTOMRIGHT;
    if (left) return HTLEFT;
    if (right) return HTRIGHT;
    if (top) return HTTOP;
    if (bottom) return HTBOTTOM;
  }

  switch (ButtonAt(point)) {
    case 2: return HTCLOSE;
    case 1: return HTMAXBUTTON;
    case 0: return HTMINBUTTON;
  }
  if (!chrome_drag_.empty()) {
    const auto contains = [&](const std::array<double, 4>& r) {
      RECT rect{Dips(r[0]), Dips(r[1]), Dips(r[2]), Dips(r[3])};
      return ::PtInRect(&rect, point) != FALSE;
    };
    if (contains(chrome_drag_.front())) {
      for (size_t i = 1; i < chrome_drag_.size(); ++i) {
        if (contains(chrome_drag_[i])) return HTCLIENT;
      }
      return HTCAPTION;
    }
  }
  return HTCLIENT;
}

void AppWindow::ClearChrome() {
  caption_right_ = caption_left_;
  chrome_drag_.clear();
  if (chrome_down_ >= 0 && ::GetCapture() == window_) ::ReleaseCapture();
  chrome_down_ = -1;
  SetHover(-1);
  SetPressed(false);
  ClearPlayerPin();
}

void AppWindow::SetHover(int button) {
  if (button == chrome_hover_) return;
  chrome_hover_ = button;
  events_->InvokeMethod(
      "chromeHover",
      std::make_unique<flutter::EncodableValue>(static_cast<int32_t>(button)));
}

void AppWindow::SetPressed(bool pressed) {
  if (pressed == chrome_pressed_) return;
  chrome_pressed_ = pressed;
  events_->InvokeMethod("chromePressed",
                        std::make_unique<flutter::EncodableValue>(pressed));
}

void AppWindow::SendMaximized(bool force) {
  const bool maximized = ::IsZoomed(window_) != FALSE;
  if (!force && maximized == chrome_maximized_) return;
  chrome_maximized_ = maximized;
  events_->InvokeMethod("chromeMaximized",
                        std::make_unique<flutter::EncodableValue>(maximized));
}

void AppWindow::SendPinned(bool force) {
  const bool pinned = (::GetWindowLongPtrW(window_, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
  if (!force && pinned == chrome_pinned_) return;
  chrome_pinned_ = pinned;
  events_->InvokeMethod("chromePinned", std::make_unique<flutter::EncodableValue>(pinned));
}

void AppWindow::ClearPlayerPin() {
  if (!player_set_pin_) return;
  player_set_pin_ = false;
  ::SetWindowPos(window_, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void AppWindow::Show() {
  ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window_);
  if (hidden_) {
    hidden_ = false;
    if (!tray_) UpdateTray();
    channel_->InvokeMethod("shown", nullptr);
  }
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
  if (!tray_ && !hidden_) {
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
  if (tray_added_ && ::Shell_NotifyIconW(NIM_MODIFY, &data)) return;
  tray_added_ = ::Shell_NotifyIconW(NIM_ADD, &data) != FALSE;
  // If Explorer cannot restore the icon, the window must remain reachable.
  if (!tray_added_ && hidden_) Show();
}
