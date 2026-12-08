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
      LR_DEFAULTCOLOR));
  StringCchCopyW(data.szTip, ARRAYSIZE(data.szTip), L"AVET");
  Shell_NotifyIconW(NIM_ADD, &data);
}

void RemoveTrayIcon(HWND window) {
  NOTIFYICONDATAW data = Data(window);
  Shell_NotifyIconW(NIM_DELETE, &data);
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

bool TrayMenuExits(HWND window, bool* open) {
  HMENU menu = CreatePopupMenu();
  // "Open AVET"
  AppendMenuW(menu, MF_STRING, 1,
              L"Открыть AVET");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  // "Exit (the VPN goes off)"
  AppendMenuW(menu, MF_STRING, 2,
              L"Выход (VPN "
              L"выключится)");
  SetMenuDefaultItem(menu, 1, FALSE);
  POINT at;
  GetCursorPos(&at);
  // (without this the menu would not close at a press elsewhere)
  SetForegroundWindow(window);
  const int chosen = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, at.x, at.y, 0,
      window, nullptr);
  DestroyMenu(menu);
  *open = chosen == 1;
  return chosen == 2;
}
