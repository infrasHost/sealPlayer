#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <appmodel.h>

#include <string>

#include "app_window.h"
#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Match the settings directory's scope across upgrades. The installer and
  // older portable builds rely on the original unpackaged names.
  wchar_t family[PACKAGE_FAMILY_NAME_MAX_LENGTH + 1];
  UINT32 length = ARRAYSIZE(family);
  const LONG status = ::GetCurrentPackageFamilyName(&length, family);
  std::wstring suffix;
  if (status == ERROR_SUCCESS) {
    suffix = L".";
    suffix += family;
  } else if (status != APPMODEL_ERROR_NO_PACKAGE) {
    return EXIT_FAILURE;
  }

  constexpr wchar_t kTitle[] = L"Seal Player";
  const std::wstring mutex_name = L"SealPlayer.SingleInstance" + suffix;
  const std::wstring window_class = L"FLUTTER_RUNNER_WIN32_WINDOW" + suffix;
  // Keep the mutex open until the process exits, including engine shutdown.
  if (!::CreateMutexW(nullptr, FALSE, mutex_name.c_str())) {
    return EXIT_FAILURE;
  }
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(window_class.c_str(), kTitle);
    if (existing) {
      DWORD pid = 0;
      if (::GetWindowThreadProcessId(existing, &pid)) {
        ::AllowSetForegroundWindow(pid);
      }
      ::PostMessageW(existing, AppWindow::ShowMessage(), 0, 0);
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Size size(1280, 720);
  if (!window.Create(window_class, kTitle, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
