import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../notifications/notifications.dart';
import 'store.dart';

/// The messages of one [Narrow], oldest first, kept up to date.
class MessageListModel extends ChangeNotifier {
  // ignore: prefer_initializing_formals (the field is private; the parameter is not)
  MessageListModel(this.store, this.narrow, {bool active = true, int? focus}) : _active = active {
    // What to show first, before anything is marked read: the message asked
    // for (a search result), or the first the server counts unread.
    if (focus != null) {
      target = focus;
      highlight = {focus};
    } else if (!(narrow is FilterNarrow && (narrow as FilterNarrow).isSearch)) {
      final unread = store.unreadIdsIn(narrow);
      if (unread.isNotEmpty) {
        target = unread.reduce((a, b) => a < b ? a : b);
        highlight = unread;
      }
    }
    _subscription = store.changes.listen(_onChange);
    _generation = store.generation;
    store.addListener(_onStoreChanged);
    if (active) Notifications.showingConversation(narrow, true);
    // What came while the app was away is marked read once the person is back.
    _lifecycle = AppLifecycleListener(onResume: _markRead);
    fetchInitial();
  }

  late final AppLifecycleListener _lifecycle;

  final ZulipStore store;
  final Narrow narrow;

  final List<Message> messages = [];
  bool loading = true;
  bool fetchingOlder = false;
  bool haveOldest = false;
  Object? error;

  /// The message to bring into view once loaded, and those to light up
  /// there; [target] is null once the view has gone to it.
  int? target;
  Set<int> highlight = const {};

  /// How far back the first load goes to reach [target]: pages of
  /// [_targetPage], at most [_targetPages] of them.
  static const _targetPage = 1000;
  static const _targetPages = 5;

  late final StreamSubscription<MessageChange> _subscription;
  late int _generation;
  bool _disposed = false;

  /// Whether the list is on screen; only then are its messages marked read.
  bool get active => _active;
  bool _active;
  set active(bool value) {
    if (_active == value) return;
    _active = value;
    Notifications.showingConversation(narrow, value);
    _markRead();
  }

  Future<void> fetchInitial() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final result = await store.api.getMessages(narrow: narrow.toApi());
      if (_disposed) return;
      messages
        ..clear()
        ..addAll(result.messages);
      haveOldest = result.foundOldest;
      await _reachTarget();
      if (_disposed) return;
    } on Object catch (e) {
      if (_disposed) return;
      error = e;
    }
    loading = false;
    notifyListeners();
    _markRead();
  }

  /// Loads older messages until [target] is among them, as far as
  /// [_targetPages] pages back.  Not reached (deleted, or further back):
  /// the oldest message to light up that is loaded, or none.
  Future<void> _reachTarget() async {
    final wanted = target;
    if (wanted == null) return;
    for (var page = 0;
        page < _targetPages && messages.isNotEmpty && messages.first.id > wanted && !haveOldest;
        page++) {
      final oldest = messages.first.id;
      final result =
          await store.api.getMessages(narrow: narrow.toApi(), anchor: '$oldest', numBefore: _targetPage);
      if (_disposed) return;
      messages.insertAll(0, result.messages.where((m) => m.id < oldest));
      haveOldest = result.foundOldest;
    }
    if (!messages.any((m) => m.id == wanted)) {
      final loaded = [for (final m in messages) if (highlight.contains(m.id)) m.id];
      target = loaded.isEmpty ? null : loaded.first;
    }
  }

  Future<void> fetchOlder() async {
    if (loading || fetchingOlder || haveOldest || messages.isEmpty) return;
    fetchingOlder = true;
    notifyListeners();
    try {
      final oldest = messages.first.id;
      final result = await store.api.getMessages(narrow: narrow.toApi(), anchor: '$oldest');
      if (_disposed) return;
      messages.insertAll(0, result.messages.where((m) => m.id < oldest));
      haveOldest = result.foundOldest;
    } on Object {
      // Scrolling up again retries.
    }
    fetchingOlder = false;
    notifyListeners();
  }

  void _onChange(MessageChange change) {
    if (loading) return;
    switch (change) {
      case MessageAdded(:final message):
        if (!narrow.contains(message, store.selfUserId)) return;
        if (messages.isNotEmpty && messages.last.id >= message.id) return;
        messages.add(message);
        notifyListeners();
        _markRead();
      case MessageEdited(:final messageId, :final content):
        final message = _find(messageId);
        if (message == null) return;
        message
          ..content = content
          ..edited = true;
        notifyListeners();
      case MessagesDeleted(:final messageIds):
        final before = messages.length;
        messages.removeWhere((m) => messageIds.contains(m.id));
        if (messages.length != before) notifyListeners();
      case MessagesMoved(:final messageIds, :final streamId, :final topic):
        final hereNow = switch (narrow) {
          TopicNarrow(streamId: final s, topic: final t) =>
            s == streamId && t.toLowerCase() == topic.toLowerCase(),
          ChannelNarrow(streamId: final s) => s == streamId,
          DmNarrow() || FilterNarrow() => false,
        };
        if (hereNow || messages.any((m) => messageIds.contains(m.id))) fetchInitial();
      case SubmessageAdded(:final messageId, :final submessage):
        final message = _find(messageId);
        if (message == null) return;
        message.submessages = [...message.submessages, submessage];
        notifyListeners();
      case FlagChanged(:final messageIds, :final flag, :final on):
        var changed = false;
        for (final m in messages) {
          if (!messageIds.contains(m.id)) continue;
          changed |= on ? m.flags.add(flag) : m.flags.remove(flag);
        }
        if (changed) notifyListeners();
      case ReactionChanged(:final messageId, :final reaction, :final added):
        final message = _find(messageId);
        if (message == null) return;
        ZulipStore.applyReaction(message, reaction, added: added);
        notifyListeners();
    }
  }

  Message? _find(int id) {
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].id == id) return messages[i];
    }
    return null;
  }

  void _onStoreChanged() {
    if (store.generation != _generation) {
      _generation = store.generation;
      fetchInitial();
    }
  }

  /// Marked unread from here: nothing is marked read again while this
  /// conversation stays open.
  bool readHeld = false;

  /// Read only while the person can see it: with the app in the background
  /// (the phone locked on this conversation, say) a message that arrives is
  /// left unread, so its notification stays instead of going away at once.
  /// Opened, the whole conversation is read, not only the newest messages
  /// loaded here.  Search results mark nothing read: they are found
  /// messages, not a conversation being read.
  void _markRead() {
    if (!_active || loading || readHeld || _disposed) return;
    if (narrow case FilterNarrow(isSearch: true)) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    store.markRead(messages, narrow: narrow);
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle.dispose();
    if (_active) Notifications.showingConversation(narrow, false);
    _subscription.cancel();
    store.removeListener(_onStoreChanged);
    super.dispose();
  }
}
