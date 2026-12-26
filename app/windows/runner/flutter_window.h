#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "tray.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

  // Started with Windows: the window is not shown, the icon by the clock is.
  void StartHidden() { hidden_ = true; }

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The window brought to the front (from the icon by the clock).
  void Reveal();

  // Re-applies the custom DWM title bar and frame colours if already set.
  void ApplyFrameColor();

  bool hidden_ = false;
  // The window was shown at least once (so that it has its place).
  bool shown_ = false;
  // The system is ending the session (or an installer asks): closing closes.
  bool ending_ = false;
  std::optional<int64_t> frame_color_;
  bool frame_dark_ = false;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // The app tells its colour here, for the title bar and the frame.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> chrome_;

  TrayState tray_state_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
