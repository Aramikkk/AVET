#include "flutter_window.h"

#include <commdlg.h>
#include <dwmapi.h>
#include <shellapi.h>

#include <algorithm>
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
  SetWindowPos(window, nullptr, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE |
                   SWP_FRAMECHANGED);
}

// Where the window was left and how large, kept for the next start.
constexpr wchar_t kKey[] = L"Software\\AVET";
constexpr wchar_t kPlace[] = L"WindowV2";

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
  HMONITOR monitor =
      MonitorFromRect(&place.rcNormalPosition, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi = {};
  mi.cbSize = sizeof(mi);
  if (GetMonitorInfoW(monitor, &mi)) {
    // Allow invisible Win10/11 resize borders (~7-12px) on snapped windows and multi-monitor edges;
    // only clamp or recenter when the window exceeds the monitor or its titlebar is genuinely off-screen.
    constexpr LONG kFrameSlack = 16;
    const LONG workW = mi.rcWork.right - mi.rcWork.left;
    const LONG workH = mi.rcWork.bottom - mi.rcWork.top;
    LONG w = place.rcNormalPosition.right - place.rcNormalPosition.left;
    LONG h = place.rcNormalPosition.bottom - place.rcNormalPosition.top;
    if (w > workW + kFrameSlack * 2) w = std::max<LONG>(400, workW - 16);
    if (h > workH + kFrameSlack * 2) h = std::max<LONG>(400, workH - 16);
    if (place.rcNormalPosition.left + w < mi.rcWork.left + 80 ||
        place.rcNormalPosition.left > mi.rcWork.right - 80) {
      place.rcNormalPosition.left =
          mi.rcWork.left + std::max<LONG>(0, (workW - w) / 2);
    }
    if (place.rcNormalPosition.top < mi.rcWork.top - kFrameSlack ||
        place.rcNormalPosition.top > mi.rcWork.bottom - 60) {
      place.rcNormalPosition.top =
          mi.rcWork.top + std::max<LONG>(0, (workH - h) / 2);
    }
    place.rcNormalPosition.right = place.rcNormalPosition.left + w;
    place.rcNormalPosition.bottom = place.rcNormalPosition.top + h;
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

std::string PickBackupFile(HWND owner) {
  wchar_t file[MAX_PATH] = L"";
  OPENFILENAMEW ask = {};
  ask.lStructSize = sizeof(ask);
  ask.hwndOwner = owner;
  ask.lpstrFilter =
      L"AVET Backup (*.avet;*.json)\0*.avet;*.json\0All Files (*.*)\0*.*\0";
  ask.lpstrFile = file;
  ask.nMaxFile = MAX_PATH;
  ask.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
  if (!GetOpenFileNameW(&ask)) return std::string();
  return Utf8FromUtf16(file);
}

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int len =
      MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                          nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring out(len, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      out.data(), len);
  return out;
}

std::string MapString(const flutter::EncodableMap& map, const char* key) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return std::string();
  const auto* s = std::get_if<std::string>(&it->second);
  return s ? *s : std::string();
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }
  // Allow non-elevated shortcut launches to wake our elevated tray window across UIPI.
  ::ChangeWindowMessageFilterEx(GetHandle(), kShowMessage, MSGFLT_ALLOW,
                                nullptr);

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
    if (call.method_name() == "pickBackupFile") {
      result->Success(flutter::EncodableValue(PickBackupFile(GetHandle())));
      return;
    }
    if (call.method_name() == "runInstaller") {
      const auto* rargs =
          std::get_if<flutter::EncodableMap>(call.arguments());
      const std::string path_utf8 = rargs ? MapString(*rargs, "path") : "";
      const std::string params_utf8 = rargs ? MapString(*rargs, "args") : "";
      if (path_utf8.empty()) {
        result->Success(flutter::EncodableValue(std::string("error:empty")));
        return;
      }
      const std::wstring path_w = Utf16FromUtf8(path_utf8);
      const std::wstring args_w = Utf16FromUtf8(params_utf8);
      // Break the installer out of our KILL_ON_JOB_CLOSE Job Object so it survives when AVET exits 600ms later.
      std::wstring cmd_line = L"\"" + path_w + L"\"";
      if (!args_w.empty()) {
        cmd_line += L" " + args_w;
      }
      STARTUPINFOW si = {};
      si.cb = sizeof(si);
      PROCESS_INFORMATION pi = {};
      if (::CreateProcessW(path_w.c_str(), cmd_line.data(), nullptr, nullptr,
                           FALSE, CREATE_BREAKAWAY_FROM_JOB, nullptr, nullptr,
                           &si, &pi)) {
        ::CloseHandle(pi.hThread);
        ::CloseHandle(pi.hProcess);
        result->Success(flutter::EncodableValue(std::string("ok")));
        return;
      }
      SHELLEXECUTEINFOW sei = {};
      sei.cbSize = sizeof(sei);
      sei.hwnd = GetHandle();
      sei.lpVerb = L"runas";
      sei.lpFile = path_w.c_str();
      sei.lpParameters = args_w.empty() ? nullptr : args_w.c_str();
      sei.nShow = SW_SHOWNORMAL;
      sei.fMask = SEE_MASK_NOASYNC;
      if (ShellExecuteExW(&sei)) {
        result->Success(flutter::EncodableValue(std::string("ok")));
      } else {
        const DWORD err = GetLastError();
        result->Success(
            flutter::EncodableValue("error:" + std::to_string(err)));
      }
      return;
    }
    if (call.method_name() == "trayState") {
      const auto* targs =
          std::get_if<flutter::EncodableMap>(call.arguments());
      if (targs) {
        TrayState next;
        const auto run_it = targs->find(flutter::EncodableValue("running"));
        if (run_it != targs->end()) {
          if (const auto* b = std::get_if<bool>(&run_it->second)) {
            next.running = *b;
          }
        }
        next.server = Utf16FromUtf8(MapString(*targs, "server"));
        next.ping = Utf16FromUtf8(MapString(*targs, "ping"));
        next.active_tag = Utf16FromUtf8(MapString(*targs, "activeTag"));
        const auto c_it = targs->find(flutter::EncodableValue("countries"));
        if (c_it != targs->end()) {
          if (const auto* list =
                  std::get_if<flutter::EncodableList>(&c_it->second)) {
            for (const auto& item : *list) {
              const auto* cm = std::get_if<flutter::EncodableMap>(&item);
              if (!cm) continue;
              TrayCountry tc;
              tc.tag = Utf16FromUtf8(MapString(*cm, "tag"));
              tc.label = Utf16FromUtf8(MapString(*cm, "label"));
              if (!tc.tag.empty() && !tc.label.empty()) {
                next.countries.push_back(std::move(tc));
              }
            }
          }
        }
        tray_state_ = std::move(next);
        UpdateTrayTooltip(GetHandle(), tray_state_);
      }
      result->Success();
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
      frame_color_ = color->second.LongValue();
      frame_dark_ = std::get<bool>(dark->second);
      ApplyFrameColor();
    }
    result->Success();
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (hidden_ || shown_) return;
    shown_ = true;
    if (!ShowAtKeptPlace(GetHandle())) this->Show();
    ApplyFrameColor();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();
  AddTrayIcon(GetHandle());

  return true;
}

void FlutterWindow::ApplyFrameColor() {
  if (frame_color_.has_value() && GetHandle()) {
    PaintFrame(GetHandle(), *frame_color_, frame_dark_);
  }
}

void FlutterWindow::Reveal() {
  HWND window = GetHandle();
  if (!shown_) {
    shown_ = true;
    if (!ShowAtKeptPlace(window)) ShowWindow(window, SW_SHOWNORMAL);
  } else {
    ShowWindow(window, IsIconic(window) ? SW_RESTORE : SW_SHOW);
  }
  ApplyFrameColor();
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
  if (message == taskbar_made) {
    AddTrayIcon(hwnd);
    UpdateTrayTooltip(hwnd, tray_state_);
  }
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
        const TrayState menu_state = tray_state_;
        const TrayResult chosen = ShowTrayMenu(hwnd, menu_state);
        if (chosen.choice == TrayChoice::kExit) {
          KeepPlace(hwnd);
          DestroyWindow(hwnd);
        } else if (chosen.choice == TrayChoice::kOpen) {
          Reveal();
        } else if (chrome_ && chosen.choice != TrayChoice::kNone) {
          flutter::EncodableMap map;
          if (chosen.choice == TrayChoice::kToggle) {
            map[flutter::EncodableValue("action")] =
                flutter::EncodableValue("toggle");
          } else if (chosen.choice == TrayChoice::kBest) {
            map[flutter::EncodableValue("action")] =
                flutter::EncodableValue("best");
          } else if (chosen.choice == TrayChoice::kCountry) {
            map[flutter::EncodableValue("action")] =
                flutter::EncodableValue("country");
            map[flutter::EncodableValue("tag")] =
                flutter::EncodableValue(Utf8FromUtf16(chosen.tag.c_str()));
          }
          chrome_->InvokeMethod(
              "trayAction",
              std::make_unique<flutter::EncodableValue>(std::move(map)));
        }
      }
      return 0;
    case WM_DWMCOLORIZATIONCOLORCHANGED:
      if (frame_color_.has_value()) {
        ApplyFrameColor();
        return 0;
      }
      break;
    case WM_SHOWWINDOW:
      if (wparam != FALSE && frame_color_.has_value()) {
        ApplyFrameColor();
      }
      break;
    case WM_GETMINMAXINFO: {
      // allow shrinking down to a compact phone-sized panel or expanding to panoramic desktop
      const double scale = GetDpiForWindow(hwnd) / 96.0;
      auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize.x = static_cast<LONG>(400 * scale);
      info->ptMinTrackSize.y = static_cast<LONG>(580 * scale);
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
