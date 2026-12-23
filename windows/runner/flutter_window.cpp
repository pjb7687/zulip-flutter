#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <mmsystem.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <optional>
#include <string>
#include <vector>

#include "app_links.h"
#include "app_name.h"
#include "desktop_settings.h"
#include "korean_ime_fix.h"
#include "resource.h"
#include "utils.h"

#include "flutter/generated_plugin_registrant.h"

#pragma comment(lib, "winmm.lib")
#pragma comment(lib, "d3d11.lib")

namespace {

// The tray icon's messages to the window.
constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kTrayOpen = 1;
constexpr UINT kTrayQuit = 2;
// Quit for an update: the window goes, the tray icon with it, and the process ends.
constexpr UINT kQuitMessage = WM_APP + 2;
// How often the graphics device is checked, and the check soon after waking.
constexpr UINT_PTR kGraphicsTimer = 1;
constexpr UINT kGraphicsCheckMs = 5000;
constexpr UINT_PTR kWakeTimer = 2;
constexpr UINT kWakeCheckMs = 1500;
// GUID_CONSOLE_DISPLAY_STATE (winnt.h), here so that no library has to define it.
constexpr GUID kDisplayState = {0x6fe69556, 0x704a, 0x47a0, {0x8f, 0x24, 0xc2, 0x8d, 0x93, 0x6f, 0xda, 0x47}};

std::wstring Wide(const std::string& text) {
  int length = ::MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, nullptr, 0);
  std::wstring wide(length > 0 ? length - 1 : 0, L'\0');
  if (length > 1) ::MultiByteToWideChar(CP_UTF8, 0, text.c_str(), -1, wide.data(), length);
  return wide;
}

// One argument as CommandLineToArgvW reads it back (quotes and the
// backslashes before them escaped).
// Rich text on the clipboard (lib/ui/rich_clipboard.dart): Windows' "HTML Format", UTF-8 with a header
// that says where the fragment is (https://learn.microsoft.com/windows/win32/dataxchg/html-clipboard-format).
UINT HtmlFormat() {
  static const UINT format = ::RegisterClipboardFormatW(L"HTML Format");
  return format;
}

std::string CfHtml(const std::string& fragment) {
  const char* header = "Version:0.9\r\nStartHTML:%010d\r\nEndHTML:%010d\r\nStartFragment:%010d\r\nEndFragment:%010d\r\n";
  const std::string prefix = "<html><body>\r\n<!--StartFragment-->";
  const std::string suffix = "<!--EndFragment-->\r\n</body></html>";
  char buffer[160];
  const int start_html = ::snprintf(buffer, sizeof buffer, header, 0, 0, 0, 0);
  const int start_fragment = start_html + static_cast<int>(prefix.size());
  const int end_fragment = start_fragment + static_cast<int>(fragment.size());
  const int end_html = end_fragment + static_cast<int>(suffix.size());
  ::snprintf(buffer, sizeof buffer, header, start_html, end_html, start_fragment, end_fragment);
  return std::string(buffer) + prefix + fragment + suffix;
}

bool PutClipboard(UINT format, const void* data, size_t size) {
  HGLOBAL memory = ::GlobalAlloc(GMEM_MOVEABLE, size);
  if (memory == nullptr) return false;
  void* target = ::GlobalLock(memory);
  if (target == nullptr) {
    ::GlobalFree(memory);
    return false;
  }
  ::memcpy(target, data, size);
  ::GlobalUnlock(memory);
  if (::SetClipboardData(format, memory) == nullptr) {
    ::GlobalFree(memory);
    return false;
  }
  return true;
}

// The text (with Windows' line ends) and its HTML, together.
bool WriteRich(HWND window, const std::string& text, const std::string& html) {
  if (!::OpenClipboard(window)) return false;
  ::EmptyClipboard();
  std::string crlf;
  for (char c : text) {
    if (c == '\n' && (crlf.empty() || crlf.back() != '\r')) crlf += '\r';
    crlf += c;
  }
  const std::wstring wide = Wide(crlf);
  bool ok = PutClipboard(CF_UNICODETEXT, wide.c_str(), (wide.size() + 1) * sizeof(wchar_t));
  const std::string cf_html = CfHtml(html);
  ok = PutClipboard(HtmlFormat(), cf_html.c_str(), cf_html.size() + 1) && ok;
  ::CloseClipboard();
  return ok;
}

// The HTML of rich text on the clipboard (its fragment), if there is any.
std::optional<std::string> ReadHtml(HWND window) {
  if (!::IsClipboardFormatAvailable(HtmlFormat()) || !::OpenClipboard(window)) return std::nullopt;
  std::optional<std::string> html;
  if (HANDLE data = ::GetClipboardData(HtmlFormat())) {
    if (const char* bytes = static_cast<const char*>(::GlobalLock(data))) {
      const std::string cf_html(bytes, ::strnlen(bytes, ::GlobalSize(data)));
      ::GlobalUnlock(data);
      auto offset = [&cf_html](const char* key) -> long {
        const size_t at = cf_html.find(key);
        return at == std::string::npos ? -1 : ::strtol(cf_html.c_str() + at + ::strlen(key), nullptr, 10);
      };
      long start = offset("StartFragment:");
      long end = offset("EndFragment:");
      if (start < 0 || end <= start || static_cast<size_t>(end) > cf_html.size()) {
        start = offset("StartHTML:");
        end = offset("EndHTML:");
      }
      if (start >= 0 && end > start && static_cast<size_t>(end) <= cf_html.size()) {
        html = cf_html.substr(start, end - start);
      }
    }
  }
  ::CloseClipboard();
  return html;
}

std::wstring QuoteArgument(const std::wstring& arg) {
  if (!arg.empty() && arg.find_first_of(L" \t\n\v\"") == std::wstring::npos) return arg;
  std::wstring out = L"\"";
  for (auto it = arg.begin();; ++it) {
    size_t backslashes = 0;
    while (it != arg.end() && *it == L'\\') {
      ++it;
      ++backslashes;
    }
    if (it == arg.end()) {
      out.append(backslashes * 2, L'\\');
      break;
    }
    out.append(*it == L'"' ? backslashes * 2 + 1 : backslashes, L'\\');
    out.push_back(*it);
  }
  out.push_back(L'"');
  return out;
}

// Starts a program that outlives the app (the updater's script) in a console
// of its own that is never shown.  A console program started with no console
// at all (DETACHED_PROCESS, as Dart's detached processes are) ends while it
// starts, PowerShell among them.  Outside any job the app is in, where the
// job allows it, so that the app's end does not take it along.
bool SpawnHidden(const std::vector<std::wstring>& args) {
  std::wstring line;
  for (const auto& arg : args) {
    if (!line.empty()) line.push_back(L' ');
    line += QuoteArgument(arg);
  }
  const DWORD flags = CREATE_NO_WINDOW | CREATE_NEW_PROCESS_GROUP | CREATE_UNICODE_ENVIRONMENT;
  for (DWORD extra : {static_cast<DWORD>(CREATE_BREAKAWAY_FROM_JOB), static_cast<DWORD>(0)}) {
    std::vector<wchar_t> command(line.begin(), line.end());
    command.push_back(L'\0');
    STARTUPINFOW startup = {sizeof(startup)};
    PROCESS_INFORMATION process = {};
    if (::CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, flags | extra, nullptr, nullptr, &startup,
                         &process)) {
      ::CloseHandle(process.hThread);
      ::CloseHandle(process.hProcess);
      return true;
    }
    if (::GetLastError() != ERROR_ACCESS_DENIED) return false;
  }
  return false;
}

const std::string* StringIn(const flutter::EncodableMap& map, const char* key) {
  auto it = map.find(flutter::EncodableValue(key));
  return it == map.end() ? nullptr : std::get_if<std::string>(&it->second);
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
  links_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "zulip/links",
      &flutter::StandardMethodCodec::GetInstance());
  window_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "zulip/window",
      &flutter::StandardMethodCodec::GetInstance());
  clipboard_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "zulip/clipboard",
      &flutter::StandardMethodCodec::GetInstance());
  clipboard_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "writeRich") {
          const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
          auto argument = [args](const char* name) -> std::string {
            if (args == nullptr) return "";
            const auto found = args->find(flutter::EncodableValue(name));
            if (found == args->end()) return "";
            const auto* value = std::get_if<std::string>(&found->second);
            return value != nullptr ? *value : "";
          };
          if (WriteRich(GetHandle(), argument("text"), argument("html"))) {
            result->Success();
          } else {
            result->Error("copy_failed");
          }
        } else if (call.method_name() == "readHtml") {
          const auto html = ReadHtml(GetHandle());
          if (html) {
            result->Success(flutter::EncodableValue(*html));
          } else {
            result->Success();
          }
        } else {
          result->NotImplemented();
        }
      });
  window_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const std::string& method = call.method_name();
        if (method == "title") {
          if (const auto* title = std::get_if<std::string>(call.arguments())) {
            ::SetWindowTextW(GetHandle(), Wide(*title).c_str());
          }
          result->Success();
        } else if (method == "sound") {
          // One of the notification sounds, the WAVE resource of its name
          // (Runner.rc: zulip_<name> in capitals; names are matched
          // without regard to case).  None if there is no such resource.
          const auto* name = std::get_if<std::string>(call.arguments());
          bool valid = name != nullptr && name->rfind("zulip_", 0) == 0 && name->size() < 64;
          if (valid) {
            for (char c : *name) {
              if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_')) valid = false;
            }
          }
          if (valid) {
            ::PlaySoundW(Wide(*name).c_str(), ::GetModuleHandleW(nullptr), SND_RESOURCE | SND_ASYNC | SND_NODEFAULT);
          }
          result->Success();
        } else if (method == "flash") {
          // The title bar and the taskbar button flash until the window
          // comes to the front (not while it is the one in use, nor from
          // the tray, where there is neither).
          HWND window = GetHandle();
          if (::IsWindowVisible(window) && ::GetForegroundWindow() != window) {
            FLASHWINFO flash = {sizeof(flash), window, FLASHW_ALL | FLASHW_TIMERNOFG, 0, 0};
            ::FlashWindowEx(&flash);
          }
          result->Success();
        } else if (method == "spawn") {
          // The program and its arguments; true once it is running.
          std::vector<std::wstring> args;
          if (const auto* list = std::get_if<flutter::EncodableList>(call.arguments())) {
            for (const auto& value : *list) {
              if (const auto* text = std::get_if<std::string>(&value)) args.push_back(Wide(*text));
            }
          }
          result->Success(flutter::EncodableValue(!args.empty() && SpawnHidden(args)));
        } else if (method == "quit") {
          // After the answer: the call returns before the window goes.
          ::PostMessageW(GetHandle(), kQuitMessage, 0, 0);
          result->Success();
        } else if (method == "show") {
          Reveal();
          result->Success();
        } else if (method == "tray") {
          // The menu's words, in the app's language.
          if (const auto* map = std::get_if<flutter::EncodableMap>(call.arguments())) {
            if (const auto* open = StringIn(*map, "open")) tray_open_ = Wide(*open);
            if (const auto* quit = StringIn(*map, "quit")) tray_quit_ = Wide(*quit);
          }
          result->Success();
        } else if (method == "settings") {
          result->Success(flutter::EncodableValue(flutter::EncodableMap{
              {flutter::EncodableValue("closeToTray"), flutter::EncodableValue(close_to_tray_)},
              {flutter::EncodableValue("startup"), flutter::EncodableValue(StartsWithWindows())},
              {flutter::EncodableValue("notifications"),
               flutter::EncodableValue(ReadSetting(APP_SETTING_NOTIFICATIONS, true))},
              {flutter::EncodableValue("notifyWhileActive"),
               flutter::EncodableValue(ReadSetting(APP_SETTING_NOTIFY_WHILE_ACTIVE, false))},
          }));
        } else if (method == "set") {
          const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
          const std::string* name = map ? StringIn(*map, "name") : nullptr;
          auto value_at = map ? map->find(flutter::EncodableValue("value")) : flutter::EncodableMap::const_iterator();
          const bool* value = map && value_at != map->end() ? std::get_if<bool>(&value_at->second) : nullptr;
          if (name == nullptr || value == nullptr) {
            result->Error("bad-arguments");
            return;
          }
          if (*name == "closeToTray") {
            close_to_tray_ = *value;
            WriteSetting(APP_SETTING_CLOSE_TO_TRAY, *value);
            if (*value) {
              AddTray();
            } else {
              RemoveTray();
              // No tray to come back from: on screen.
              Reveal();
            }
          } else if (*name == "startup") {
            SetStartsWithWindows(*value);
          } else if (*name == "notifications") {
            WriteSetting(APP_SETTING_NOTIFICATIONS, *value);
          } else if (*name == "notifyWhileActive") {
            WriteSetting(APP_SETTING_NOTIFY_WHILE_ACTIVE, *value);
          }
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
  close_to_tray_ = ReadSetting(APP_SETTING_CLOSE_TO_TRAY, true);
  taskbar_created_ = ::RegisterWindowMessageW(L"TaskbarCreated");
  if (close_to_tray_) AddTray();
  // The title changes with the organization, so another instance finds this
  // window by this mark (main.cpp).
  ::SetPropW(GetHandle(), APP_WINDOW_PROP, reinterpret_cast<HANDLE>(1));
  SetChildContent(flutter_controller_->view()->GetNativeWindow());
  // Hangul typed fast loses syllables in Flutter's text fields
  // (flutter/flutter#189491) unless put right first.
  InstallKoreanImeFix(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  CreateProbe();
  ::SetTimer(GetHandle(), kGraphicsTimer, kGraphicsCheckMs, nullptr);
  // Told when the screen comes back on (also out of Modern Standby, which
  // sends no resume message to desktop apps).
  display_notify_ = ::RegisterPowerSettingNotification(GetHandle(), &kDisplayState,
                                                       DEVICE_NOTIFY_WINDOW_HANDLE);

  return true;
}

void FlutterWindow::CreateProbe() {
  probe_.Reset();
  ::D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, nullptr, 0, D3D11_SDK_VERSION,
                      probe_.GetAddressOf(), nullptr, nullptr);
}

void FlutterWindow::CheckGraphics(bool redraw) {
  if (relaunching_) return;
  if (!lost_ && probe_ && probe_->GetDeviceRemovedReason() != S_OK) lost_ = true;
  if (lost_) {
    // Once a new device works (the graphics are back), the app starts again
    // on it; until then each check looks again.
    CreateProbe();
    if (probe_ && probe_->GetDeviceRemovedReason() == S_OK) Relaunch();
    return;
  }
  if (redraw && flutter_controller_) flutter_controller_->ForceRedraw();
}

// A new instance, then this one goes: it waits for us to end (main.cpp),
// in the tray if we were.
void FlutterWindow::Relaunch() {
  relaunching_ = true;
  wchar_t exe[MAX_PATH];
  if (::GetModuleFileNameW(nullptr, exe, MAX_PATH) == 0) {
    relaunching_ = false;
    return;
  }
  std::vector<std::wstring> args = {exe, APP_RELAUNCH_ARG, std::to_wstring(::GetCurrentProcessId())};
  if (!::IsWindowVisible(GetHandle())) args.push_back(APP_START_HIDDEN_ARG);
  if (!SpawnHidden(args)) {
    // Not this time; the next check tries again.
    relaunching_ = false;
    return;
  }
  ::PostMessageW(GetHandle(), kQuitMessage, 0, 0);
}

void FlutterWindow::OnDestroy() {
  if (display_notify_ != nullptr) ::UnregisterPowerSettingNotification(display_notify_);
  display_notify_ = nullptr;
  links_ = nullptr;
  window_ = nullptr;
  RemoveTray();
  ::RemovePropW(GetHandle(), APP_WINDOW_PROP);
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::Reveal() {
  HWND window = GetHandle();
  if (!::IsWindowVisible(window)) ::ShowWindow(window, SW_SHOW);
  if (::IsIconic(window)) ::ShowWindow(window, SW_RESTORE);
  ::SetForegroundWindow(window);
}

void FlutterWindow::AddTray() {
  if (tray_shown_) return;
  tray_ = {};
  tray_.cbSize = sizeof(tray_);
  tray_.hWnd = GetHandle();
  tray_.uID = 1;
  tray_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  tray_.uCallbackMessage = kTrayMessage;
  tray_.hIcon = static_cast<HICON>(::LoadImageW(::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON),
                                                IMAGE_ICON, ::GetSystemMetrics(SM_CXSMICON),
                                                ::GetSystemMetrics(SM_CYSMICON), 0));
  wcsncpy_s(tray_.szTip, APP_NAME_W, _TRUNCATE);
  tray_shown_ = ::Shell_NotifyIconW(NIM_ADD, &tray_) != FALSE;
}

void FlutterWindow::RemoveTray() {
  if (!tray_shown_) return;
  ::Shell_NotifyIconW(NIM_DELETE, &tray_);
  if (tray_.hIcon != nullptr) ::DestroyIcon(tray_.hIcon);
  tray_.hIcon = nullptr;
  tray_shown_ = false;
}

void FlutterWindow::ShowTrayMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) return;
  ::AppendMenuW(menu, MF_STRING, kTrayOpen, tray_open_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kTrayQuit, tray_quit_.c_str());
  ::SetMenuDefaultItem(menu, kTrayOpen, FALSE);
  POINT at;
  ::GetCursorPos(&at);
  // So the menu closes when clicked away from.
  ::SetForegroundWindow(GetHandle());
  UINT picked = ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY, at.x, at.y, 0,
                                 GetHandle(), nullptr);
  ::PostMessageW(GetHandle(), WM_NULL, 0, 0);
  ::DestroyMenu(menu);
  if (picked == kTrayOpen) {
    Reveal();
  } else if (picked == kTrayQuit) {
    ::DestroyWindow(GetHandle());
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Before Flutter sees it: closing hides the window, while the tray icon
  // keeps the app (and its notifications) running.
  if (message == WM_CLOSE && close_to_tray_ && tray_shown_) {
    ::ShowWindow(hwnd, SW_HIDE);
    return 0;
  }
  if (message == kQuitMessage) {
    ::DestroyWindow(hwnd);
    return 0;
  }
  if (message == kTrayMessage) {
    switch (LOWORD(lparam)) {
      case WM_LBUTTONUP:
      case WM_LBUTTONDBLCLK:
        Reveal();
        break;
      case WM_RBUTTONUP:
      case WM_CONTEXTMENU:
        ShowTrayMenu();
        break;
    }
    return 0;
  }
  // Explorer restarted: the tray is new, and the icon goes back in it.
  if (taskbar_created_ != 0 && message == taskbar_created_ && close_to_tray_) {
    tray_shown_ = false;
    AddTray();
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
    case WM_COPYDATA: {
      auto data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (data != nullptr && data->dwData == APP_LINK_COPYDATA && links_ && data->cbData >= sizeof(wchar_t)) {
        std::wstring link(static_cast<const wchar_t*>(data->lpData),
                          wcsnlen(static_cast<const wchar_t*>(data->lpData), data->cbData / sizeof(wchar_t)));
        links_->InvokeMethod("link", std::make_unique<flutter::EncodableValue>(Utf8FromUtf16(link.c_str())));
        return TRUE;
      }
      break;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_TIMER:
      if (wparam == kGraphicsTimer || wparam == kWakeTimer) {
        if (wparam == kWakeTimer) ::KillTimer(hwnd, kWakeTimer);
        CheckGraphics(wparam == kWakeTimer);
        return 0;
      }
      break;
    case WM_POWERBROADCAST: {
      bool woke = wparam == PBT_APMRESUMEAUTOMATIC || wparam == PBT_APMRESUMESUSPEND;
      if (wparam == PBT_POWERSETTINGCHANGE) {
        auto setting = reinterpret_cast<const POWERBROADCAST_SETTING*>(lparam);
        woke = setting != nullptr && setting->PowerSetting == kDisplayState &&
               setting->DataLength >= sizeof(DWORD) && *reinterpret_cast<const DWORD*>(setting->Data) == 1;
      }
      // Once the graphics settle after waking: checked, and drawn again.
      if (woke) ::SetTimer(hwnd, kWakeTimer, kWakeCheckMs, nullptr);
      break;
    }
    case WM_DISPLAYCHANGE:
      ::SetTimer(hwnd, kWakeTimer, kWakeCheckMs, nullptr);
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
