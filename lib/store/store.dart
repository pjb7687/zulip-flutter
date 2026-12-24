import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/zulip_api.dart';
import '../auth/account.dart';
import '../notifications/push_device.dart';
import '../settings/settings_data.dart';
import 'channel_activity.dart';
import 'presence.dart';
import 'scheduled_messages.dart';
import 'typing.dart';
import '../api/uri_origin.dart';

/// A change to messages that open message lists apply to their own copies.
sealed class MessageChange {
  const MessageChange();
}

class MessageAdded extends MessageChange {
  const MessageAdded(this.message);
  final Message message;
}

class MessageEdited extends MessageChange {
  const MessageEdited(this.messageId, this.content);
  final int messageId;

  /// The new content, as HTML.
  final String content;
}

class MessagesDeleted extends MessageChange {
  const MessagesDeleted(this.messageIds);
  final Set<int> messageIds;
}

/// Messages moved to another channel or topic.
class MessagesMoved extends MessageChange {
  const MessagesMoved(this.messageIds, {required this.streamId, required this.topic});
  final Set<int> messageIds;

  /// Where the messages are now.
  final int streamId;
  final String topic;
}

/// A vote, a new option or the like, for a message's widget.
class SubmessageAdded extends MessageChange {
  const SubmessageAdded(this.messageId, this.submessage);
  final int messageId;
  final Submessage submessage;
}

/// A personal flag (`starred`, `collapsed`, `read`, ...) set or cleared.
class FlagChanged extends MessageChange {
  const FlagChanged(this.messageIds, this.flag, {required this.on});
  final Set<int> messageIds;
  final String flag;
  final bool on;
}

class ReactionChanged extends MessageChange {
  const ReactionChanged(this.messageId, this.reaction, {required this.added});
  final int messageId;
  final Reaction reaction;
  final bool added;
}

/// An organization's own emoji.
class CustomEmoji {
  const CustomEmoji({required this.id, required this.name, required this.url});
  final String id;
  final String name;

  /// The image, relative to the server.
  final String url;
}

class DmConversation {
  DmConversation(this.narrow, this.maxMessageId);

  final DmNarrow narrow;
  int maxMessageId;

  /// The newest message we have seen, for the preview line.
  Message? last;
}

/// The organization's data as this user sees it, kept up to date from
/// Zulip's event queue.
class ZulipStore extends ChangeNotifier {
  ZulipStore._(this.account, this.api)
      : typing = TypingStatus(selfUserId: account.userId),
        typingNotifier = TypingNotifier(api),
        channelActivity = ChannelActivity(api);

  /// When each channel last had a message (the channels tab's filter).
  final ChannelActivity channelActivity;

  /// Registers an event queue and loads the initial data.
  static Future<ZulipStore> load(Account account) async {
    final api = ZulipApi(
      realmUrl: Uri.parse(account.realmUrl),
      email: account.email,
      apiKey: account.apiKey,
    );
    final store = ZulipStore._(account, api);
    final Map<String, dynamic> initial;
    try {
      initial = await api.register();
      store._applyInitial(initial);
    } on Object {
      api.close();
      rethrow;
    }
    unawaited(PushRegistrar.registerAll(account, api, initial['devices'] as Map<String, dynamic>?));
    store._lifecycle = AppLifecycleListener(onResume: store._wake);
    store.presence.start();
    store.typingNotifier.allow = (target) => store.settings.user[
            target is DmNarrow ? 'send_private_typing_notifications' : 'send_stream_typing_notifications'] !=
        false;
    unawaited(store._loadDmPreviews());
    unawaited(store._poll());
    return store;
  }

  final Account account;
  final ZulipApi api;

  /// Who is typing where; it notifies on its own, apart from the store.
  final TypingStatus typing;

  /// Sends our own typing notices.
  final TypingNotifier typingNotifier;

  int get selfUserId => account.userId;

  late String _queueId;
  late int _lastEventId;
  bool _disposed = false;
  AppLifecycleListener? _lifecycle;

  /// Called when the server no longer takes our API key.
  VoidCallback? onUnauthorized;

  /// Whether the event queue is working; false while we retry.
  bool get connected => _connected;
  bool _connected = true;

  /// Goes up each time the data is reloaded from scratch, so open message
  /// lists know to fetch again.
  int get generation => _generation;
  int _generation = 0;

  final Map<int, User> users = {};
  final Map<int, Subscription> subscriptions = {};
  final Map<String, DmConversation> _dms = {};
  final Map<String, Set<int>> _unreadDms = {};
  final Map<int, Map<String, Set<int>>> _unreadTopics = {};

  /// Custom emoji by ID: their image paths, relative to the server.
  final Map<String, String> realmEmoji = {};

  /// Who is online; and ours, told to the server.
  late final Presence presence = Presence(api);

  /// Messages the user scheduled to be sent later; it notifies on its own.
  final ScheduledMessages scheduled = ScheduledMessages();

  /// The user's and the organization's settings, for the settings screens.
  late final SettingsData settings = SettingsData(api, selfUserId);

  /// Custom emoji in use (not deactivated), for the emoji picker.
  final List<CustomEmoji> customEmoji = [];

  /// The organization's video call provider, as Zulip numbers them
  /// (0 none, 1 Jitsi Meet), and its Jitsi server.
  int videoChatProvider = 0;
  String? jitsiServerUrl;

  /// The largest file the server takes, in MiB; null if we don't know.
  int? maxFileUploadSizeMib;

  /// Whether people may edit their messages, and for how long after
  /// sending them (null: no limit); likewise for deleting them.  The
  /// server decides in the end; these only hide what it would refuse.
  bool allowMessageEditing = true;
  int? editLimitSeconds;
  int? deleteLimitSeconds;

  bool _withinLimit(Message message, int? limit) =>
      limit == null ||
      limit == 0 ||
      DateTime.now().difference(message.time).inSeconds < limit;

  /// As the server decides: only our own messages, within the time limit,
  /// administrators included.  Polls and to-do lists can't be edited.
  bool canEdit(Message message) =>
      message.senderId == selfUserId &&
      allowMessageEditing &&
      message.submessages.isEmpty &&
      _withinLimit(message, editLimitSeconds);

  /// As the server decides: anything for those in
  /// `can_delete_any_message_group` (administrators by default); otherwise
  /// our own messages and our bots', if `can_delete_own_message_group`
  /// lets us, within the time limit.
  bool canDelete(Message message) {
    if (_may('can_delete_any_message_group', settings.isAdmin)) return true;
    final mine = message.senderId == selfUserId || users[message.senderId]?.botOwnerId == selfUserId;
    if (!mine || !_may('can_delete_own_message_group', true)) return false;
    return _withinLimit(message, deleteLimitSeconds);
  }

  /// Whether a group permission of the organization includes us; [fallback]
  /// when the server doesn't have it.
  bool _may(String key, bool fallback) => settings.realm.containsKey(key) ? settings.can(key) : fallback;

  /// Where a call starts, if the organization uses Jitsi Meet.
  Uri? get jitsiBase => videoChatProvider == 1 && jitsiServerUrl != null ? Uri.tryParse(jitsiServerUrl!) : null;

  final _changes = StreamController<MessageChange>.broadcast();

  /// New messages, edits, deletions, moves and reactions, as they happen.
  Stream<MessageChange> get changes => _changes.stream;

  Uri resolveUrl(String url) => api.realmUrl.resolve(url);

  /// The headers to fetch [url] with: our credentials if it is on our server.
  Map<String, String>? headersFor(Uri url) => url.originOrNull == api.realmUrl.origin ? api.authHeaders : null;

  /// The image for a custom or Zulip emoji reaction; null for a Unicode one.
  Uri? emojiImage(Reaction reaction) => switch (reaction.reactionType) {
        'realm_emoji' => realmEmoji[reaction.emojiCode] == null
            ? null
            : resolveUrl(realmEmoji[reaction.emojiCode]!),
        'zulip_extra_emoji' => resolveUrl('/static/generated/emoji/images/emoji/unicode/zulip.png'),
        _ => null,
      };

  // Users.

  User? get self => users[selfUserId];

  /// The people to list as friends: active humans other than us.
  /// (Bots, including Zulip's own like Welcome Bot, are left out.)
  List<User> get people => [
        for (final u in users.values)
          if (!u.isBot && u.isActive && u.userId != selfUserId) u,
      ];

  /// People whose accounts were deactivated, but not bots.
  List<User> get deactivatedPeople => [
        for (final u in users.values)
          if (!u.isBot && !u.isActive && u.userId != selfUserId) u,
      ];

  /// Whether everyone else in a DM is deactivated (never a DM with ourselves).
  bool onlyDeactivated(DmNarrow narrow) =>
      !(narrow.userIds.length == 1 && narrow.userIds.single == selfUserId) &&
      narrow.userIds.every((id) => users[id]?.isActive == false);

  /// Active bots we own.
  List<User> get myBots => [
        for (final u in users.values)
          if (u.isBot && u.isActive && u.botOwnerId == selfUserId) u,
      ]..sort((a, b) => a.userId.compareTo(b.userId));

  User? userByEmail(String email) {
    final lower = email.toLowerCase();
    for (final u in users.values) {
      if (u.email.toLowerCase() == lower) return u;
    }
    return null;
  }

  // DMs and unreads.

  /// DM conversations for the chats tab, the one with the newest message
  /// first.
  List<DmConversation> get dmConversations =>
      _dms.values.toList()..sort((a, b) => b.maxMessageId.compareTo(a.maxMessageId));

  // Channels.

  /// Whether we may archive the channel: organization administrators, and
  /// the channel's own administrators.  The server has the last word.
  bool canAdminister(Subscription sub) =>
      (self?.isAdmin ?? false) ||
      sub.administrators.contains(selfUserId) ||
      (sub.administrators.isEmpty && sub.creatorId == selfUserId);

  Subscription? subscriptionByName(String name) {
    final lower = name.toLowerCase();
    for (final s in subscriptions.values) {
      if (s.name.toLowerCase() == lower) return s;
    }
    return null;
  }

  /// The subscription to [name] once the server's event for it arrives.
  Future<Subscription?> waitForSubscription(String name,
      {Duration timeout = const Duration(seconds: 5)}) async {
    final found = subscriptionByName(name);
    if (found != null) return found;
    final completer = Completer<Subscription?>();
    void check() {
      final sub = subscriptionByName(name);
      if (sub != null && !completer.isCompleted) completer.complete(sub);
    }

    addListener(check);
    try {
      return await completer.future.timeout(timeout, onTimeout: () => null);
    } finally {
      removeListener(check);
    }
  }

  int unreadDmCount(DmNarrow narrow) => _unreadDms[narrow.key]?.length ?? 0;

  /// Unread DMs for the chats tab.
  int get unreadDmTotal => _unreadDms.values.fold(0, (sum, ids) => sum + ids.length);

  /// Whether [streamId] takes messages without a topic ("주제 없음"):
  /// `allow_empty_topic`, `disable_empty_topic` or `empty_topic_only`.
  String topicsPolicy(int streamId) {
    final own = subscriptions[streamId]?.topicsPolicy ?? 'inherit';
    if (own != 'inherit') return own;
    return (settings.realm['topics_policy'] as String?) ?? 'allow_empty_topic';
  }

  int unreadTopicCount(int streamId, String topic) =>
      _unreadTopics[streamId]?[topic.toLowerCase()]?.length ?? 0;

  /// Unread messages in a channel, leaving out topics we muted.
  int unreadStreamCount(int streamId) {
    var count = 0;
    for (final MapEntry(key: topic, value: ids) in (_unreadTopics[streamId] ?? const <String, Set<int>>{}).entries) {
      if (topicPolicy(streamId, topic) != TopicPolicy.muted) count += ids.length;
    }
    return count;
  }

  /// Our visibility policy for a topic, as [TopicPolicy] numbers it.
  int topicPolicy(int streamId, String topic) {
    final name = topic.toLowerCase();
    for (final t in settings.userTopics) {
      if (t['stream_id'] == streamId && (t['topic_name'] as String).toLowerCase() == name) {
        return (t['visibility_policy'] as int?) ?? TopicPolicy.none;
      }
    }
    return TopicPolicy.none;
  }

  /// Whether a topic is muted for us: muted itself, or in a muted channel
  /// unless we unmuted or followed it.
  bool isTopicMuted(int streamId, String topic) => switch (topicPolicy(streamId, topic)) {
        TopicPolicy.muted => true,
        TopicPolicy.unmuted || TopicPolicy.followed => false,
        _ => subscriptions[streamId]?.muted ?? false,
      };

  Future<void> setTopicPolicy(int streamId, String topic, int policy) =>
      api.post('user_topics', {'stream_id': streamId, 'topic': topic, 'visibility_policy': policy});

  /// What the server still counts unread in [narrow], loaded or not: a
  /// conversation opens on its newest messages, and one left unread further
  /// back would otherwise stay so (topics we muted aside, as in the counts).
  Set<int> unreadIdsIn(Narrow narrow) => switch (narrow) {
        DmNarrow() => {...?_unreadDms[narrow.key]},
        TopicNarrow(:final streamId, :final topic) => {...?_unreadTopics[streamId]?[topic.toLowerCase()]},
        ChannelNarrow(:final streamId) => {
            for (final MapEntry(key: topic, value: ids) in (_unreadTopics[streamId] ?? const <String, Set<int>>{}).entries)
              if (topicPolicy(streamId, topic) != TopicPolicy.muted) ...ids,
          },
        FilterNarrow() => const {},
      };

  /// Marks [messages] read, and with [narrow] the rest of it the server
  /// counts unread.
  Future<void> markRead(Iterable<Message> messages, {Narrow? narrow}) async {
    final ids = {
      for (final m in messages)
        if (!m.isRead) m.id,
      if (narrow != null) ...unreadIdsIn(narrow),
    };
    if (ids.isEmpty) return;
    for (final m in messages) {
      m.flags.add('read');
    }
    _removeUnread(ids);
    notifyListeners();
    try {
      await api.markRead(ids.toList()..sort());
    } on Object {
      // The server still has them unread; the next reload shows that.
    }
  }

  /// Sends [content] to [narrow].  If the network drops the request on its
  /// way (a phone moving between Wi-Fi and mobile data), it may have
  /// arrived or not: it is sent again only if it is not there, so it never
  /// arrives twice.
  Future<void> sendMessage(Narrow narrow, String content) async {
    final sentAfter = DateTime.now().subtract(const Duration(seconds: 5));
    try {
      await api.sendMessage(narrow, content);
    } on Object catch (e) {
      if (!ZulipApi.isDropped(e)) rethrow;
      await Future<void>.delayed(const Duration(seconds: 1));
      if (await _arrived(narrow, content, sentAfter)) return;
      await api.sendMessage(narrow, content);
    }
  }

  /// Whether our [content] is among [narrow]'s newest messages since [after].
  Future<bool> _arrived(Narrow narrow, String content, DateTime after) async {
    final result = await api.getMessages(narrow: narrow.toApi(), numBefore: 10, markdown: false);
    final text = content.trim();
    return result.messages.any((m) =>
        m.senderId == selfUserId &&
        m.timestamp >= after.millisecondsSinceEpoch ~/ 1000 &&
        m.content.trim() == text);
  }

  // Loading.

  void _applyInitial(Map<String, dynamic> json) {
    _queueId = json['queue_id'] as String;
    _lastEventId = json['last_event_id'] as int;
    scheduled.load(json['scheduled_messages'] as List?);

    users.clear();
    for (final u in (json['realm_users'] as List?) ?? const []) {
      final user = User.fromJson(u as Map<String, dynamic>);
      users[user.userId] = user;
    }
    for (final u in (json['realm_non_active_users'] as List?) ?? const []) {
      final user = User.fromJson(u as Map<String, dynamic>, isActive: false);
      users[user.userId] = user;
    }
    // Zulip's own bots, like Welcome Bot and Notification Bot.
    for (final u in (json['cross_realm_bots'] as List?) ?? const []) {
      final user = User.fromJson(u as Map<String, dynamic>);
      users[user.userId] = user;
    }

    realmEmoji.clear();
    _applyRealmEmoji(json['realm_emoji']);

    presence.applyInitial(json);
    settings.applyInitial(json);
    videoChatProvider = (json['realm_video_chat_provider'] as int?) ?? 0;
    maxFileUploadSizeMib = json['max_file_upload_size_mib'] as int?;
    allowMessageEditing = (json['realm_allow_message_editing'] as bool?) ?? true;
    editLimitSeconds = json['realm_message_content_edit_limit_seconds'] as int?;
    deleteLimitSeconds = json['realm_message_content_delete_limit_seconds'] as int?;
    jitsiServerUrl = (json['jitsi_server_url'] ??
        json['realm_jitsi_server_url'] ??
        json['server_jitsi_server_url']) as String?;

    subscriptions.clear();
    for (final s in (json['subscriptions'] as List?) ?? const []) {
      final sub = Subscription.fromJson(s as Map<String, dynamic>);
      subscriptions[sub.streamId] = sub;
    }

    // The server lists only the conversations of the newest DMs (about a
    // thousand messages); older ones come from [_loadDmHistory], and stay
    // when the queue is registered again.
    for (final c in (json['recent_private_conversations'] as List?) ?? const []) {
      final map = c as Map<String, dynamic>;
      final narrow =
          DmNarrow.ofParticipants((map['user_ids'] as List).cast<int>(), selfUserId);
      final id = map['max_message_id'] as int;
      final known = _dms[narrow.key];
      if (known == null) {
        _dms[narrow.key] = DmConversation(narrow, id);
      } else {
        known.maxMessageId = max(known.maxMessageId, id);
      }
    }

    _unreadDms.clear();
    _unreadTopics.clear();
    final unread = (json['unread_msgs'] as Map<String, dynamic>?) ?? const {};
    for (final pm in (unread['pms'] as List?) ?? const []) {
      final map = pm as Map<String, dynamic>;
      final other = (map['other_user_id'] ?? map['sender_id']) as int;
      final key = DmNarrow.ofParticipants([other], selfUserId).key;
      (_unreadDms[key] ??= {}).addAll((map['unread_message_ids'] as List).cast<int>());
    }
    for (final h in (unread['huddles'] as List?) ?? const []) {
      final map = h as Map<String, dynamic>;
      final ids = (map['user_ids_string'] as String).split(',').map(int.parse);
      final key = DmNarrow.ofParticipants(ids, selfUserId).key;
      (_unreadDms[key] ??= {}).addAll((map['unread_message_ids'] as List).cast<int>());
    }
    for (final s in (unread['streams'] as List?) ?? const []) {
      final map = s as Map<String, dynamic>;
      final topics = _unreadTopics[map['stream_id'] as int] ??= {};
      (topics[(map['topic'] as String).toLowerCase()] ??= {})
          .addAll((map['unread_message_ids'] as List).cast<int>());
    }
  }

  /// Fills in the DM list's preview lines from the newest DMs, then, once,
  /// goes back through older ones for conversations the server's recent
  /// list leaves out (a chatty bot fills it quickly).
  Future<void> _loadDmPreviews() async {
    try {
      final result = await api.getMessages(narrow: _allDms, numBefore: 200);
      for (final m in result.messages) {
        _noteDm(m);
      }
      if (!_disposed) notifyListeners();
      if (!result.foundOldest && result.messages.isNotEmpty && !_dmHistoryLoaded) {
        _dmHistoryLoaded = true;
        await _loadDmHistory(result.messages.map((m) => m.id).reduce(min));
      }
    } on Object {
      // The list still works without previews.
    }
  }

  static const _allDms = [
    {'operator': 'is', 'operand': 'dm'},
  ];

  bool _dmHistoryLoaded = false;

  /// Every DM conversation older than [before], a page at a time, the list
  /// growing as each page arrives.  Bounded, for an account with years of
  /// DMs: at most [_dmHistoryPages] pages.
  Future<void> _loadDmHistory(int before) async {
    var anchor = before;
    for (var page = 0; page < _dmHistoryPages && !_disposed; page++) {
      final result = await api.getMessages(narrow: _allDms, anchor: '$anchor', numBefore: 1000);
      if (result.messages.isEmpty) return;
      final known = _dms.length;
      for (final m in result.messages) {
        _noteDm(m);
      }
      if (_dms.length != known && !_disposed) notifyListeners();
      if (result.foundOldest) return;
      anchor = result.messages.map((m) => m.id).reduce(min);
    }
  }

  static const _dmHistoryPages = 30;

  Future<void> _reload() async {
    final json = await api.register();
    _applyInitial(json);
    _generation++;
    notifyListeners();
    await _loadDmPreviews();
  }

  /// Waits for events and applies them, for as long as the store lives.
  ///
  /// After a failure the next request is made with `dont_block`, so that
  /// we learn at once that the connection is back instead of waiting for
  /// the server's next heartbeat, about a minute later.
  Future<void> _poll() async {
    var failures = 0;
    var dontBlock = false;
    while (!_disposed) {
      try {
        final events = await api.getEvents(_queueId, _lastEventId, dontBlock: dontBlock);
        if (_disposed) return;
        failures = 0;
        dontBlock = false;
        _setConnected(true);
        for (final event in events) {
          _lastEventId = max(_lastEventId, event['id'] as int);
          _handleEvent(event);
        }
        continue;
      } on ZulipApiException catch (e) {
        if (_disposed) return;
        if (e.code == 'BAD_EVENT_QUEUE_ID') {
          // The server dropped our queue, e.g. after the app slept: start over.
          try {
            await _reload();
            failures = 0;
            dontBlock = false;
            _setConnected(true);
            continue;
          } on Object catch (e) {
            debugPrint('ZulipStore: reload failed: $e');
          }
        } else if (e.httpStatus == 401) {
          onUnauthorized?.call();
          return;
        } else {
          debugPrint('ZulipStore: events: ${e.code} ${e.message}');
        }
      } on Object catch (e) {
        if (_disposed) return;
        if (_woken) {
          // We dropped the request ourselves, on coming back to the foreground.
          _woken = false;
          dontBlock = true;
          continue;
        }
        debugPrint('ZulipStore: events: $e');
      }
      failures++;
      dontBlock = true;
      // A dropped connection is common and the first retry usually works,
      // so say we are reconnecting only if that fails too.
      if (failures > 1) _setConnected(false);
      await _sleep(failures == 1
          ? const Duration(milliseconds: 300)
          : Duration(seconds: min(1 << (failures - 2), 30)));
    }
  }

  Completer<void>? _wakeup;
  bool _woken = false;

  Future<void> _sleep(Duration duration) async {
    final wakeup = _wakeup = Completer<void>();
    await Future.any([Future<void>.delayed(duration), wakeup.future]);
    _wakeup = null;
  }

  /// On coming back to the foreground the poll in flight may be on a
  /// connection that died while we slept: drop it and ask again now.
  void _wake() {
    if (_disposed) return;
    final sleeping = _wakeup;
    if (sleeping != null) {
      if (!sleeping.isCompleted) sleeping.complete();
      return;
    }
    _woken = true;
    api.abortPoll();
  }

  /// Retries right away, e.g. when the user taps the reconnecting banner.
  void retryNow() => _wake();

  void _setConnected(bool value) {
    if (_connected == value) return;
    _connected = value;
    notifyListeners();
  }

  // Events.

  void _handleEvent(Map<String, dynamic> event) {
    settings.handleEvent(event);
    switch (event['type']) {
      case 'user_topic':
        // A topic muted or followed: its unread counts and icons change.
        notifyListeners();
      case 'message':
        final flags = (event['flags'] as List?)?.cast<String>();
        _addMessage(Message.fromJson(event['message'] as Map<String, dynamic>, flags: flags));
      case 'update_message_flags':
        final flag = event['flag'] as String?;
        final on = event['op'] == 'add';
        final ids = ((event['messages'] as List?) ?? const []).cast<int>().toSet();
        if (flag == null) return;
        if (flag != 'read') {
          _changes.add(FlagChanged(ids, flag, on: on));
          return;
        }
        if (!on) {
          // Marked unread again: back into the counts, by where each one is.
          _addUnread(event['message_details']);
          _changes.add(FlagChanged(ids, flag, on: false));
          notifyListeners();
          return;
        }
        if (event['all'] == true) {
          _unreadDms.clear();
          _unreadTopics.clear();
        } else {
          _removeUnread(ids);
        }
        _changes.add(FlagChanged(ids, flag, on: true));
        notifyListeners();
      case 'update_message':
        _handleUpdateMessage(event);
      case 'delete_message':
        final ids = {
          ...((event['message_ids'] as List?)?.cast<int>() ?? const <int>[]),
          if (event['message_id'] is int) event['message_id'] as int,
        };
        _removeUnread(ids);
        for (final c in _dms.values) {
          if (c.last != null && ids.contains(c.last!.id)) c.last = null;
        }
        _changes.add(MessagesDeleted(ids));
        notifyListeners();
      case 'reaction':
        final op = event['op'];
        if (op != 'add' && op != 'remove') return;
        final reaction = Reaction.fromJson(event);
        final messageId = event['message_id'] as int;
        for (final c in _dms.values) {
          if (c.last?.id == messageId) _applyReaction(c.last!, reaction, added: op == 'add');
        }
        _changes.add(ReactionChanged(messageId, reaction, added: op == 'add'));
      case 'realm_user':
        _handleUserEvent(event);
      case 'subscription':
        _handleSubscriptionEvent(event);
      case 'typing':
        if (settings.user['receives_typing_notifications'] != false) typing.handleEvent(event);
      case 'stream':
        _handleStreamEvent(event);
      case 'realm_emoji':
        realmEmoji.clear();
        _applyRealmEmoji(event['realm_emoji']);
        notifyListeners();
      case 'submessage':
        final submessage = Submessage.fromJson(event);
        final messageId = event['message_id'] as int;
        for (final c in _dms.values) {
          if (c.last?.id == messageId) c.last!.submessages = [...c.last!.submessages, submessage];
        }
        _changes.add(SubmessageAdded(messageId, submessage));
      case 'realm':
        _handleRealmEvent(event);
      case 'presence':
        presence.handleEvent(event);
      case 'scheduled_messages':
        scheduled.handleEvent(event);
    }
  }

  void _handleRealmEvent(Map<String, dynamic> event) {
    final Map<String, dynamic> changes = switch (event['op']) {
      'update' => {event['property'] as String: event['value']},
      'update_dict' => (event['data'] as Map<String, dynamic>?) ?? const {},
      _ => const {},
    };
    if (changes['video_chat_provider'] case final int provider) videoChatProvider = provider;
    if (changes['allow_message_editing'] case final bool allow) allowMessageEditing = allow;
    if (changes.containsKey('message_content_edit_limit_seconds')) {
      editLimitSeconds = changes['message_content_edit_limit_seconds'] as int?;
    }
    if (changes.containsKey('message_content_delete_limit_seconds')) {
      deleteLimitSeconds = changes['message_content_delete_limit_seconds'] as int?;
    }
    if (changes.containsKey('jitsi_server_url')) {
      // null means the server's default, which we no longer know; keep ours.
      if (changes['jitsi_server_url'] case final String url) jitsiServerUrl = url;
    }
    notifyListeners();
  }

  void _handleStreamEvent(Map<String, dynamic> event) {
    switch (event['op']) {
      case 'delete':
        for (final s in (event['streams'] as List?) ?? const []) {
          final id = (s as Map)['stream_id'] as int;
          subscriptions.remove(id);
          _unreadTopics.remove(id);
        }
      case 'update':
        final id = event['stream_id'] as int;
        final old = subscriptions[id];
        final property = event['property'] as String;
        if (old == null) {
          // Unarchived: we dropped it when it was archived, and the server
          // sends no subscription for it again, so we ask whether we are in it.
          if (property == 'is_archived' && event['value'] == false) unawaited(_restoreSubscriptions());
          return;
        }
        if (property == 'is_archived' && event['value'] == true) {
          subscriptions.remove(id);
          _unreadTopics.remove(id);
        } else {
          var sub = old.withProperty(property, event['value']);
          if (event['rendered_description'] is String) {
            sub = sub.withProperty('rendered_description', event['rendered_description']);
          }
          subscriptions[id] = sub;
        }
      default:
        return;
    }
    notifyListeners();
  }

  /// Adds the channels we are subscribed to that we do not list (an
  /// unarchived one).
  Future<void> _restoreSubscriptions() async {
    final List<Map<String, dynamic>> list;
    try {
      list = await api.getSubscriptions();
    } on Object {
      return;
    }
    if (_disposed) return;
    var added = false;
    for (final json in list) {
      final sub = Subscription.fromJson(json);
      if (subscriptions.containsKey(sub.streamId) || json['is_archived'] == true) continue;
      subscriptions[sub.streamId] = sub;
      added = true;
    }
    if (added) notifyListeners();
  }

  void _applyRealmEmoji(Object? json) {
    customEmoji.clear();
    if (json is! Map) return;
    for (final MapEntry(:key, :value) in json.entries) {
      final url = (value as Map)['source_url'];
      if (url is! String) continue;
      realmEmoji['$key'] = url;
      if (value['deactivated'] != true && value['name'] is String) {
        customEmoji.add(CustomEmoji(id: '$key', name: value['name'] as String, url: url));
      }
    }
    customEmoji.sort((a, b) => a.name.compareTo(b.name));
  }

  void _handleUpdateMessage(Map<String, dynamic> event) {
    final content = event['rendered_content'];
    final messageId = event['message_id'];
    if (content is String && messageId is int) {
      for (final c in _dms.values) {
        if (c.last?.id == messageId) {
          c.last!
            ..content = content
            ..edited = event['rendering_only'] != true || c.last!.edited;
        }
      }
      _changes.add(MessageEdited(messageId, content));
    }

    final newStreamId = event['new_stream_id'] as int?;
    final newTopic = event['subject'] as String?;
    final oldStreamId = event['stream_id'] as int?;
    final oldTopic = event['orig_subject'] as String?;
    if (oldStreamId != null && (newStreamId != null || newTopic != null)) {
      final ids = (event['message_ids'] as List).cast<int>().toSet();
      final toStream = newStreamId ?? oldStreamId;
      final toTopic = newTopic ?? oldTopic ?? '';
      final from = _unreadTopics[oldStreamId]?[(oldTopic ?? '').toLowerCase()];
      if (from != null) {
        final moved = from.intersection(ids);
        if (moved.isNotEmpty) {
          _removeUnread(moved);
          ((_unreadTopics[toStream] ??= {})[toTopic.toLowerCase()] ??= {}).addAll(moved);
        }
      }
      _changes.add(MessagesMoved(ids, streamId: toStream, topic: toTopic));
    }
    notifyListeners();
  }

  /// Applies a reaction event to our copy of a message.
  static void applyReaction(Message message, Reaction reaction, {required bool added}) =>
      _applyReaction(message, reaction, added: added);

  static void _applyReaction(Message message, Reaction reaction, {required bool added}) {
    message.reactions
        .removeWhere((r) => r.key == reaction.key && r.userId == reaction.userId);
    if (added) message.reactions.add(reaction);
  }

  /// Adds our reaction, or takes it back if it is there.
  Future<void> toggleReaction(Message message, Reaction reaction) async {
    final mine = message.reactions
        .any((r) => r.key == reaction.key && r.userId == selfUserId);
    if (mine) {
      await api.removeReaction(message.id, reaction);
    } else {
      await api.addReaction(message.id, reaction);
    }
  }

  void _handleUserEvent(Map<String, dynamic> event) {
    final person = event['person'] as Map<String, dynamic>?;
    if (person == null) return;
    switch (event['op']) {
      case 'add':
        final user = User.fromJson(person);
        users[user.userId] = user;
      case 'remove':
        final old = users[person['user_id'] as int];
        if (old == null) return;
        users[old.userId] = old.copyWith(isActive: false);
      case 'update':
        final id = person['user_id'] as int;
        final old = users[id];
        if (old == null) return;
        users[id] = old.copyWith(
          fullName: person['full_name'] as String?,
          avatarUrl: person['avatar_url'] as String?,
          email: person['new_email'] as String?,
          isActive: person['is_active'] as bool?,
          role: person['role'] as int?,
          setDeliveryEmail: person.containsKey('delivery_email'),
          deliveryEmail: person['delivery_email'] as String?,
        );
      default:
        return;
    }
    notifyListeners();
  }

  void _handleSubscriptionEvent(Map<String, dynamic> event) {
    switch (event['op']) {
      case 'add':
        for (final s in event['subscriptions'] as List) {
          final sub = Subscription.fromJson(s as Map<String, dynamic>);
          subscriptions[sub.streamId] = sub;
        }
      case 'remove':
        for (final s in event['subscriptions'] as List) {
          subscriptions.remove((s as Map)['stream_id']);
        }
      case 'update':
        final id = event['stream_id'] as int;
        final old = subscriptions[id];
        if (old == null) return;
        var sub = old.withProperty(event['property'] as String, event['value']);
        if (event['rendered_description'] is String) {
          sub = sub.withProperty('rendered_description', event['rendered_description']);
        }
        subscriptions[id] = sub;
      default:
        return;
    }
    notifyListeners();
  }

  void _addMessage(Message message) {
    if (message.isDm) {
      _noteDm(message);
      if (!message.isRead && message.senderId != selfUserId) {
        (_unreadDms[DmNarrow.ofMessage(message, selfUserId).key] ??= {}).add(message.id);
      }
    } else if (message.streamId != null && !message.isRead && message.senderId != selfUserId) {
      final topics = _unreadTopics[message.streamId!] ??= {};
      (topics[message.topic!.toLowerCase()] ??= {}).add(message.id);
    }
    typing.noteMessage(message);
    if (message.streamId case final id?) channelActivity.note(id, message.time);
    _changes.add(MessageAdded(message));
    notifyListeners();
  }

  void _noteDm(Message message) {
    final narrow = DmNarrow.ofMessage(message, selfUserId);
    final conversation = _dms[narrow.key] ??= DmConversation(narrow, message.id);
    conversation.maxMessageId = max(conversation.maxMessageId, message.id);
    if (conversation.last == null || conversation.last!.id < message.id) {
      conversation.last = message;
    }
  }

  /// Messages marked unread, from an event's `message_details`.
  void _addUnread(Object? details) {
    if (details is! Map) return;
    for (final MapEntry(:key, :value) in details.entries) {
      final id = int.tryParse('$key');
      if (id == null || value is! Map) continue;
      if (value['type'] == 'private') {
        final users = ((value['user_ids'] as List?) ?? const []).cast<int>();
        (_unreadDms[DmNarrow.ofParticipants(users, selfUserId).key] ??= {}).add(id);
      } else if (value['stream_id'] case final int streamId) {
        final topic = ((value['topic'] as String?) ?? '').toLowerCase();
        ((_unreadTopics[streamId] ??= {})[topic] ??= {}).add(id);
      }
    }
  }

  void _removeUnread(Set<int> ids) {
    for (final set in _unreadDms.values) {
      set.removeAll(ids);
    }
    _unreadDms.removeWhere((_, set) => set.isEmpty);
    for (final topics in _unreadTopics.values) {
      for (final set in topics.values) {
        set.removeAll(ids);
      }
      topics.removeWhere((_, set) => set.isEmpty);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    presence.dispose();
    scheduled.dispose();
    settings.dispose();
    typingNotifier.stop();
    typing.dispose();
    channelActivity.dispose();
    _wakeup?.complete();
    _changes.close();
    api.close();
    super.dispose();
  }
}

/// Gives widgets below it the [ZulipStore], rebuilding them when it changes.
///
/// It sits above the app's navigator, so every route can reach the store.
/// Between accounts there is no store, and the navigator is rebuilt.
/// How a user sees a topic (Zulip's `visibility_policy`).
abstract final class TopicPolicy {
  static const none = 0;
  static const muted = 1;
  static const unmuted = 2;
  static const followed = 3;
}

class StoreScope extends InheritedNotifier<ZulipStore> {
  const StoreScope({super.key, required ZulipStore? store, required super.child})
      : super(notifier: store);

  static ZulipStore of(BuildContext context) {
    final store = maybeOf(context);
    assert(store != null, 'No ZulipStore: StoreScope.of used outside a logged-in session');
    return store!;
  }

  static ZulipStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()?.notifier;
}
