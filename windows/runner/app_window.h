#ifndef RUNNER_APP_WINDOW_H_
#define RUNNER_APP_WINDOW_H_

#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#ifndef WINVER
#define WINVER 0x0A00
#endif

#include <flutter/binary_messenger.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>
#include <array>
#include <vector>

// The close button, the tray icon, bringing the window back, and the browse
// page title bar.
//
// Channel "sealplayer/window", calls from Dart:
//   setCloseHandled(bool) -> null. While true the close button does not close the
//       window: Dart receives "close" and answers with "hide" or "quit".
//   setTray([bool visible, tooltip, showLabel, quitLabel]) -> null
//   hide -> null
//   show -> null
//   quit -> null, closes the window for good
//   chromeEnable(token) -> null. Removes the system caption and treats the
//       top strip as non-client. Newest token owns the chrome.
//   chromeDisable(token) -> null. Restores the system caption unless a newer
//       token has taken over.
//   chromeDrag([token, band LTRB, ...control LTRBs]) -> null. Drag region in
//       logical pixels; [token] alone clears it. The rest stays client area.
// Calls to Dart: "close" (close button), "quit" (tray menu), and on the event
// channel "sealplayer/window_chrome": "chromeHover" (0 minimize, 1 maximize,
// 2 close, -1 none), "chromePressed" (bool), "chromeMaximized" (bool),
// "chromeLayout" (resize/DPI changed, report the drag rect again).
class AppWindow {
 public:
  AppWindow(HWND window, flutter::BinaryMessenger* messenger);
  ~AppWindow();

  // Handles the messages this class owns. Call before anything else sees them.
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

  // Posted by a second instance to bring this one to the front.
  static UINT ShowMessage();

 private:
  void Show();
  void ShowMenu();
  void UpdateTray();

  // Custom title bar is active: the system caption is gone and the top strip
  // is handled as non-client, so dragging, Snap, resize, maximize/restore,
  // double-click, the system menu and the caption buttons stay native.
  UINT Dpi() const;
  LONG Dips(double dips) const;
  int ButtonAt(POINT client) const;
  LRESULT HitTest(POINT screen) const;
  static LRESULT CALLBACK ViewHitTest(HWND view, UINT message, WPARAM wparam,
                                      LPARAM lparam, UINT_PTR id, DWORD_PTR data);
  void ApplyChrome();
  void SetHover(int button);
  void SetPressed(bool pressed);
  void SendMaximized(bool force = false);
  void SendPinned(bool force = false);
  void ClearPlayerPin();

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  // Native to Dart only: hover, press and maximize state of the caption.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> events_;
  UINT taskbar_created_;
  bool close_handled_ = false;
  bool quitting_ = false;
  bool tray_ = false;
  bool tray_added_ = false;
  std::wstring tooltip_;
  std::wstring show_label_;
  std::wstring quit_label_;

  bool chrome_enabled_ = false;
  int chrome_token_ = 0;
  // First rectangle is the caption band; the rest are its interactive controls.
  std::vector<std::array<double, 4>> chrome_drag_;
  double caption_left_ = 0, caption_top_ = 0, caption_right_ = 0, caption_bottom_ = 0;
  int chrome_down_ = -1;
  int chrome_hover_ = -1;
  bool chrome_pressed_ = false;
  bool chrome_maximized_ = false;
  bool chrome_pinned_ = false;
  bool player_set_pin_ = false;
};

#endif  // RUNNER_APP_WINDOW_H_
