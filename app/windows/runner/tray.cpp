#include "tray.h"

#include <shellapi.h>
#include <strsafe.h>

#include "resource.h"

namespace {

constexpr wchar_t kKey[] = L"Software\\AVET";
constexpr wchar_t kTold[] = L"TrayTold";

NOTIFYICONDATAW Data(HWND window) {
  NOTIFYICONDATAW data = {};
  data.cbSize = sizeof(data);
  data.hWnd = window;
  data.uID = 1;
  return data;
}

}  // namespace

void AddTrayIcon(HWND window) {
  NOTIFYICONDATAW data = Data(window);
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  data.uCallbackMessage = kTrayMessage;
  data.hIcon = static_cast<HICON>(LoadImageW(
      GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR | LR_SHARED));
  StringCchCopyW(data.szTip, ARRAYSIZE(data.szTip), L"AVET");
  Shell_NotifyIconW(NIM_ADD, &data);
}

void RemoveTrayIcon(HWND window) {
  NOTIFYICONDATAW data = Data(window);
  Shell_NotifyIconW(NIM_DELETE, &data);
}

void UpdateTrayTooltip(HWND window, const TrayState& state) {
  NOTIFYICONDATAW data = Data(window);
  data.uFlags = NIF_TIP;
  std::wstring tip = L"AVET";
  if (state.running) {
    if (!state.server.empty()) {
      tip += L" · " + state.server;
    } else {
      tip += L" · Включён";
    }
    if (!state.ping.empty()) {
      tip += L" · " + state.ping;
    }
  } else {
    tip += L" · Выключен";
  }
  StringCchCopyW(data.szTip, ARRAYSIZE(data.szTip), tip.c_str());
  Shell_NotifyIconW(NIM_MODIFY, &data);
}

void SayWhereItWent(HWND window) {
  DWORD told = 0;
  DWORD size = sizeof(told);
  if (RegGetValueW(HKEY_CURRENT_USER, kKey, kTold, RRF_RT_REG_DWORD, nullptr,
                   &told, &size) == ERROR_SUCCESS &&
      told != 0) {
    return;
  }
  NOTIFYICONDATAW data = Data(window);
  data.uFlags = NIF_INFO;
  data.dwInfoFlags = NIIF_INFO;
  StringCchCopyW(data.szInfoTitle, ARRAYSIZE(data.szInfoTitle), L"AVET");
  // "AVET is by the clock. Exit: the right button on the icon."
  StringCchCopyW(
      data.szInfo, ARRAYSIZE(data.szInfo),
      L"AVET работает "
      L"здесь, у часов. "
      L"Выход: правая "
      L"кнопка по "
      L"значку.");
  Shell_NotifyIconW(NIM_MODIFY, &data);
  told = 1;
  RegSetKeyValueW(HKEY_CURRENT_USER, kKey, kTold, REG_DWORD, &told,
                  sizeof(told));
}

TrayResult ShowTrayMenu(HWND window, const TrayState& state) {
  HMENU menu = CreatePopupMenu();

  std::wstring status;
  if (state.running) {
    status = L"● " + (state.server.empty() ? L"VPN включён" : state.server);
    if (!state.ping.empty()) {
      status += L" (" + state.ping + L")";
    }
  } else {
    status = L"○ VPN выключен";
  }
  AppendMenuW(menu, MF_STRING | MF_GRAYED, 0, status.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);

  AppendMenuW(menu, MF_STRING, 10,
              state.running ? L"Выключить VPN" : L"Включить VPN");
  if (state.running) {
    AppendMenuW(menu, MF_STRING, 11, L"Быстрый сервер");
    if (!state.countries.empty()) {
      HMENU sub = CreatePopupMenu();
      const size_t limit =
          state.countries.size() > 10 ? 10 : state.countries.size();
      for (size_t i = 0; i < limit; ++i) {
        const auto& c = state.countries[i];
        UINT flags = MF_STRING;
        if (!state.active_tag.empty() && c.tag == state.active_tag) {
          flags |= MF_CHECKED;
        }
        AppendMenuW(sub, flags, static_cast<UINT_PTR>(100 + i), c.label.c_str());
      }
      AppendMenuW(menu, MF_POPUP, reinterpret_cast<UINT_PTR>(sub), L"Страны");
    }
  }

  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  // "Open AVET"
  AppendMenuW(menu, MF_STRING, 1, L"Открыть AVET");
  // "Exit (the VPN goes off)"
  AppendMenuW(menu, MF_STRING, 2, L"Выход (VPN выключится)");
  SetMenuDefaultItem(menu, 1, FALSE);

  POINT at;
  GetCursorPos(&at);
  // (without this the menu would not close at a press elsewhere)
  SetForegroundWindow(window);
  const int chosen = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, at.x, at.y, 0,
      window, nullptr);
  DestroyMenu(menu);

  TrayResult out;
  if (chosen == 1) {
    out.choice = TrayChoice::kOpen;
  } else if (chosen == 2) {
    out.choice = TrayChoice::kExit;
  } else if (chosen == 10) {
    out.choice = TrayChoice::kToggle;
  } else if (chosen == 11) {
    out.choice = TrayChoice::kBest;
  } else if (chosen >= 100 && chosen < 110) {
    const size_t idx = static_cast<size_t>(chosen - 100);
    if (idx < state.countries.size()) {
      out.choice = TrayChoice::kCountry;
      out.tag = state.countries[idx].tag;
    }
  }
  return out;
}
