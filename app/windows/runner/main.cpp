#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter_windows.h>
#include <windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "tray.h"
#include "utils.h"

namespace {

// Everything this program starts (the core) ends with it, however it ends: closed, ended in the task manager or
// crashed. A core left behind would keep the tunnel, and the computer without internet.
void KeepChildrenWithUs() {
  HANDLE job = ::CreateJobObject(nullptr, nullptr);
  if (!job) {
    return;
  }
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {};
  limits.BasicLimitInformation.LimitFlags =
      JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE | JOB_OBJECT_LIMIT_BREAKAWAY_OK;
  // (the handle is never closed by us: the system closes it when the program ends)
  if (::SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits,
                                sizeof(limits))) {
    ::AssignProcessToJobObject(job, ::GetCurrentProcess());
  }
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  // one AVET at a time: a second start only brings the first one's window forward
  // (when the running instance is elevated, a non-elevated shortcut launch gets ERROR_ACCESS_DENIED on the mutex)
  ::CreateMutexW(nullptr, TRUE, L"Local\\AVET.single");
  const DWORD mutex_err = ::GetLastError();
  if (mutex_err == ERROR_ALREADY_EXISTS || mutex_err == ERROR_ACCESS_DENIED) {
    HWND first = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"AVET");
    if (first) {
      DWORD pid = 0;
      ::GetWindowThreadProcessId(first, &pid);
      if (pid != 0) ::AllowSetForegroundWindow(pid);
      ::PostMessageW(first, kShowMessage, 0, 0);
    }
    return EXIT_SUCCESS;
  }

  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  KeepChildrenWithUs();

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  bool hidden = false;
  for (const auto& argument : command_line_arguments) {
    if (argument == "--autostart") hidden = true;
  }
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // the interface on a thread of its own: on the platform's (the default of this Flutter) a frame came every 32 ms on
  // Windows, 31 a second on a screen of 280, and everything that moved went in jerks (measured: 3.6 ms this way)
  project.set_ui_thread_policy(flutter::UIThreadPolicy::RunOnSeparateThread);
  FlutterWindow window(project);
  if (hidden) window.StartHidden();
  Win32Window::Point origin(40, 40);
  // (the first start: sized proportionally to the primary monitor's work area and centered;
  // later the window opens as it was left, clamped to the current monitor)
  Win32Window::Size size(820, 720);
  HMONITOR monitor =
      ::MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO mi = {};
  mi.cbSize = sizeof(mi);
  if (::GetMonitorInfoW(monitor, &mi)) {
    UINT dpi = ::FlutterDesktopGetDpiForMonitor(monitor);
    const double scale = (dpi > 0 ? dpi : ::GetDpiForSystem()) / 96.0;
    const double workW = (mi.rcWork.right - mi.rcWork.left) / scale;
    const double workH = (mi.rcWork.bottom - mi.rcWork.top) / scale;
    const int maxW = std::max(400, static_cast<int>(workW) - 40);
    const int maxH = std::max(560, static_cast<int>(workH) - 40);
    const int w = std::min(maxW, std::clamp(static_cast<int>(workW * 0.45), 720, 860));
    const int h = std::min(maxH, std::clamp(static_cast<int>(workH * 0.72), 620, 780));
    size.width = static_cast<unsigned int>(w);
    size.height = static_cast<unsigned int>(h);
    origin.x = static_cast<unsigned int>(
        std::max(0.0, mi.rcWork.left / scale + (workW - w) / 2.0));
    origin.y = static_cast<unsigned int>(
        std::max(0.0, mi.rcWork.top / scale + (workH - h) / 2.0));
  }
  if (!window.Create(L"AVET", origin, size)) {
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
