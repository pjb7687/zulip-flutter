#include <flutter/dart_project.h>
#include <flutter_windows.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <shellapi.h>

#include <algorithm>
#include <string>

#include "app_links.h"
#include "app_name.h"
#include "desktop_settings.h"
#include "flutter_window.h"
#include "utils.h"

// The app's link on the command line (APP_ID "://..."), if Windows started it
// for one.
static std::wstring LinkArgument() {
  int count = 0;
  wchar_t** args = ::CommandLineToArgvW(::GetCommandLineW(), &count);
  std::wstring prefix = APP_ID_W L":";
  std::wstring link;
  for (int i = 1; args != nullptr && i < count; i++) {
    if (_wcsnicmp(args[i], prefix.c_str(), prefix.size()) == 0) {
      link = args[i];
      break;
    }
  }
  ::LocalFree(args);
  return link;
}

// Whether Windows started the app with itself (see desktop_settings.h).
static bool StartedHidden() {
  int count = 0;
  wchar_t** args = ::CommandLineToArgvW(::GetCommandLineW(), &count);
  bool hidden = false;
  for (int i = 1; args != nullptr && i < count; i++) {
    if (wcscmp(args[i], APP_START_HIDDEN_ARG) == 0) hidden = true;
  }
  ::LocalFree(args);
  return hidden;
}

// Started again by the app itself: waits (a while at most) for the old
// process to end, so that this one is the single instance.
static void WaitForRelaunch() {
  int count = 0;
  wchar_t** args = ::CommandLineToArgvW(::GetCommandLineW(), &count);
  for (int i = 1; args != nullptr && i + 1 < count; i++) {
    if (wcscmp(args[i], APP_RELAUNCH_ARG) == 0) {
      DWORD pid = static_cast<DWORD>(wcstoul(args[i + 1], nullptr, 10));
      HANDLE old = pid == 0 ? nullptr : ::OpenProcess(SYNCHRONIZE, FALSE, pid);
      if (old != nullptr) {
        ::WaitForSingleObject(old, 15000);
        ::CloseHandle(old);
      }
      break;
    }
  }
  ::LocalFree(args);
}

// Has Windows open the app's links with this executable, for this user (no
// administrator needed); again on every start, so it follows the app if moved.
static void RegisterLinks() {
  wchar_t exe[MAX_PATH];
  if (::GetModuleFileNameW(nullptr, exe, MAX_PATH) == 0) return;
  std::wstring key = L"Software\\Classes\\" APP_ID_W;
  auto set = [&](const std::wstring& subkey, const wchar_t* name, const std::wstring& value) {
    ::RegSetKeyValueW(HKEY_CURRENT_USER, (key + subkey).c_str(), name, REG_SZ, value.c_str(),
                      static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t)));
  };
  set(L"", nullptr, L"URL:" APP_NAME_W);
  set(L"", L"URL Protocol", L"");
  set(L"\\DefaultIcon", nullptr, std::wstring(exe) + L",0");
  set(L"\\shell\\open\\command", nullptr, L"\"" + std::wstring(exe) + L"\" \"%1\"");
}

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One window at a time: opening the app again brings it to the front, and
  // a link it was opened for goes to that window.
  std::wstring link = LinkArgument();
  WaitForRelaunch();
  ::CreateMutexW(nullptr, TRUE, APP_ID_W L".single-instance");
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND other = nullptr;
    while ((other = ::FindWindowExW(nullptr, other, L"FLUTTER_RUNNER_WIN32_WINDOW", nullptr)) != nullptr &&
           ::GetPropW(other, APP_WINDOW_PROP) == nullptr) {
    }
    if (other != nullptr) {
      if (!link.empty()) {
        COPYDATASTRUCT data = {APP_LINK_COPYDATA, static_cast<DWORD>((link.size() + 1) * sizeof(wchar_t)),
                               const_cast<wchar_t*>(link.c_str())};
        ::SendMessageW(other, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data));
      }
      // Shown again from the tray, too.
      if (!::IsWindowVisible(other)) ::ShowWindow(other, SW_SHOW);
      if (::IsIconic(other)) ::ShowWindow(other, SW_RESTORE);
      ::SetForegroundWindow(other);
    }
    return EXIT_SUCCESS;
  }
  RegisterLinks();
  // Starting with Windows is on at first; after that, as the user leaves it.
  if (!ReadSetting(APP_SETTING_STARTUP_DEFAULTED, false)) {
    SetStartsWithWindows(true);
    WriteSetting(APP_SETTING_STARTUP_DEFAULTED, true);
  } else if (StartsWithWindows()) {
    SetStartsWithWindows(true);
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // Started with Windows, it waits in the tray, if it closes to the tray.
  window.SetStartHidden(StartedHidden() && ReadSetting(APP_SETTING_CLOSE_TO_TRAY, true));
  // In the middle of the main screen's work area: at most 1320 by 900, and
  // at least as wide as the app's wide layout (see win32_window.cpp).
  RECT work;
  ::SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
  HMONITOR monitor = ::MonitorFromPoint({work.left, work.top}, MONITOR_DEFAULTTOPRIMARY);
  double scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
  int work_width = static_cast<int>((work.right - work.left) / scale);
  int work_height = static_cast<int>((work.bottom - work.top) / scale);
  int width = (std::max)(760, (std::min)(1320, work_width - 80));
  int height = (std::min)(900, work_height - 60);
  Win32Window::Point origin(static_cast<int>(work.left / scale) + (work_width - width) / 2,
                            static_cast<int>(work.top / scale) + (work_height - height) / 2);
  Win32Window::Size size(width, height);
  if (!window.Create(APP_NAME_W, origin, size)) {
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
