import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/notification_sound.dart';

/// The computer app's window and its own settings, which the runner keeps
/// (windows/runner/flutter_window.cpp, linux/runner/my_application.cc,
/// macos/Runner/MainFlutterWindow.swift): the title bar,
/// bringing the window to the front, the tray icon, and the More tab's
/// desktop section.
class DesktopWindow extends ChangeNotifier {
  DesktopWindow._();

  static final instance = DesktopWindow._();

  static bool get supported => !kIsWeb && switch (defaultTargetPlatform) {
        TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
        _ => false,
      };

  static const _channel = MethodChannel('zulip/window');

  /// Closing the window hides it in the tray, where the app keeps running
  /// (and notifying); it quits from the tray icon's menu.
  bool get closeToTray => _closeToTray;
  bool _closeToTray = true;

  /// The app starts with Windows, in the tray.
  bool get startup => _startup;
  bool _startup = false;

  /// Direct messages and mentions show as Windows notifications.
  bool get notifications => _notifications;
  bool _notifications = true;

  /// Notifications also while the window is in front; otherwise only while
  /// the app is in the tray or another window is in use.
  bool get notifyWhileActive => _notifyWhileActive;
  bool _notifyWhileActive = false;

  Future<void> load() async {
    if (!supported) return;
    try {
      final settings = await _channel.invokeMapMethod<String, Object?>('settings');
      _closeToTray = settings?['closeToTray'] as bool? ?? _closeToTray;
      _startup = settings?['startup'] as bool? ?? _startup;
      _notifications = settings?['notifications'] as bool? ?? _notifications;
      _notifyWhileActive = settings?['notifyWhileActive'] as bool? ?? _notifyWhileActive;
      notifyListeners();
    } on Object {
      // The defaults, then.
    }
  }

  Future<void> setCloseToTray(bool on) => _set('closeToTray', on, () => _closeToTray = on);
  Future<void> setStartup(bool on) => _set('startup', on, () => _startup = on);
  Future<void> setNotifications(bool on) => _set('notifications', on, () => _notifications = on);
  Future<void> setNotifyWhileActive(bool on) => _set('notifyWhileActive', on, () => _notifyWhileActive = on);

  Future<void> _set(String name, bool value, VoidCallback apply) async {
    apply();
    notifyListeners();
    try {
      await _channel.invokeMethod<void>('set', {'name': name, 'value': value});
    } on Object {
      // It applies until the app restarts.
    }
  }

  static String? _title;
  static (String, String)? _tray;

  /// The title bar: the app's name, then the organization in use
  /// ("Zulip - Organization").
  static void title(String title) {
    if (!supported || title == _title) return;
    _title = title;
    _call('title', title);
  }

  /// The tray icon's menu, in the app's language.
  static void trayMenu({required String open, required String quit}) {
    if (!supported || _tray == (open, quit)) return;
    _tray = (open, quit);
    _call('tray', {'open': open, 'quit': quit});
  }

  /// Plays one of the app's notification sounds (the runner's resources).
  static Future<void> playSound(NotificationSound sound) =>
      supported && sound.resource != null ? _call('sound', sound.resource) : Future.value();

  /// Flashes the title bar and the taskbar button until the window is
  /// brought to the front, if it is on screen but not in use.
  static Future<void> flash() => supported ? _call('flash') : Future.value();

  /// The window in front, also from the tray or minimized.
  static Future<void> show() => supported ? _call('show') : Future.value();

  /// Starts a program that outlives the app, without a window: on Windows
  /// the updater's script (the runner starts it; a console program Dart
  /// starts detached ends while it starts).  False when it did not start.
  static Future<bool> spawn(List<String> command) async {
    if (!supported || !Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('spawn', command) ?? false;
    } on Object {
      return false;
    }
  }

  /// Ends the app, the tray icon too (for an update, which starts it again).
  static Future<void> quit() => supported ? _call('quit') : Future.value();

  static Future<void> _call(String method, [Object? arguments]) =>
      _channel.invokeMethod<void>(method, arguments).catchError((Object _) {});
}
