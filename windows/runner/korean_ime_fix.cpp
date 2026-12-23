// A workaround for flutter/flutter#189491: typed fast, the Microsoft Korean
// IME can begin the next syllable's composition before it has finished the
// previous one, so the Flutter view gets
//
//   WM_IME_STARTCOMPOSITION, WM_IME_COMPOSITION (the new syllable),
//   WM_IME_COMPOSITION (GCS_RESULTSTR, the previous syllable),
//   WM_IME_ENDCOMPOSITION (the previous composition's)
//
// in place of the result, end, start and composition. By the time the result
// comes the IME holds the new syllable, so the result string reads empty and
// only wParam has the finished syllable; and the late end ends the new
// composition in the engine, which then ignores the rest of it. Both lose
// syllables (typing "dong hae mul gwa" in Hangul gives "dong gwa").
//
// This puts it right before the engine sees it, for each composition begun
// while another is open: its result reads as wParam's syllable when it reads
// empty (the engine's ImmGetCompositionStringW is redirected for that one
// call), the composing text the result replaced is shown again, and its end
// does not reach the engine, whose composition goes on.

#include "korean_ime_fix.h"

#include <commctrl.h>
#include <imm.h>

#include <cstring>
#include <string>

#pragma comment(lib, "comctl32.lib")
#pragma comment(lib, "imm32.lib")

void (*g_korean_ime_fix_log)(const char* what) = nullptr;

namespace {

using GetCompositionStringFn = LONG(WINAPI*)(HIMC, DWORD, LPVOID, DWORD);
GetCompositionStringFn g_get_composition_string = nullptr;

// The result the engine reads while a result message is handed to it.
bool g_result_override_active = false;
std::wstring g_result_override;

// IME compositions begun and not yet ended, and of those begun while another
// was open, the ones whose result and whose end have not come yet.
int g_open = 0;
int g_pending_results = 0;
int g_pending_ends = 0;

void Log(const char* what) {
  if (g_korean_ime_fix_log != nullptr) g_korean_ime_fix_log(what);
}

LONG WINAPI GetCompositionString(HIMC context, DWORD index, LPVOID buffer, DWORD length) {
  if (g_result_override_active && index == GCS_RESULTSTR) {
    LONG bytes = static_cast<LONG>(g_result_override.size() * sizeof(wchar_t));
    if (buffer != nullptr && length >= static_cast<DWORD>(bytes)) {
      std::memcpy(buffer, g_result_override.data(), bytes);
    }
    return bytes;
  }
  return g_get_composition_string(context, index, buffer, length);
}

// Points |module|'s import of |function| from |dll| at |hook|.
bool RedirectImport(HMODULE module, const char* dll, const char* function, void* hook, void** original) {
  auto* base = reinterpret_cast<BYTE*>(module);
  auto* dos = reinterpret_cast<IMAGE_DOS_HEADER*>(base);
  auto* nt = reinterpret_cast<IMAGE_NT_HEADERS*>(base + dos->e_lfanew);
  const IMAGE_DATA_DIRECTORY& imports = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
  if (imports.VirtualAddress == 0) return false;
  for (auto* entry = reinterpret_cast<IMAGE_IMPORT_DESCRIPTOR*>(base + imports.VirtualAddress); entry->Name != 0;
       entry++) {
    if (_stricmp(reinterpret_cast<const char*>(base + entry->Name), dll) != 0) continue;
    auto* slot = reinterpret_cast<IMAGE_THUNK_DATA*>(base + entry->FirstThunk);
    auto* name = reinterpret_cast<IMAGE_THUNK_DATA*>(
        base + (entry->OriginalFirstThunk != 0 ? entry->OriginalFirstThunk : entry->FirstThunk));
    for (; name->u1.AddressOfData != 0; name++, slot++) {
      if (IMAGE_SNAP_BY_ORDINAL(name->u1.Ordinal)) continue;
      auto* by_name = reinterpret_cast<IMAGE_IMPORT_BY_NAME*>(base + name->u1.AddressOfData);
      if (std::strcmp(reinterpret_cast<const char*>(by_name->Name), function) != 0) continue;
      DWORD protection = 0;
      if (!::VirtualProtect(&slot->u1.Function, sizeof(slot->u1.Function), PAGE_READWRITE, &protection)) {
        return false;
      }
      *original = reinterpret_cast<void*>(slot->u1.Function);
      slot->u1.Function = reinterpret_cast<ULONG_PTR>(hook);
      ::VirtualProtect(&slot->u1.Function, sizeof(slot->u1.Function), protection, &protection);
      return true;
    }
  }
  return false;
}

std::wstring ImeString(HWND window, DWORD index) {
  std::wstring text;
  HIMC context = ::ImmGetContext(window);
  if (context == nullptr) return text;
  LONG bytes = ::ImmGetCompositionStringW(context, index, nullptr, 0);
  if (bytes > 0) {
    text.resize(bytes / sizeof(wchar_t));
    ::ImmGetCompositionStringW(context, index, text.data(), bytes);
  }
  ::ImmReleaseContext(window, context);
  return text;
}

void Reset() {
  g_open = 0;
  g_pending_results = 0;
  g_pending_ends = 0;
}

LRESULT CALLBACK ViewProc(HWND window, UINT message, WPARAM wparam, LPARAM lparam, UINT_PTR, DWORD_PTR) {
  switch (message) {
    case WM_IME_STARTCOMPOSITION:
      if (g_open > 0) {
        // Begun while another is open: that one's result and end come later.
        g_pending_results++;
        g_pending_ends++;
        Log("overlapping composition");
      }
      g_open++;
      break;
    case WM_IME_COMPOSITION:
      if ((lparam & GCS_RESULTSTR) != 0 && g_pending_results > 0) {
        g_pending_results--;
        std::wstring result = ImeString(window, GCS_RESULTSTR);
        bool override_result = result.empty() && wparam != 0 && g_get_composition_string != nullptr;
        if (override_result) {
          g_result_override.assign(1, static_cast<wchar_t>(wparam));
          g_result_override_active = true;
          Log("late result read from wParam");
        }
        LRESULT handled = ::DefSubclassProc(window, message, wparam, lparam);
        g_result_override_active = false;
        // The result took the place of the new syllable's composing text.
        if ((lparam & GCS_COMPSTR) == 0 && !ImeString(window, GCS_COMPSTR).empty()) {
          ::SendMessageW(window, WM_IME_COMPOSITION, 0, GCS_COMPSTR);
          Log("composing text shown again");
        }
        return handled;
      }
      break;
    case WM_IME_ENDCOMPOSITION:
      if (g_open > 0) g_open--;
      if (g_pending_ends > 0) {
        // The earlier composition's end: the engine's composition goes on.
        g_pending_ends--;
        Log("late end held back");
        return 0;
      }
      if (g_open == 0) Reset();
      break;
    case WM_KILLFOCUS:
      Reset();
      break;
    case WM_NCDESTROY:
      ::RemoveWindowSubclass(window, ViewProc, 0x4b49);
      break;
  }
  return ::DefSubclassProc(window, message, wparam, lparam);
}

}  // namespace

void InstallKoreanImeFix(HWND flutter_view) {
  static bool redirected = false;
  if (!redirected) {
    redirected = true;
    HMODULE engine = ::GetModuleHandleW(L"flutter_windows.dll");
    void* original = nullptr;
    if (engine != nullptr &&
        RedirectImport(engine, "IMM32.dll", "ImmGetCompositionStringW", reinterpret_cast<void*>(&GetCompositionString),
                       &original)) {
      g_get_composition_string = reinterpret_cast<GetCompositionStringFn>(original);
    } else {
      Log("could not redirect the engine's ImmGetCompositionStringW");
    }
  }
  ::SetWindowSubclass(flutter_view, ViewProc, 0x4b49, 0);
}
