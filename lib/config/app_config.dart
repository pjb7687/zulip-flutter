import 'dart:ui';

/// What makes one app built from this repository different from another.
///
/// The values come from `apps/<key>/app.json`; `tool/select_app.dart`
/// writes them into `app_config.g.dart` as `appConfig`.
class AppConfig {
  const AppConfig({
    required this.key,
    required this.id,
    required this.names,
    required this.server,
    required this.color,
    this.firebase,
    this.logoLanguages = const [],
    this.mascot = const [],
    this.hasIcon = false,
    this.generic = false,
    this.version = '',
    this.build = 0,
  });

  /// The app's version name and build number, from pubspec.yaml.
  final String version;
  final int build;

  /// The folder name under `apps/`.
  final String key;

  /// The app's ID: the Android application ID, the iOS bundle ID,
  /// and the URL scheme the Zulip server sends web logins back to.
  final String id;

  /// The app's name by language code; `en` is the fallback.
  final Map<String, String> names;

  /// The Zulip organization this app talks to, like `https://chat.example.com`.
  final String server;

  /// The brand color, as 0xAARRGGBB.
  final int color;

  /// The app's Firebase project, for push notifications; from
  /// `apps/<key>/google-services.json`.  Without it the app gets none.
  final FirebaseConfig? firebase;

  /// The languages the organization's logo comes in, from
  /// `apps/<key>/logo/`; empty when it has none, and the app shows its
  /// generic mark instead.  See `AppLogo`.
  final List<String> logoLanguages;

  /// The poses the organization's mascot comes in (see `Mascot`), from
  /// `apps/<key>/mascot/`; empty states show one in place of their icon.
  final List<String> mascot;

  /// Whether the app's icon (`apps/<key>/icon.png`) is bundled as
  /// `assets/app/icon.png`: `AppMark` shows it in place of the drawn mark.
  final bool hasIcon;

  /// A generic app: not tied to one organization.  The user enters the
  /// address of any Zulip server, stays logged in to several, and switches
  /// between them in More.
  final bool generic;

  /// The URL scheme Zulip web logins come back to: Zulip servers send
  /// the mobile login flow's API key to `zulip://login?...`.
  static const loginScheme = 'zulip';

  Uri get serverUrl => Uri.parse(server);

  String nameFor(Locale locale) =>
      names[locale.languageCode] ?? names['en'] ?? names.values.first;
}

/// The values `firebase_core` needs, as Firebase's console gives them in
/// `google-services.json`.  They identify the app; they are not secrets.
class FirebaseConfig {
  const FirebaseConfig({
    required this.apiKey,
    required this.appId,
    required this.messagingSenderId,
    required this.projectId,
  });

  final String apiKey;
  final String appId;
  final String messagingSenderId;
  final String projectId;
}
