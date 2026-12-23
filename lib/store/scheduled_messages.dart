import 'package:flutter/foundation.dart';

import '../api/models.dart';

/// A message the server will send later.
class ScheduledMessage {
  const ScheduledMessage({
    required this.id,
    required this.narrow,
    required this.content,
    required this.renderedContent,
    required this.deliverAt,
    required this.failed,
  });

  final int id;

  /// Where it goes: a [TopicNarrow] or a [DmNarrow].
  final Narrow narrow;

  /// The Markdown source, for editing.
  final String content;
  final String renderedContent;
  final DateTime deliverAt;

  /// Whether the server tried to send it and could not.
  final bool failed;

  factory ScheduledMessage.fromJson(Map<String, dynamic> json) => ScheduledMessage(
        id: json['scheduled_message_id'] as int,
        narrow: json['type'] == 'stream'
            ? TopicNarrow(json['to'] as int, (json['topic'] as String?) ?? '')
            // For a DM, the recipients without ourselves (but for a DM with
            // ourselves): the same IDs a DmNarrow holds.
            : DmNarrow((json['to'] as List).cast<int>()),
        content: (json['content'] as String?) ?? '',
        renderedContent: (json['rendered_content'] as String?) ?? '',
        deliverAt: DateTime.fromMillisecondsSinceEpoch((json['scheduled_delivery_timestamp'] as int) * 1000),
        failed: json['failed'] == true,
      );

  /// Whether it goes to the conversation [narrow] shows; for a whole
  /// channel, to any of its topics.
  bool isIn(Narrow narrow) => switch ((narrow, this.narrow)) {
        (ChannelNarrow(:final streamId), TopicNarrow(streamId: final to)) => streamId == to,
        (TopicNarrow(:final streamId, :final topic), TopicNarrow(streamId: final to, topic: final toTopic)) =>
          streamId == to && topic.toLowerCase() == toTopic.toLowerCase(),
        (DmNarrow(:final key), DmNarrow(key: final toKey)) => key == toKey,
        _ => false,
      };
}

/// The user's scheduled messages, soonest first, kept up to date from
/// `scheduled_messages` events.
class ScheduledMessages extends ChangeNotifier {
  final List<ScheduledMessage> _messages = [];

  List<ScheduledMessage> get all => List.unmodifiable(_messages);

  List<ScheduledMessage> inNarrow(Narrow narrow) => [
        for (final m in _messages)
          if (m.isIn(narrow)) m,
      ];

  void load(List<dynamic>? json) {
    _messages
      ..clear()
      ..addAll([for (final m in json ?? const []) ScheduledMessage.fromJson(m as Map<String, dynamic>)]);
    _sort();
    notifyListeners();
  }

  void handleEvent(Map<String, dynamic> event) {
    switch (event['op']) {
      case 'add':
        for (final m in (event['scheduled_messages'] as List?) ?? const []) {
          final message = ScheduledMessage.fromJson(m as Map<String, dynamic>);
          _messages
            ..removeWhere((e) => e.id == message.id)
            ..add(message);
        }
      case 'update':
        final message = ScheduledMessage.fromJson(event['scheduled_message'] as Map<String, dynamic>);
        final i = _messages.indexWhere((e) => e.id == message.id);
        if (i < 0) {
          _messages.add(message);
        } else {
          _messages[i] = message;
        }
      case 'remove':
        _messages.removeWhere((e) => e.id == event['scheduled_message_id']);
      default:
        return;
    }
    _sort();
    notifyListeners();
  }

  void _sort() => _messages.sort((a, b) => a.deliverAt.compareTo(b.deliverAt));
}
