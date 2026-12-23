#ifndef RUNNER_KOREAN_IME_FIX_H_
#define RUNNER_KOREAN_IME_FIX_H_

#include <windows.h>

// Works around flutter/flutter#189491 (Hangul lost when typing fast) until
// the Flutter engine handles it; see korean_ime_fix.cpp.
void InstallKoreanImeFix(HWND flutter_view);

// Where the workaround says what it did, for diagnosis; none by default.
extern void (*g_korean_ime_fix_log)(const char* what);

#endif  // RUNNER_KOREAN_IME_FIX_H_
