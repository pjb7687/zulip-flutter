import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' as fln;
import 'package:path_provider/path_provider.dart';

import '../api/http_client.dart';
import '../api/models.dart';
import '../auth/account.dart';
import '../config/app_config.g.dart';
import '../config/notification_sound.dart';
import '../l10n/app_localizations.dart';
import 'push_crypto.dart';
import 'push_device.dart';

/// Where tapping a notification should take the user.
class NotificationTarget {
  const NotificationTarget({required this.realmUrl, required this.userId, required this.narrow, required this.title});

  final String realmUrl;
  final int userId;
  final Narrow narrow;
  final String title;
}

/// The background isolate's entry point: FCM wakes the app with an
/// encrypted data message while it is not in the foreground.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundMessageHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppNotificationSound.instance.load();
  await Notifications._initFirebase();
  await Notifications._initPlugin();
  await Notifications._handle(message.data);
}

/// Shows the Zulip server's end-to-end encrypted notifications (see
/// [PushRegistrar]): Android notifications in the messaging style, one per
/// conversation, grouped per organization.
abstract final class Notifications {
  /// Whether this app has a Firebase project, and so notifications.
  static bool get available => appConfig.firebase != null;

  static final _plugin = fln.FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Android keeps a channel's sound and vibration as first created, so a
  /// new sound or vibration needs a new channel; the old ones are deleted.
  /// One channel per sound the user can pick ([AppNotificationSound]); only
  /// the picked one's is kept.
  static String _channelFor(NotificationSound sound) =>
      sound == NotificationSound.bell ? 'messages_v4' : 'messages_v4_${sound.name}';
  static List<String> get _oldChannelIds => [
        'messages',
        'messages_v2',
        for (final sound in NotificationSound.values)
          sound == NotificationSound.bell ? 'messages_v3' : 'messages_v3_${sound.name}',
      ];

  static NotificationSound get _picked => AppNotificationSound.instance.sound;

  /// The picked sound (`res/raw/<name>.ogg`, from tool/sounds/make_sounds.py).
  static fln.AndroidNotificationSound? get _sound {
    final resource = _picked.resource;
    return resource == null ? null : fln.RawResourceAndroidNotificationSound(resource);
  }

  /// A short buzz, then a long one: wait, buzz, pause, buzz (milliseconds).
  static final _vibration = Int64List.fromList([0, 90, 120, 420]);
  static const _smallIcon = 'ic_notification';

  /// The conversation the user is looking at; its notification is cleared
  /// when it opens.
  static String? _onScreen;

  /// The [conversationKey] of the conversation on screen, if one is.
  static String? get onScreen => _onScreen;

  /// The key of the account in use ([Account.key]), set by the session;
  /// conversations on screen are its.
  static String? activeAccount;

  /// Set when a notification is tapped; the home screen opens it.
  static final ValueNotifier<NotificationTarget?> tapped = ValueNotifier(null);

  /// Sets up notifications in the app's main isolate.  Call before runApp;
  /// it does not fail.
  static Future<void> init() async {
    if (!available || kIsWeb || !Platform.isAndroid) return;
    try {
      await AppNotificationSound.instance.load();
      await _initFirebase();
      FirebaseMessaging.onBackgroundMessage(firebaseBackgroundMessageHandler);
      FirebaseMessaging.onMessage.listen((message) => _handle(message.data, foreground: true));
      await _initPlugin(onTap: (response) => _onTap(response.payload));
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch != null && launch.didNotificationLaunchApp) {
        _onTap(launch.notificationResponse?.payload);
      }
    } on Object catch (e) {
      debugPrint('notifications: init failed: $e');
    }
  }

  static Future<void> _initFirebase() async {
    if (Firebase.apps.isNotEmpty) return;
    final f = appConfig.firebase!;
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: f.apiKey,
        appId: f.appId,
        messagingSenderId: f.messagingSenderId,
        projectId: f.projectId,
      ),
    );
  }

  static Future<void> _initPlugin({void Function(fln.NotificationResponse)? onTap}) async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const fln.InitializationSettings(
        android: fln.AndroidInitializationSettings(_smallIcon),
      ),
      onDidReceiveNotificationResponse: onTap,
    );
    final l10n = _l10n;
    final android = _plugin.resolvePlatformSpecificImplementation<fln.AndroidFlutterLocalNotificationsPlugin>();
    for (final old in _oldChannelIds) {
      await android?.deleteNotificationChannel(channelId: old);
    }
    await _syncChannel(android, l10n);
    _ready = true;
  }

  /// The picked sound's channel, and none of the others.
  static Future<void> _syncChannel(fln.AndroidFlutterLocalNotificationsPlugin? android, AppLocalizations l10n) async {
    for (final sound in NotificationSound.values) {
      if (sound != _picked) await android?.deleteNotificationChannel(channelId: _channelFor(sound));
    }
    await android?.createNotificationChannel(fln.AndroidNotificationChannel(
      _channelFor(_picked),
      l10n.notificationChannelMessages,
      description: l10n.notificationChannelMessagesDescription,
      importance: fln.Importance.high,
      playSound: _picked.resource != null,
      sound: _sound,
      vibrationPattern: _vibration,
    ));
  }

  /// After a new sound is picked: its channel for the notifications to come.
  static Future<void> soundChanged() async {
    if (!_ready) return;
    try {
      await _syncChannel(
        _plugin.resolvePlatformSpecificImplementation<fln.AndroidFlutterLocalNotificationsPlugin>(),
        _l10n,
      );
    } on Object catch (e) {
      debugPrint('notifications: changing the sound failed: $e');
    }
  }

  static AppLocalizations get _l10n {
    final locale = WidgetsBinding.instance.platformDispatcher.locale;
    return lookupAppLocalizations(
        AppLocalizations.supportedLocales.any((l) => l.languageCode == locale.languageCode)
            ? Locale(locale.languageCode)
            : const Locale('en'));
  }

  /// Asks for the permission to notify (Android 13 and later), once.
  static Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<fln.AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  // Conversations.

  /// A stable name for a conversation of the account [accountKey], used as
  /// the notification's tag.  Each organization numbers its own users and
  /// channels, so the account is part of it.
  static String? conversationKey(String accountKey, Narrow narrow) => switch (narrow) {
        DmNarrow(:final key) => '$accountKey|dm:$key',
        // Topics match without regard to case, as in TopicNarrow.contains.
        TopicNarrow(:final streamId, :final topic) => '$accountKey|topic:$streamId:${topic.toLowerCase()}',
        ChannelNarrow() || FilterNarrow() => null,
      };

  static bool _isOf(String conversationKey, Account account) => conversationKey.startsWith('${account.key}|');

  /// FNV-1a, so the ID is the same in every isolate and run.
  static int _notificationId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in utf8.encode(key)) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }

  /// Called by an open message list: while it is on screen its
  /// conversation gets no notifications, and its notification goes away.
  static void showingConversation(Narrow narrow, bool onScreen) {
    final account = activeAccount;
    if (account == null) return;
    final key = conversationKey(account, narrow);
    if (key == null) return;
    if (onScreen) {
      _onScreen = key;
      unawaited(_clear({key}));
    } else if (_onScreen == key) {
      _onScreen = null;
    }
  }

  /// On logout.
  static Future<void> clearAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
      await _History.delete();
    } on Object catch (e) {
      debugPrint('notifications: clearing failed: $e');
    }
  }

  /// On logout of one of several accounts: its notifications go.
  static Future<void> clearAccount(Account account) async {
    if (!_ready) return;
    try {
      final history = await _History.load();
      final keys = [for (final key in history.conversations.keys) if (_isOf(key, account)) key];
      for (final key in keys) {
        history.conversations.remove(key);
        await _plugin.cancel(id: _notificationId(key), tag: key);
      }
      await history.save();
      await _showSummary(history, account);
    } on Object catch (e) {
      debugPrint('notifications: clearing failed: $e');
    }
  }

  // Receiving.

  static Future<void> _handle(Map<String, dynamic> data, {bool foreground = false}) async {
    try {
      final keyId = int.tryParse('${data['push_key_id']}');
      final encrypted = data['encrypted_data'];
      if (keyId == null || encrypted is! String) return;
      // Each account has keys of its own: the key tells whose it is.
      final found = await PushStorage.findKey(keyId);
      if (found == null) return; // From before a logout, or a key long gone.
      final (account, key) = found;
      final payload = PushCrypto.decryptNotification(key.key, encrypted);

      if (payload['user_id'] != account.userId ||
          Uri.tryParse('${payload['realm_url']}')?.origin != Uri.parse(account.realmUrl).origin) {
        return;
      }
      switch (payload['type']) {
        case 'message':
          await _showMessage(payload, account, foreground: foreground);
        case 'remove':
          await _remove({for (final id in payload['message_ids'] as List) id as int}, account);
        case 'test':
          final l10n = _l10n;
          await _plugin.show(
            id: _notificationId('test'),
            title: l10n.notificationTestTitle,
            body: l10n.notificationTestBody(Uri.parse(account.realmUrl).host),
            notificationDetails: fln.NotificationDetails(android: _details()),
          );
      }
    } on Object catch (e) {
      debugPrint('notifications: dropped a notification: $e');
    }
  }

  static fln.AndroidNotificationDetails _details({
    fln.StyleInformation? style,
    String? tag,
    String? groupKey,
    bool summary = false,
    bool silent = false,
    DateTime? when,
    String? subText,
  }) {
    final l10n = _l10n;
    return fln.AndroidNotificationDetails(
      _channelFor(_picked),
      l10n.notificationChannelMessages,
      channelDescription: l10n.notificationChannelMessagesDescription,
      icon: _smallIcon,
      color: Color(appConfig.color),
      importance: fln.Importance.high,
      priority: fln.Priority.high,
      playSound: _picked.resource != null,
      sound: _sound,
      vibrationPattern: _vibration,
      category: fln.AndroidNotificationCategory.message,
      styleInformation: style,
      tag: tag,
      groupKey: groupKey,
      setAsGroupSummary: summary,
      groupAlertBehavior: fln.GroupAlertBehavior.children,
      onlyAlertOnce: silent,
      silent: silent,
      when: when?.millisecondsSinceEpoch,
      subText: subText,
    );
  }

  static Future<void> _showMessage(Map<String, dynamic> p, Account account,
      {required bool foreground}) async {
    final Narrow narrow;
    final String? channelTitle;
    switch (p['recipient_type']) {
      case 'channel':
        narrow = TopicNarrow(p['channel_id'] as int, p['topic'] as String);
        final topic = p['topic'] as String;
        channelTitle = '#${p['channel_name']} › ${topic.isEmpty ? _l10n.generalChat : topic}';
      case 'direct':
        narrow = DmNarrow.ofParticipants(
            (p['recipient_user_ids'] as List).cast<int>(), account.userId);
        channelTitle = null;
      default:
        return;
    }
    final key = conversationKey(account.key, narrow)!;
    // While the app is open and in front, its own lists show new messages: no notification at all.
    if (foreground && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) return;

    final history = await _History.load();
    final convo = history.conversations[key] ??= _Conversation(
      narrow: narrow,
      title: channelTitle,
      messages: [],
    );
    final messageId = p['message_id'] as int;
    if (convo.messages.any((m) => m.id == messageId)) return;
    convo.messages.add(_Entry(
      id: messageId,
      senderId: p['sender_id'] as int,
      sender: p['sender_full_name'] as String,
      avatarUrl: p['sender_avatar_url'] as String?,
      text: p['content'] as String,
      time: p['time'] as int,
    ));
    if (convo.messages.length > _Conversation.maxMessages) convo.messages.removeAt(0);
    await history.save();
    await _showConversation(key, convo, account, realmUrl: p['realm_url'] as String);
    await _showSummary(history, account);
  }

  static Future<void> _showConversation(String key, _Conversation convo, Account account,
      {required String realmUrl, bool silent = false}) async {
    final l10n = _l10n;
    final icons = <int, fln.AndroidIcon<Object>?>{};
    for (final m in convo.messages) {
      icons[m.senderId] ??= await _avatar(m.avatarUrl, account);
    }
    final people = {
      for (final m in convo.messages)
        m.senderId: fln.Person(key: '${m.senderId}', name: m.sender, icon: icons[m.senderId]),
    };
    final narrow = convo.narrow;
    final isGroup = narrow is TopicNarrow || (narrow is DmNarrow && narrow.userIds.length > 1);
    final title = convo.title ??
        (isGroup ? {for (final m in convo.messages) m.sender}.join(', ') : convo.messages.last.sender);
    final style = fln.MessagingStyleInformation(
      fln.Person(key: '${account.userId}', name: l10n.notificationSelf),
      conversationTitle: isGroup ? title : null,
      groupConversation: isGroup,
      messages: [
        for (final m in convo.messages)
          fln.Message(m.text, DateTime.fromMillisecondsSinceEpoch(m.time * 1000), people[m.senderId]),
      ],
    );
    final last = convo.messages.last;
    await _plugin.show(
      id: _notificationId(key),
      title: title,
      body: last.text,
      notificationDetails: fln.NotificationDetails(
        android: _details(
          style: style,
          tag: key,
          // One group per organization, named in each notification.
          groupKey: account.key,
          subText: _orgName(account),
          silent: silent,
          when: DateTime.fromMillisecondsSinceEpoch(last.time * 1000),
        ),
      ),
      payload: jsonEncode({
        'realm_url': realmUrl,
        'user_id': account.userId,
        'title': title,
        'narrow': convo.narrowJson,
      }),
    );
  }

  static String _orgName(Account account) => account.realmName ?? Uri.parse(account.realmUrl).host;

  /// Android groups an app's notifications under a summary once there are
  /// several; it carries no alert of its own.  One per organization.
  static Future<void> _showSummary(_History history, Account account) async {
    final mine = [for (final MapEntry(:key, :value) in history.conversations.entries) if (_isOf(key, account)) value];
    final id = _notificationId('summary:${account.key}');
    if (mine.isEmpty) {
      await _plugin.cancel(id: id);
      return;
    }
    final count = mine.fold(0, (n, c) => n + c.messages.length);
    await _plugin.show(
      id: id,
      title: _orgName(account),
      body: _l10n.notificationNewMessages(count),
      notificationDetails: fln.NotificationDetails(
        android: _details(groupKey: account.key, summary: true, silent: true, subText: _orgName(account)),
      ),
    );
  }

  static Future<fln.AndroidIcon<Object>?> _avatar(String? url, Account account) async {
    if (url == null) return null;
    try {
      final uri = Uri.parse(account.realmUrl).resolve(url);
      final headers = uri.origin == Uri.parse(account.realmUrl).origin
          ? {'Authorization': 'Basic ${base64Encode(utf8.encode('${account.email}:${account.apiKey}'))}'}
          : null;
      final response = await sharedHttpClient.get(uri, headers: headers).timeout(const Duration(seconds: 5));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
      return fln.ByteArrayAndroidIcon(response.bodyBytes);
    } on Object {
      return null;
    }
  }

  /// Takes [account]'s messages out of their notifications: they were read
  /// elsewhere.
  static Future<void> _remove(Set<int> messageIds, Account account) async {
    final history = await _History.load();
    final emptied = <String>{};
    final changed = <String>{};
    history.conversations.forEach((key, convo) {
      if (!_isOf(key, account)) return;
      final before = convo.messages.length;
      convo.messages.removeWhere((m) => messageIds.contains(m.id));
      if (convo.messages.isEmpty) {
        emptied.add(key);
      } else if (convo.messages.length != before) {
        changed.add(key);
      }
    });
    if (emptied.isEmpty && changed.isEmpty) return;
    for (final key in emptied) {
      history.conversations.remove(key);
      await _plugin.cancel(id: _notificationId(key), tag: key);
    }
    await history.save();
    for (final key in changed) {
      await _showConversation(key, history.conversations[key]!, account,
          realmUrl: account.realmUrl, silent: true);
    }
    await _showSummary(history, account);
  }

  /// Takes conversations of the account in use off the screen.
  static Future<void> _clear(Set<String> keys) async {
    if (!_ready) return;
    try {
      final history = await _History.load();
      var any = false;
      for (final key in keys) {
        if (history.conversations.remove(key) != null) any = true;
        await _plugin.cancel(id: _notificationId(key), tag: key);
      }
      final account = (await AccountStorage.readAll()).where((a) => a.key == activeAccount).firstOrNull;
      if (!any || account == null) return;
      await history.save();
      await _showSummary(history, account);
    } on Object catch (e) {
      debugPrint('notifications: clearing failed: $e');
    }
  }

  static void _onTap(String? payload) {
    if (payload == null) return;
    try {
      final json = jsonDecode(payload) as Map<String, dynamic>;
      final narrow = _Conversation.narrowFromJson(json['narrow'] as Map<String, dynamic>);
      if (narrow == null) return;
      tapped.value = NotificationTarget(
        realmUrl: json['realm_url'] as String,
        userId: json['user_id'] as int,
        narrow: narrow,
        title: json['title'] as String,
      );
    } on Object catch (e) {
      debugPrint('notifications: bad payload: $e');
    }
  }
}

class _Entry {
  _Entry({
    required this.id,
    required this.senderId,
    required this.sender,
    required this.avatarUrl,
    required this.text,
    required this.time,
  });

  final int id;
  final int senderId;
  final String sender;
  final String? avatarUrl;
  final String text;
  final int time;

  Map<String, Object?> toJson() =>
      {'id': id, 'senderId': senderId, 'sender': sender, 'avatarUrl': avatarUrl, 'text': text, 'time': time};

  factory _Entry.fromJson(Map<String, dynamic> j) => _Entry(
        id: j['id'] as int,
        senderId: j['senderId'] as int,
        sender: j['sender'] as String,
        avatarUrl: j['avatarUrl'] as String?,
        text: j['text'] as String,
        time: j['time'] as int,
      );
}

class _Conversation {
  _Conversation({required this.narrow, required this.title, required this.messages});

  static const maxMessages = 8;

  final Narrow narrow;

  /// The channel and topic; null for a DM, named after its senders.
  final String? title;
  final List<_Entry> messages;

  Map<String, Object?> get narrowJson => switch (narrow) {
        DmNarrow(:final userIds) => {'dm': userIds},
        TopicNarrow(:final streamId, :final topic) => {'channel': streamId, 'topic': topic},
        ChannelNarrow(:final streamId) => {'channel': streamId},
        FilterNarrow() => const {},
      };

  static Narrow? narrowFromJson(Map<String, dynamic> j) {
    if (j['dm'] case final List ids) return DmNarrow(ids.cast<int>());
    if (j['channel'] case final int id) {
      final topic = j['topic'];
      return topic is String ? TopicNarrow(id, topic) : ChannelNarrow(id);
    }
    return null;
  }

  Map<String, Object?> toJson() =>
      {'narrow': narrowJson, 'title': title, 'messages': [for (final m in messages) m.toJson()]};

  static _Conversation? fromJson(Map<String, dynamic> j) {
    final narrow = narrowFromJson(j['narrow'] as Map<String, dynamic>);
    if (narrow == null) return null;
    return _Conversation(
      narrow: narrow,
      title: j['title'] as String?,
      messages: [for (final m in j['messages'] as List) _Entry.fromJson(m as Map<String, dynamic>)],
    );
  }
}

/// The messages behind the notifications on screen, so a notification can
/// gain messages and lose read ones.  A file, so that the background isolate
/// and the app share it.
class _History {
  _History(this.conversations);

  final Map<String, _Conversation> conversations;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/notifications.json');

  static Future<_History> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return _History({});
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return _History({
        for (final MapEntry(:key, :value) in json.entries)
          // Keys from before there were several accounts' notifications
          // have no account in them: their notifications are stale anyway.
          if (key.contains('|')) key: ?_Conversation.fromJson(value as Map<String, dynamic>),
      });
    } on Object {
      return _History({});
    }
  }

  Future<void> save() async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      for (final MapEntry(:key, :value) in conversations.entries) key: value.toJson(),
    }));
    await tmp.rename(file.path);
  }

  static Future<void> delete() async {
    final file = await _file();
    if (file.existsSync()) await file.delete();
  }
}
