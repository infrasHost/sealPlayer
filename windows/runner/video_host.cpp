#include "video_host.h"

#include "utils.h"

#include <dxgi.h>
#include <wrl/client.h>
#include <dwmapi.h>
#include <imm.h>
#include <flutter/standard_method_codec.h>

namespace {

const wchar_t kClassName[] = L"SEALPLAYER_VIDEO_HOST";

flutter::EncodableList VideoAdapters() {
  using Microsoft::WRL::ComPtr;
  flutter::EncodableList names;
  ComPtr<IDXGIFactory1> factory;
  if (FAILED(::CreateDXGIFactory1(IID_PPV_ARGS(&factory)))) return names;
  for (UINT index = 0; ; ++index) {
    ComPtr<IDXGIAdapter1> adapter;
    if (FAILED(factory->EnumAdapters1(index, &adapter))) break;
    DXGI_ADAPTER_DESC1 desc{};
    if (SUCCEEDED(adapter->GetDesc1(&desc)) && !(desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE)) {
      names.emplace_back(Utf8FromUtf16(desc.Description));
    }
  }
  return names;
}

void RegisterWindowClass() {
  WNDCLASS window_class{};
  window_class.lpszClassName = kClassName;
  window_class.lpfnWndProc = ::DefWindowProc;
  window_class.hInstance = ::GetModuleHandle(nullptr);
  window_class.hbrBackground =
      static_cast<HBRUSH>(::GetStockObject(BLACK_BRUSH));
  // Fails harmlessly when already registered.
  ::RegisterClass(&window_class);
}

// Makes transparent Flutter pixels show the windows behind the main window.
// An empty blur region turns on per-pixel alpha without any blur.
// (DwmExtendFrameIntoClientArea shows the frame material instead, and breaks
// the title bar when combined with this.)
void SetSeeThrough(HWND window, bool enabled) {
  const HRGN region = ::CreateRectRgn(0, 0, -1, -1);
  DWM_BLURBEHIND blur_behind{};
  blur_behind.dwFlags = DWM_BB_ENABLE | DWM_BB_BLURREGION;
  blur_behind.fEnable = enabled;
  blur_behind.hRgnBlur = region;
  ::DwmEnableBlurBehindWindow(window, &blur_behind);
  ::DeleteObject(region);
}

// While video plays, letter keys are shortcuts. An active input method would
// swallow them into its composition window, so it is detached from the main
// window and the Flutter view inside it for that time.
void SetInputMethodEnabled(HWND window, bool enabled) {
  for (HWND target : {window, ::FindWindowEx(window, nullptr, nullptr, nullptr)}) {
    if (target) {
      ::ImmAssociateContextEx(target, nullptr, enabled ? IACE_DEFAULT : 0);
    }
  }
}

}  // namespace

VideoHost::VideoHost(HWND parent, flutter::BinaryMessenger* messenger)
    : parent_(parent) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "sealplayer/video_host",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "adapters") {
      result->Success(flutter::EncodableValue(VideoAdapters()));
    } else if (call.method_name() == "create") {
      const HWND window = Create();
      if (window) {
        result->Success(flutter::EncodableValue(
            static_cast<int64_t>(reinterpret_cast<intptr_t>(window))));
      } else {
        result->Error("create_failed", "CreateWindowEx failed");
      }
    } else if (call.method_name() == "destroy") {
      Destroy();
      result->Success();
    } else if (call.method_name() == "setInputMethod") {
      const bool* on = std::get_if<bool>(call.arguments());
      // Only meaningful while the video window exists; Destroy() restores it.
      if (window_) {
        SetInputMethodEnabled(parent_, on && *on);
      }
      result->Success();
    } else if (call.method_name() == "setFullscreen") {
      const bool* on = std::get_if<bool>(call.arguments());
      SetFullscreen(on && *on);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
}

// Borderless fullscreen on the monitor the window is on. The video window
// follows through Sync(), which runs on WM_WINDOWPOSCHANGED.
void VideoHost::SetFullscreen(bool on) {
  if (on == fullscreen_) {
    return;
  }
  fullscreen_ = on;
  if (on) {
    saved_style_ = ::GetWindowLongPtr(parent_, GWL_STYLE);
    saved_placement_.length = sizeof(saved_placement_);
    ::GetWindowPlacement(parent_, &saved_placement_);
    MONITORINFO monitor{};
    monitor.cbSize = sizeof(monitor);
    ::GetMonitorInfo(::MonitorFromWindow(parent_, MONITOR_DEFAULTTONEAREST),
                     &monitor);
    ::SetWindowLongPtr(parent_, GWL_STYLE,
                       saved_style_ & ~static_cast<LONG_PTR>(WS_OVERLAPPEDWINDOW));
    const RECT& area = monitor.rcMonitor;
    ::SetWindowPos(parent_, HWND_TOP, area.left, area.top,
                   area.right - area.left, area.bottom - area.top,
                   SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
  } else {
    ::SetWindowLongPtr(parent_, GWL_STYLE, saved_style_);
    ::SetWindowPlacement(parent_, &saved_placement_);
    ::SetWindowPos(parent_, nullptr, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                       SWP_FRAMECHANGED);
  }
  // Windows clips a maximized main HWND automatically. Preserve its
  // normal preference for restore even after playback ends.
  const DWORD corners = fullscreen_ ? 1 : 2;
  ::DwmSetWindowAttribute(parent_, 33, &corners, sizeof(corners));
  Sync();
}

VideoHost::~VideoHost() { Destroy(); }

HWND VideoHost::Create() {
  if (window_) {
    return window_;
  }
  RegisterWindowClass();
  // A separate top-level window: DWM does not alpha-blend sibling child
  // windows, so the video cannot live inside the main window.
  // Unowned on purpose, an owned window would sit above the main window.
  window_ = ::CreateWindowEx(WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW, kClassName,
                             L"", WS_POPUP | WS_CLIPCHILDREN, 0, 0, 0, 0,
                             nullptr, nullptr, ::GetModuleHandle(nullptr),
                             nullptr);
  if (!window_) {
    return nullptr;
  }
  // The video HWND is only a rendering surface. Its DWM stroke otherwise
  // shows through the transparent Flutter window even when maximized.
  const COLORREF no_border = 0xFFFFFFFE;  // DWMWA_COLOR_NONE (Windows 11)
  ::DwmSetWindowAttribute(window_, 34 /* DWMWA_BORDER_COLOR */, &no_border, sizeof(no_border));
  last_corners_ = 0;
  SetSeeThrough(parent_, true);
  SetInputMethodEnabled(parent_, false);
  Sync();
  return window_;
}

void VideoHost::Destroy() {
  if (!window_) {
    return;
  }
  SetSeeThrough(parent_, false);
  SetInputMethodEnabled(parent_, true);
  ::DestroyWindow(window_);
  window_ = nullptr;
}

void VideoHost::Sync() {
  if (!window_) {
    return;
  }
  if (::IsIconic(parent_) || !::IsWindowVisible(parent_)) {
    ::ShowWindow(window_, SW_HIDE);
    return;
  }
  // The video popup is never maximized itself, so mirror the main HWND.
  const DWORD corners = fullscreen_ || ::IsZoomed(parent_) ? 1 : 2;
  if (corners != last_corners_) {
    ::DwmSetWindowAttribute(window_, 33, &corners, sizeof(corners));
    last_corners_ = corners;
  }
  RECT area;
  ::GetClientRect(parent_, &area);
  POINT origin{0, 0};
  ::ClientToScreen(parent_, &origin);
  // A transparent topmost player needs its video in the same z-order band.
  // In particular, inserting after the last topmost HWND alone is ambiguous.
  const LONG_PTR main_band = ::GetWindowLongPtrW(parent_, GWL_EXSTYLE) & WS_EX_TOPMOST;
  if ((::GetWindowLongPtrW(window_, GWL_EXSTYLE) & WS_EX_TOPMOST) != main_band) {
    ::SetWindowPos(window_, main_band ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  }
  // Inserting after the parent keeps the video directly below it in z-order.
  ::SetWindowPos(window_, parent_, origin.x, origin.y, area.right, area.bottom,
                 SWP_NOACTIVATE | SWP_SHOWWINDOW);
}
