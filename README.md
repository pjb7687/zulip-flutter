# Zulip client (rewrite)

A Zulip client for Android, iOS, macOS, Windows and Linux, written from
scratch in Flutter. This branch is a proposal: a separate codebase, not a
change to zulip-flutter's own code.

It logs in to any Zulip server, with the methods the server offers
(password or LDAP, and SSO through the browser with Zulip's mobile login
flow), and keeps several organizations logged in at once.

Korean and English.

## Tabs

1. **People**: everyone in the organization; Korean names in 가나다 order
   under their initial consonants, then other names alphabetically.
2. **Chats**: one-on-one and group DMs, newest first, with unread counts.
3. **Channels**: subscribed channels, then their topics.
4. **Switch organization** (a button, not a tab): the organizations logged
   in to, and a row to add another. On a computer it sits at the foot of
   the rail instead.
5. **More**: profile, organizations, scheduled messages, personal and
   organization settings (members, channels, groups, the organization's
   own settings for administrators), language, text size, notification
   sound, desktop options, about and open source licenses, log out.

On a tablet or a desktop window the tabs are on a rail at the left, and the
chats and channels lists show the conversation beside them.

## Logging in

The login screen asks for the organization's address (`chat.zulip.org`,
`https://your-org.zulipchat.com`); `https://` is assumed and a path is
dropped. The app reads the server's `/server_settings` and offers:

- a username (or email) and password, through `fetch_api_key`;
- each external authentication method (Google, GitHub, SAML, ...) in the
  browser, with a one-time pad (`mobile_flow_otp`); the server sends the
  API key back, XORed with the pad, to `zulip://login?...`.

The organization's own address from `server_settings` (`realm_url`, or
`realm_uri` before Zulip 9.0) is the one kept, so a server reached through
another address is still kept under its own.

On Android, iOS and macOS the browser step is flutter_web_auth_2's sign-in
sheet; on Windows, its sign-in window (WebView2); on Linux, the user's own
browser, and the app's `.desktop` file (see `tool/linux_install.sh`) hands
the `zulip://` link back to the app.

## Building

Flutter 3.52 or later (the beta channel until 3.52 is stable).

```sh
dart run tool/select_app.dart zulip   # writes the generated files below
flutter build apk                     # or ipa, macos, windows, linux
```

On Linux, `tool/linux_install.sh` then installs the release build for the
current user, with the `.desktop` file that makes it the `zulip://` handler.

Windows apps build only on Windows. `.github/workflows/windows.yml` builds
one on GitHub's Windows runner: run it from the Actions tab
(`gh workflow run windows.yml`), or push a tag `v*`. It uploads two
artifacts: `zulip-windows-<version>`, the Release folder (`Zulip.exe`, the
files beside it and Microsoft's C++ runtime), and `zulip-msi-<version>`, an
installer (`windows/packaging/zulip.wxs`, WiX 5) that installs for the user
in `%LocalAppData%\Programs` without an administrator.

`apps/zulip/app.json` describes the app:

```json
{
  "id": "com.zulipmobile",
  "launcherName": "Zulip",
  "names": { "ko": "Zulip", "en": "Zulip" },
  "server": "",
  "generic": true,
  "color": "#6492FE"
}
```

- `id`: the Android application ID and the iOS and macOS bundle ID.
- `launcherName`: the name under the icon on the home screen.
- `names`: the app's name inside the app, by language (`en` required).
- `server`: for a build tied to one organization, its address (no trailing
  slash); empty for any server.
- `generic`: any server, several at once, switched between from the
  organization button.
- `color`: the color the navigation wears, until the user picks one for an
  organization (More → Organization color, kept on the device).

Beside it: `icon.png` (1024×1024), `icon_foreground.png` and
`icon_background.png` (Android's adaptive icon layers), rendered from
zulip-flutter's `assets/app-icons/*.svg`; and `google-services.json`, the
public identifiers of Zulip's Firebase project, from zulip-flutter's
`lib/firebase_options.dart`.

`tool/select_app.dart` writes these files, which are not committed:

- `lib/config/app_config.g.dart`
- `android/app.properties`
- `android/app/src/main/res/values/app_name.xml`
- `ios/Flutter/App.xcconfig`
- `assets/app/`: an organization's logo and mascot, if `apps/<key>/logo/`
  and `apps/<key>/mascot/` exist

and these, which are: the launcher icons, `windows/runner/app_name.h` and
the executable's name in `windows/CMakeLists.txt`,
`linux/runner/app_name.h` and `linux/CMakeLists.txt`'s names, and
`macos/Runner/Configs/AppInfo.xcconfig`.

## Push notifications

End-to-end encrypted, through Zulip's mobile push notification service
(https://zulip.com/api/register-push-device); Android only so far (iOS
needs a notification service extension to decrypt).

- `lib/notifications/push_device.dart`: on each start, registers a device
  record (`register_client_device`), a push key (renewed every 30 days,
  kept in secure storage) and the FCM token, sealed to the bouncer's public
  key (`lib/notifications/push_crypto.dart`, the key zulip-flutter uses) so
  the Zulip server never sees it. Every logged-in organization registers,
  not only the one in use.
- `lib/notifications/notifications.dart`: FCM data messages arrive (in a
  background isolate when the app is not open), are decrypted with the
  push key, and shown one notification per conversation in Android's
  messaging style. A `remove` from the server (the messages were read
  elsewhere) takes messages out; opening the conversation clears it;
  tapping opens it, switching organizations if need be.
- Logging out removes the device record and, with the last account, the
  FCM token.

Delivery needs the FCM project the bouncer sends with, which is tied to the
application ID `com.zulipmobile`. The server needs
`ZULIP_SERVICE_PUSH_NOTIFICATIONS` and Zulip 12 or later (feature level 468).

On a computer, notifications come from the event queue while the app runs
(`lib/notifications/desktop_notifications.dart`).

## Tests

```sh
flutter analyze
flutter test
```

## Open source licenses

More → About → Open source licenses shows Flutter's license page. Flutter
lists the Dart packages and the engine by itself;
`lib/licenses/extra_licenses.dart` adds the rest the app ships: Pretendard,
Material Icons, Zulip Server's emoji data, and on Android the Gradle
libraries. Google's libraries carry their own notices, which
`assets/licenses/google_bundled.json` holds. After changing a plugin, an
Android dependency or the Firebase version:

```sh
dart run tool/android_licenses.dart   # needs android/gradlew; rewrites the JSON
cd android && ./gradlew -q :app:dependencies --configuration releaseRuntimeClasspath
```

and check the list in `extra_licenses.dart` against Gradle's.

`third_party/desktop_webview_window` is that package without its Linux
plugin (see `PATCH.md` there).
