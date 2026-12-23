import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import 'store.dart';

/// The starred messages of one conversation, newest first, for the bar at
/// the top of it: fetched when it opens and again when a star changes.
class StarredMessages extends ChangeNotifier {
  StarredMessages(this.store, this.narrow) {
    _subscription = store.changes.listen(_onChange);
    _fetch();
  }

  final ZulipStore store;
  final Narrow narrow;
  final List<Message> messages = [];

  late final StreamSubscription<MessageChange> _subscription;
  bool _disposed = false;
  int _fetching = 0;

  Future<void> _fetch() async {
    final run = ++_fetching;
    try {
      final result = await store.api.getMessages(
        narrow: [...narrow.toApi(), {'operator': 'is', 'operand': 'starred'}],
        numBefore: 100,
      );
      if (_disposed || run != _fetching) return;
      messages
        ..clear()
        ..addAll(result.messages.reversed);
      notifyListeners();
    } on Object {
      // The next change of a star tries again.
    }
  }

  void _onChange(MessageChange change) {
    switch (change) {
      case FlagChanged(flag: 'starred'):
      case MessagesMoved():
        _fetch();
      case MessageEdited(:final messageId, :final content):
        for (final m in messages) {
          if (m.id == messageId) {
            m
              ..content = content
              ..edited = true;
            notifyListeners();
          }
        }
      case MessagesDeleted(:final messageIds):
        final before = messages.length;
        messages.removeWhere((m) => messageIds.contains(m.id));
        if (messages.length != before) notifyListeners();
      default:
        return;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription.cancel();
    super.dispose();
  }
}
