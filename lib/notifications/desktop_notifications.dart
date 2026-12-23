import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as fln;
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../config/app_config.g.dart';
import '../config/notification_sound.dart';
import '../desktop/desktop_window.dart';
import '../store/store.dart';
import '../ui/content.dart';
import 'notifications.dart';

/// Notifications on a computer (Windows, macOS, Linux), which gets no push
/// notifications: while the app runs, a direct message or a mention in the
/// organization in use shows as the system's notification, unless its conversation is on
/// screen in the focused window. Clicking one opens its conversation
/// (through [Notifications.tapped], as on a phone).
abstract final class DesktopNotifications {
  static bool get supported => !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  static final _plugin = fln.FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static StreamSubscription<MessageChange>? _changes;
  static ZulipStore? _store;
  static final _targets = <int, NotificationTarget>{};

  /// Call before runApp; it does not fail.
  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      await _plugin.initialize(
        settings: fln.InitializationSettings(
          windows: fln.WindowsInitializationSettings(
            appName: appConfig.nameFor(const Locale('en')),
            appUserModelId: appConfig.id,
            guid: _guid(appConfig.id),
            groupName: 'messages',
            // Beside the app's name in notifications and Windows' settings.
            iconPath: _iconPath(),
          ),
          macOS: const fln.DarwinInitializationSettings(),
          linux: fln.LinuxInitializationSettings(
            defaultActionName: 'Open',
            defaultIcon: fln.ThemeLinuxIcon(appConfig.id),
          ),
        ),
        onDidReceiveNotificationResponse: (response) => _open(response.id),
      );
      _ready = true;
    } on Object catch (e) {
      debugPrint('desktop notifications: init failed: $e');
    }
  }

  /// The organization in use, whose messages notify; null when none is.
  static void follow(ZulipStore? store) {
    if (identical(store, _store)) return;
    _changes?.cancel();
    _changes = null;
    _store = store;
    if (!_ready || store == null) return;
    _changes = store.changes.listen((change) {
      if (change is MessageAdded) unawaited(_show(store, change.message));
    });
  }

  static Future<void> _show(ZulipStore store, Message message) async {
    if (!DesktopWindow.instance.notifications) return;
    if (message.senderId == store.selfUserId || message.flags.contains('read')) return;
    final dm = message.dmUserIds != null;
    final mentioned = message.flags.contains('mentioned') || message.flags.contains('wildcard_mentioned');
    if (!dm && !mentioned) return;
    final Narrow narrow;
    final String title;
    if (dm) {
      final conversation = DmNarrow.ofMessage(message, store.selfUserId);
      narrow = conversation;
      title = conversation.userIds.length == 1
          ? message.senderName
          : conversation.userIds.map((id) => store.users[id]?.fullName ?? '?').join(', ');
    } else {
      narrow = TopicNarrow(message.streamId!, message.topic ?? '');
      final channel = store.subscriptions[message.streamId]?.name ?? '?';
      title = message.topic == null || message.topic!.isEmpty ? '#$channel' : '#$channel › ${message.topic}';
    }
    final key = Notifications.conversationKey(store.account.key, narrow);
    // Only while the app is in the tray or another window is in front,
    // unless it is to notify while in use too; never for the conversation
    // on screen.
    final active = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (active && (!DesktopWindow.instance.notifyWhileActive || (key != null && key == Notifications.onScreen))) {
      return;
    }
    final text = plainText(message.content, image: '🖼').trim();
    final body = dm && narrow is DmNarrow && narrow.userIds.length == 1 ? text : '${message.senderName}: $text';
    final id = message.id & 0x7fffffff;
    _targets[id] = NotificationTarget(
      realmUrl: store.account.realmUrl,
      userId: store.selfUserId,
      narrow: narrow,
      title: title,
    );
    if (_targets.length > 200) _targets.remove(_targets.keys.first);
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body.length > 300 ? '${body.substring(0, 300)}…' : body,
        // Windows' own sound off: the app plays the one picked.
        notificationDetails: fln.NotificationDetails(
          windows: fln.WindowsNotificationDetails(audio: fln.WindowsNotificationAudio.silent()),
          macOS: const fln.DarwinNotificationDetails(presentSound: false),
          linux: const fln.LinuxNotificationDetails(suppressSound: true, category: fln.LinuxNotificationCategory.imReceived),
        ),
      );
      unawaited(DesktopWindow.playSound(AppNotificationSound.instance.sound));
      unawaited(DesktopWindow.flash());
    } on Object catch (e) {
      debugPrint('desktop notifications: show failed: $e');
    }
  }

  static Future<void> _open(int? id) async {
    final target = id == null ? null : _targets[id];
    await DesktopWindow.show();
    if (target != null) Notifications.tapped.value = target;
  }

  /// The app's icon as Flutter installs it beside the executable.
  static String? _iconPath() {
    final path = '${File(Platform.resolvedExecutable).parent.path}\\data\\flutter_assets\\assets\\app\\icon.png';
    return File(path).existsSync() ? path : null;
  }

  /// A GUID of the app's own for Windows' notification activation, the same
  /// on every run.
  static String _guid(String id) {
    final h = sha1.convert(utf8.encode('zulip-notifications:$id')).toString();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-4${h.substring(13, 16)}-a${h.substring(17, 20)}-${h.substring(20, 32)}';
  }
}
