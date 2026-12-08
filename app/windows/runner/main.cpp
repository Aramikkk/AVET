#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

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
  limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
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
  ::CreateMutexW(nullptr, TRUE, L"Local\\AVET.single");
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND first = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"AVET");
    if (first) ::PostMessageW(first, kShowMessage, 0, 0);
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
  Win32Window::Point origin(10, 10);
  // (the first start; later the window opens as it was left)
  Win32Window::Size size(1000, 952);
  // (not larger than a small screen has room for: its own size is given at 96 dots to the inch, Create enlarges it)
  RECT work;
  if (::SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0)) {
    const double scale = ::GetDpiForSystem() / 96.0;
    const auto wide =
        static_cast<unsigned int>((work.right - work.left) / scale) - 20;
    const auto tall =
        static_cast<unsigned int>((work.bottom - work.top) / scale) - 20;
    if (wide < size.width) size.width = wide;
    if (tall < size.height) size.height = tall;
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
