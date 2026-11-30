#ifndef RUNNER_APP_WINDOW_H_
#define RUNNER_APP_WINDOW_H_

#include <flutter/binary_messenger.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>
#include <optional>
#include <string>

// The close button, the tray icon, and bringing the window back.
//
// Channel "sealplayer/window", calls from Dart:
//   setCloseHandled(bool) -> null. While true the close button does not close the
//       window: Dart receives "close" and answers with "hide" or "quit".
//   setTray([bool visible, tooltip, showLabel, quitLabel]) -> null
//   hide -> null
//   show -> null
//   quit -> null, closes the window for good
// Calls to Dart: "close" (close button), "quit" (tray menu).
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

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  UINT taskbar_created_;
  bool close_handled_ = false;
  bool quitting_ = false;
  bool tray_ = false;
  bool tray_added_ = false;
  std::wstring tooltip_;
  std::wstring show_label_;
  std::wstring quit_label_;
};

#endif  // RUNNER_APP_WINDOW_H_
