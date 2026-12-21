#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  first_frame_ready_ = false;
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  ime_guard_ = std::make_unique<ImeGuard>(flutter_controller_->engine()->messenger());
  ime_guard_->Attach(flutter_controller_->view()->GetNativeWindow());
  video_host_ = std::make_unique<VideoHost>(
      GetHandle(), flutter_controller_->engine()->messenger());
  app_window_ = std::make_unique<AppWindow>(
      GetHandle(), flutter_controller_->engine()->messenger());

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    first_frame_ready_ = true;
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  ime_guard_.reset();
  app_window_ = nullptr;
  video_host_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_GETMINMAXINFO) {
    const int dpi = static_cast<int>(::GetDpiForWindow(hwnd));
    auto* limits = reinterpret_cast<MINMAXINFO*>(lparam);
    limits->ptMinTrackSize = {::MulDiv(520, dpi, 96), ::MulDiv(400, dpi, 96)};
    return 0;
  }
  if (message == WM_NCCALCSIZE) {
    if (wparam && ::IsZoomed(hwnd) &&
        (::GetWindowLongPtrW(hwnd, GWL_STYLE) & WS_THICKFRAME)) {
      const UINT dpi = ::GetDpiForWindow(hwnd);
      const int padding = ::GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
      ::InflateRect(&params->rgrc[0],
                    -::GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi) - padding,
                    -::GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) - padding);
    }
    return 0;
  }
  if (!first_frame_ready_ && message == AppWindow::ShowMessage()) return 0;

  // First, so the close button reaches Dart even while the video window makes
  // the engine think this is not the last window.
  if (app_window_) {
    std::optional<LRESULT> result =
        app_window_->HandleMessage(message, wparam, lparam);
    if (result) {
      return *result;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_WINDOWPOSCHANGED:
      if (video_host_) {
        video_host_->Sync();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
