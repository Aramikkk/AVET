#ifndef RUNNER_TRAY_H_
#define RUNNER_TRAY_H_

#include <windows.h>

// AVET's icon by the clock: closing the window leaves the program (and the VPN)
// there, and "exit" is in its menu.

// what the icon tells its window of
constexpr UINT kTrayMessage = WM_APP + 1;
// a second start of the program asks the first one to show itself
constexpr UINT kShowMessage = WM_APP + 2;

void AddTrayIcon(HWND window);
void RemoveTrayIcon(HWND window);

// Said once: where the program has gone when its window was closed.
void SayWhereItWent(HWND window);

// The icon's menu at the pointer: true when "exit" was chosen, |open| set when
// "open" was.
bool TrayMenuExits(HWND window, bool* open);

#endif  // RUNNER_TRAY_H_
