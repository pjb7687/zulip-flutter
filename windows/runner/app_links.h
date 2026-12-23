#pragma once

// The app's own links (APP_ID "://..."): a sign-in in the browser ends at one,
// Windows starts the app with it, and that second instance hands it to the
// running window in a WM_COPYDATA marked with this, which the window gives to
// Dart on the "zulip/links" channel (lib/auth/browser_sign_in.dart).
#define APP_LINK_COPYDATA 0x4C344C4B

// The running window carries this property (flutter_window.cpp): its title
// names the organization in use, so a second instance looks for the mark.
#define APP_WINDOW_PROP L"zulip.window"
