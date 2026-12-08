#include "flutter_window.h"

#include <commdlg.h>
#include <dwmapi.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "program_icon.h"
#include "tray.h"
#include "utils.h"

namespace {

// (Windows 11; older systems answer with an error and keep their own bar)
constexpr DWORD kDarkMode = 20;
constexpr DWORD kBorderColor = 34;
constexpr DWORD kCaptionColor = 35;
constexpr DWORD kTextColor = 36;

void PaintFrame(HWND window, int64_t argb, bool dark) {
  const COLORREF ground =
      RGB((argb >> 16) & 0xFF, (argb >> 8) & 0xFF, argb & 0xFF);
  const COLORREF text = dark ? RGB(0xE6, 0xE6, 0xE6) : RGB(0x1B, 0x1B, 0x1B);
  const BOOL immersive = dark;
  DwmSetWindowAttribute(window, kDarkMode, &immersive, sizeof(immersive));
  DwmSetWindowAttribute(window, kCaptionColor, &ground, sizeof(ground));
  DwmSetWindowAttribute(window, kBorderColor, &ground, sizeof(ground));
  DwmSetWindowAttribute(window, kTextColor, &text, sizeof(text));
}

// Where the window was left and how large, kept for the next start.
constexpr wchar_t kKey[] = L"Software\\AVET";
constexpr wchar_t kPlace[] = L"Window";

void KeepPlace(HWND window) {
  WINDOWPLACEMENT place = {};
  place.length = sizeof(place);
  if (!GetWindowPlacement(window, &place)) return;
  RegSetKeyValueW(HKEY_CURRENT_USER, kKey, kPlace, REG_BINARY, &place,
                  sizeof(place));
}

// Shows the window where it was left; false when nothing is kept yet.
bool ShowAtKeptPlace(HWND window) {
  WINDOWPLACEMENT place = {};
  DWORD size = sizeof(place);
  if (RegGetValueW(HKEY_CURRENT_USER, kKey, kPlace, RRF_RT_REG_BINARY, nullptr,
                   &place, &size) != ERROR_SUCCESS ||
      size != sizeof(place) || place.length != sizeof(place)) {
    return false;
  }
  // (left minimised: opened as it was before that)
  place.showCmd = place.showCmd == SW_SHOWMAXIMIZED ||
                          (place.showCmd == SW_SHOWMINIMIZED &&
                           (place.flags & WPF_RESTORETOMAXIMIZED))
                      ? SW_SHOWMAXIMIZED
                      : SW_SHOWNORMAL;
  return SetWindowPlacement(window, &place) != 0;
}

// A program picked by the user in Windows' own window; empty when none was.
std::string PickProgram(HWND owner) {
  wchar_t file[MAX_PATH] = L"";
  OPENFILENAMEW ask = {};
  ask.lStructSize = sizeof(ask);
  ask.hwndOwner = owner;
  // (\0 splits the name of the kind from its pattern, two end the list)
  ask.lpstrFilter = L"*.exe\0*.exe\0";
  ask.lpstrFile = file;
  ask.nMaxFile = MAX_PATH;
  ask.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
  if (!GetOpenFileNameW(&ask)) return std::string();
  return Utf8FromUtf16(file);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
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
  chrome_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "avet/window",
      &flutter::StandardMethodCodec::GetInstance());
  chrome_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "icon") {
      const auto* path = std::get_if<std::string>(call.arguments());
      const ProgramIcon icon =
          path ? ReadProgramIcon(*path) : ProgramIcon();
      if (icon.pixels.empty()) {
        result->Success();
        return;
      }
      flutter::EncodableMap map;
      map[flutter::EncodableValue("width")] =
          flutter::EncodableValue(icon.width);
      map[flutter::EncodableValue("height")] =
          flutter::EncodableValue(icon.height);
      map[flutter::EncodableValue("pixels")] =
          flutter::EncodableValue(icon.pixels);
      result->Success(flutter::EncodableValue(map));
      return;
    }
    if (call.method_name() == "pickProgram") {
      result->Success(flutter::EncodableValue(PickProgram(GetHandle())));
      return;
    }
    const auto* args =
        std::get_if<flutter::EncodableMap>(call.arguments());
    if (call.method_name() != "chrome" || !args) {
      result->NotImplemented();
      return;
    }
    const auto color = args->find(flutter::EncodableValue("color"));
    const auto dark = args->find(flutter::EncodableValue("dark"));
    if (color != args->end() && dark != args->end()) {
      PaintFrame(GetHandle(), color->second.LongValue(),
                 std::get<bool>(dark->second));
    }
    result->Success();
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (hidden_ || shown_) return;
    shown_ = true;
    if (!ShowAtKeptPlace(GetHandle())) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();
  AddTrayIcon(GetHandle());

  return true;
}

void FlutterWindow::Reveal() {
  HWND window = GetHandle();
  if (!shown_) {
    shown_ = true;
    if (!ShowAtKeptPlace(window)) ShowWindow(window, SW_SHOWNORMAL);
  } else {
    ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  }
  SetForegroundWindow(window);
}

void FlutterWindow::OnDestroy() {
  RemoveTrayIcon(GetHandle());
  chrome_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // (before Flutter: it would take the closing of the window for the end of the
  // program)
  // the taskbar made anew (the shell restarted): the icon is put back
  static const UINT taskbar_made = RegisterWindowMessageW(L"TaskbarCreated");
  if (message == taskbar_made) AddTrayIcon(hwnd);
  switch (message) {
    case WM_CLOSE:
      KeepPlace(hwnd);
      if (ending_) break;
      ShowWindow(hwnd, SW_HIDE);
      SayWhereItWent(hwnd);
      return 0;
    case WM_QUERYENDSESSION:
      ending_ = true;
      return TRUE;
    case WM_ENDSESSION:
      ending_ = wparam != 0;
      return 0;
    case kShowMessage:
      Reveal();
      return 0;
    case kTrayMessage:
      if (lparam == WM_LBUTTONUP || lparam == WM_LBUTTONDBLCLK) {
        Reveal();
      } else if (lparam == WM_RBUTTONUP) {
        bool open = false;
        if (TrayMenuExits(hwnd, &open)) {
          KeepPlace(hwnd);
          DestroyWindow(hwnd);
        } else if (open) {
          Reveal();
        }
      }
      return 0;
    case WM_GETMINMAXINFO: {
      // smaller than this the home screen cannot be read
      const double scale = GetDpiForWindow(hwnd) / 96.0;
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize.x = static_cast<LONG>(760 * scale);
      info->ptMinTrackSize.y = static_cast<LONG>(640 * scale);
      return 0;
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
    case WM_EXITSIZEMOVE:
      KeepPlace(hwnd);
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
