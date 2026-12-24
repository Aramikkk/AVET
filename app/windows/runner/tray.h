#ifndef RUNNER_TRAY_H_
#define RUNNER_TRAY_H_

#include <windows.h>

#include <string>
#include <vector>

// AVET's icon by the clock: closing the window leaves the program (and the VPN)
// there, and "exit" is in its menu.

// what the icon tells its window of
constexpr UINT kTrayMessage = WM_APP + 1;
// a second start of the program asks the first one to show itself
constexpr UINT kShowMessage = WM_APP + 2;

struct TrayCountry {
  std::wstring tag;
  std::wstring label;
};

struct TrayState {
  bool running = false;
  std::wstring server;
  std::wstring ping;
  std::wstring active_tag;
  std::vector<TrayCountry> countries;
};

enum class TrayChoice { kNone, kOpen, kExit, kToggle, kBest, kCountry };

struct TrayResult {
  TrayChoice choice = TrayChoice::kNone;
  std::wstring tag;
};

void AddTrayIcon(HWND window);
void RemoveTrayIcon(HWND window);
void UpdateTrayTooltip(HWND window, const TrayState& state);

// Said once: where the program has gone when its window was closed.
void SayWhereItWent(HWND window);

// The icon's menu at the pointer with live status, toggle, best server, and countries.
TrayResult ShowTrayMenu(HWND window, const TrayState& state);

#endif  // RUNNER_TRAY_H_
