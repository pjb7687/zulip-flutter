import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../api/zulip_api.dart';

/// Who is typing where, from Zulip's typing events.
///
/// Senders repeat "start" every few seconds while they type; one we have
/// not heard from in [expiry] has stopped, even if their "stop" got lost.
class TypingStatus extends ChangeNotifier {
  TypingStatus({required this.selfUserId});

  final int selfUserId;

  static const expiry = Duration(seconds: 15);

  /// User IDs and their expiry timers, by place: `dm:<key>` or
  /// `topic:<channel ID>:<topic in lower case>`.
  final Map<String, Map<int, Timer>> _typists = {};

  static String _dmKey(DmNarrow narrow) => 'dm:${narrow.key}';
  static String _topicKey(int streamId, String topic) => 'topic:$streamId:${topic.toLowerCase()}';

  /// The people typing in [narrow], earliest first.
  List<int> typistsIn(Narrow narrow) {
    switch (narrow) {
      case DmNarrow():
        return _typists[_dmKey(narrow)]?.keys.toList() ?? const [];
      case TopicNarrow(:final streamId, :final topic):
        return _typists[_topicKey(streamId, topic)]?.keys.toList() ?? const [];
      case ChannelNarrow(:final streamId):
        final prefix = 'topic:$streamId:';
        return {
          for (final MapEntry(:key, :value) in _typists.entries)
            if (key.startsWith(prefix)) ...value.keys,
        }.toList();
      case FilterNarrow():
        return const [];
    }
  }

  void handleEvent(Map<String, dynamic> event) {
    final sender = (event['sender'] as Map?)?['user_id'] as int?;
    if (sender == null || sender == selfUserId) return;
    final String place;
    if (event['message_type'] == 'stream') {
      final streamId = event['stream_id'] as int?;
      if (streamId == null) return;
      place = _topicKey(streamId, (event['topic'] as String?) ?? '');
    } else {
      final ids = [
        for (final r in (event['recipients'] as List?) ?? const []) (r as Map)['user_id'] as int,
      ];
      place = _dmKey(DmNarrow.ofParticipants(ids, selfUserId));
    }
    switch (event['op']) {
      case 'start':
        final typists = _typists[place] ??= {};
        final known = typists.containsKey(sender);
        typists[sender]?.cancel();
        typists[sender] = Timer(expiry, () => _remove(place, sender));
        if (!known) notifyListeners();
      case 'stop':
        _remove(place, sender);
    }
  }

  /// A message from someone means they are done typing it.
  void noteMessage(Message message) {
    final place = message.isDm
        ? _dmKey(DmNarrow.ofMessage(message, selfUserId))
        : _topicKey(message.streamId!, message.topic ?? '');
    _remove(place, message.senderId);
  }

  void _remove(String place, int userId) {
    final typists = _typists[place];
    final timer = typists?.remove(userId);
    if (timer == null) return;
    timer.cancel();
    if (typists!.isEmpty) _typists.remove(place);
    notifyListeners();
  }

  @override
  void dispose() {
    for (final typists in _typists.values) {
      for (final timer in typists.values) {
        timer.cancel();
      }
    }
    super.dispose();
  }
}

/// Tells the server when we type, the way Zulip's own clients do: "start"
/// when typing begins and again every [_repeat] while it goes on, and
/// "stop" after [_idle] without a keystroke, or when the message is sent.
class TypingNotifier {
  TypingNotifier(this._api);

  final ZulipApi _api;

  /// Whether the user lets others see them typing there (their Zulip
  /// privacy settings); null allows everywhere.
  bool Function(Narrow target)? allow;

  static const _repeat = Duration(seconds: 10);
  static const _idle = Duration(seconds: 5);

  TopicNarrow? _topicTarget;
  DmNarrow? _dmTarget;
  DateTime? _lastStart;
  Timer? _idleTimer;

  bool _same(Narrow a, Narrow? b) => a == b;

  /// Called on each change to the compose box, with where it would send to.
  void keystroke(Narrow target) {
    if (allow?.call(target) == false) return;
    final current = _dmTarget ?? _topicTarget;
    if (current != null && !_same(target, current)) stop();
    if (target is DmNarrow) {
      _dmTarget = target;
    } else if (target is TopicNarrow) {
      _topicTarget = target;
    } else {
      return;
    }
    final now = DateTime.now();
    if (_lastStart == null || now.difference(_lastStart!) >= _repeat) {
      _lastStart = now;
      _send('start', target);
    }
    _idleTimer?.cancel();
    _idleTimer = Timer(_idle, stop);
  }

  void stop() {
    _idleTimer?.cancel();
    _idleTimer = null;
    final target = _dmTarget ?? _topicTarget;
    _dmTarget = null;
    _topicTarget = null;
    if (target != null && _lastStart != null) _send('stop', target);
    _lastStart = null;
  }

  void _send(String op, Narrow target) {
    // Typing notices are a courtesy; a lost one does no harm.  (Not
    // catchError: the request's future holds a Map, which null is not.)
    _api.setTypingStatus(op, target).then<void>((_) {}, onError: (Object _) {});
  }
}
