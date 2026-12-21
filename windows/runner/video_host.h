#ifndef RUNNER_VIDEO_HOST_H_
#define RUNNER_VIDEO_HOST_H_

#include <flutter/binary_messenger.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// Owns the native window that mpv renders into (via its `wid` option).
// It is a separate top-level window kept directly below the main window and
// matched to its client area; Flutter paints transparent pixels where the
// video should show through.
//
// Channel "sealplayer/video_host":
//   create  -> int64 HWND of the video window
//   destroy -> null
//   setInputMethod(bool) -> null, off by default while the video window exists
//   setFullscreen(bool) -> null, borderless fullscreen of the main window
class VideoHost {
 public:
  VideoHost(HWND parent, flutter::BinaryMessenger* messenger);
  ~VideoHost();

  // Call when the parent moves, resizes, changes z-order or visibility.
  void Sync();

 private:
  HWND Create();
  void Destroy();
  void SetFullscreen(bool on);

  HWND parent_;
  HWND window_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  DWORD last_corners_ = 0;
  bool fullscreen_ = false;
  LONG_PTR saved_style_ = 0;
  WINDOWPLACEMENT saved_placement_{};
};

#endif  // RUNNER_VIDEO_HOST_H_
