#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <windows.h>
#include <shellapi.h>
#include <d3d11.h>
#include <wrl/client.h>

#include <memory>
#include <string>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

  // Not shown at first: started with Windows, it waits in the tray.
  void SetStartHidden(bool hidden) { start_hidden_ = hidden; }

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // The app's links another instance hands over (app_links.h), to Dart.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> links_;

  // The window and its tray icon, from Dart (lib/desktop/desktop_window.dart).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_;

  // Rich text on the clipboard, from Dart (lib/ui/rich_clipboard.dart).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> clipboard_;

  // Shows the window again, from the tray or minimized, in front.
  void Reveal();
  void AddTray();
  void RemoveTray();
  void ShowTrayMenu();

  // The graphics device Flutter draws with can be lost (Modern Standby on
  // some GPUs, a driver update, a dock): Flutter's view then stays blank
  // for good (flutter/flutter#198615).  A device of our own on the same
  // adapter shows it, and the app starts again; else it is only redrawn.
  void CreateProbe();
  void CheckGraphics(bool redraw);
  void Relaunch();
  Microsoft::WRL::ComPtr<ID3D11Device> probe_;
  HPOWERNOTIFY display_notify_ = nullptr;
  bool lost_ = false;
  bool relaunching_ = false;

  bool start_hidden_ = false;
  // Closing the window hides it while the tray icon stays; the app quits
  // from the tray's menu.
  bool close_to_tray_ = true;
  bool tray_shown_ = false;
  NOTIFYICONDATAW tray_ = {};
  UINT taskbar_created_ = 0;
  std::wstring tray_open_ = L"Open";
  std::wstring tray_quit_ = L"Quit";
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
