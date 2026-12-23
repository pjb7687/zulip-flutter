import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../desktop/desktop_window.dart';

/// Signs in through the web page at [url], which ends at a link of
/// [callbackUrlScheme]; returns that link.
///
/// On Linux, which has no sign-in window, the sign-in opens in the user's
/// own browser, and the packages' .desktop file hands the `zulip://` link
/// back to the app, which gets it here. Elsewhere flutter_web_auth_2 shows
/// its sign-in window (or the system's sign-in sheet). Closing it, or coming
/// back to the app without signing in, throws a [PlatformException] with the
/// code CANCELED, as flutter_web_auth_2 does.
Future<String> webAuthenticate({required String url, required String callbackUrlScheme}) {
  if (_BrowserSignIn.handles(callbackUrlScheme)) return _BrowserSignIn.authenticate(url, callbackUrlScheme);
  return FlutterWebAuth2.authenticate(url: url, callbackUrlScheme: callbackUrlScheme);
}

abstract final class _BrowserSignIn {
  static const _channel = MethodChannel('zulip/links');
  static bool _listening = false;
  static Completer<String>? _pending;
  static String? _scheme;
  static AppLifecycleListener? _lifecycle;
  static Timer? _giveUp;

  /// Linux, which has no sign-in window: the Zulip login scheme's links,
  /// which the packages' .desktop file hands to the app.
  static bool handles(String scheme) =>
      !kIsWeb && Platform.isLinux && scheme.toLowerCase() == AppConfig.loginScheme;

  static Future<String> authenticate(String url, String scheme) async {
    if (!_listening) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'link' && call.arguments is String) _received(call.arguments as String);
      });
      _listening = true;
    }
    _finish(error: _canceled);
    final pending = _pending = Completer<String>();
    _scheme = scheme.toLowerCase();
    // Coming back to the app without the link: the user gave up, or closed
    // the browser. A moment's wait, since the link comes just before the
    // window is brought forward.
    _lifecycle = AppLifecycleListener(onResume: () {
      _giveUp?.cancel();
      _giveUp = Timer(const Duration(seconds: 2), () => _finish(error: _canceled));
    });
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      _finish(error: PlatformException(code: 'NO_BROWSER', message: 'No web browser opened $url'));
    }
    return pending.future;
  }

  static PlatformException get _canceled => PlatformException(code: 'CANCELED', message: 'User canceled');

  static void _received(String link) {
    final scheme = Uri.tryParse(link)?.scheme.toLowerCase();
    if (_pending == null || scheme != _scheme) return;
    _finish(link: link);
    unawaited(DesktopWindow.show());
  }

  static void _finish({String? link, Object? error}) {
    final pending = _pending;
    _pending = null;
    _giveUp?.cancel();
    _giveUp = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    if (pending == null || pending.isCompleted) return;
    if (link != null) {
      pending.complete(link);
    } else {
      pending.completeError(error!);
    }
  }
}
