#pragma once

#include <windows.h>

#include <string>

#include "app_name.h"

// The desktop app's own settings (the More tab's desktop section), kept in
// the registry so the runner knows them before Dart starts.
#define APP_SETTINGS_KEY L"Software\\Zulip\\" APP_ID_W
#define APP_SETTING_CLOSE_TO_TRAY L"CloseToTray"
#define APP_SETTING_NOTIFICATIONS L"Notifications"
#define APP_SETTING_NOTIFY_WHILE_ACTIVE L"NotifyWhileActive"
// Set once starting with Windows has been turned on by default (on the
// first run), so turning it off stays off.
#define APP_SETTING_STARTUP_DEFAULTED L"StartupDefaulted"

// Started with Windows, the app waits in the tray (if it has one).
#define APP_RUN_KEY L"Software\\Microsoft\\Windows\\CurrentVersion\\Run"
#define APP_START_HIDDEN_ARG L"--tray"

// Started again by itself (flutter_window.cpp, after the graphics device was
// lost): waits for the process of the ID after it to end first.
#define APP_RELAUNCH_ARG L"--relaunch-after"

inline bool ReadSetting(const wchar_t* name, bool fallback) {
  DWORD value = 0;
  DWORD size = sizeof(value);
  if (::RegGetValueW(HKEY_CURRENT_USER, APP_SETTINGS_KEY, name, RRF_RT_REG_DWORD, nullptr, &value, &size) !=
      ERROR_SUCCESS) {
    return fallback;
  }
  return value != 0;
}

inline void WriteSetting(const wchar_t* name, bool on) {
  DWORD value = on ? 1 : 0;
  ::RegSetKeyValueW(HKEY_CURRENT_USER, APP_SETTINGS_KEY, name, REG_DWORD, &value, sizeof(value));
}

inline bool StartsWithWindows() {
  return ::RegGetValueW(HKEY_CURRENT_USER, APP_RUN_KEY, APP_NAME_W, RRF_RT_REG_SZ, nullptr, nullptr, nullptr) ==
         ERROR_SUCCESS;
}

// On, with this executable (so it follows the app if moved); or off.
inline void SetStartsWithWindows(bool on) {
  if (!on) {
    ::RegDeleteKeyValueW(HKEY_CURRENT_USER, APP_RUN_KEY, APP_NAME_W);
    return;
  }
  wchar_t exe[MAX_PATH];
  DWORD length = ::GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) return;
  std::wstring command = L"\"" + std::wstring(exe, length) + L"\" " APP_START_HIDDEN_ARG;
  ::RegSetKeyValueW(HKEY_CURRENT_USER, APP_RUN_KEY, APP_NAME_W, REG_SZ, command.c_str(),
                    static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
}
