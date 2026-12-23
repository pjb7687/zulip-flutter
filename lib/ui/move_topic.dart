import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'common.dart';
import 'theme.dart';

/// Which of the topic's messages a move takes.
enum MoveScope { one, range, all }

/// What the sheet decided: where to, and which messages.
typedef _Move = ({String target, MoveScope scope, List<int> ids, bool toEnd});

/// Moves a topic's messages to another topic of the channel.  Picking a
/// topic that already exists merges the two.  Besides the whole topic,
/// a range can be moved: from a first message to a last one.  From a
/// message, it can be moved alone, or start the range.
Future<void> moveTopic(
  BuildContext context, {
  required int streamId,
  required String topic,
  int? messageId,
}) async {
  final store = StoreScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final move = await showSheet<_Move>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => StoreScope(
      store: store,
      child: _MoveSheet(streamId: streamId, topic: topic, messageId: messageId),
    ),
  );
  if (move == null || move.ids.isEmpty || !context.mounted) return;
  final label = topicLabel(context, move.target);
  try {
    final api = store.api;
    switch (move.scope) {
      case MoveScope.all:
        await api.moveMessages(move.ids.first, topic: move.target, propagateMode: 'change_all');
      case MoveScope.one:
        await api.moveMessages(move.ids.single, topic: move.target, propagateMode: 'change_one');
      case MoveScope.range when move.toEnd:
        // Up to the newest message: the server moves the rest in one go.
        await api.moveMessages(move.ids.first, topic: move.target, propagateMode: 'change_later');
      case MoveScope.range:
        // The server has no "up to this one", so one message at a time,
        // without a notice for each.
        messenger.showSnackBar(SnackBar(content: Text(l10n.moveProgress(move.ids.length))));
        for (final id in move.ids) {
          await api.moveMessages(id, topic: move.target, propagateMode: 'change_one', notify: false);
        }
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.moveDone(label))));
  } on Object catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
  }
}

class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.streamId, required this.topic, this.messageId});

  final int streamId;
  final String topic;
  final int? messageId;

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  final _controller = TextEditingController();
  late MoveScope _scope = widget.messageId != null ? MoveScope.one : MoveScope.all;
  List<Topic>? _topics;

  /// The topic's messages, oldest first, to pick a range from.
  List<Message>? _messages;
  int? _start;
  int? _end;

  /// The topic picked from the list: it may be the unnamed one, which
  /// the field shows by its label.
  String? _picked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_topics == null) _load(StoreScope.of(context));
  }

  Future<void> _load(ZulipStore store) async {
    _topics = const [];
    try {
      final topics = await store.api.getTopics(widget.streamId);
      topics.sort((a, b) => b.maxId.compareTo(a.maxId));
      if (mounted) setState(() => _topics = topics);
    } on Object {
      // A new topic can still be typed.
    }
    try {
      final result = await store.api
          .getMessages(narrow: TopicNarrow(widget.streamId, widget.topic).toApi(), numBefore: 1000);
      final messages = result.messages..sort((a, b) => a.id.compareTo(b.id));
      if (!mounted) return;
      setState(() {
        _messages = messages;
        if (messages.isNotEmpty) {
          _start = widget.messageId ?? messages.first.id;
          _end = messages.last.id;
        }
      });
    } on Object {
      if (mounted) setState(() => _messages = const []);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _target => _picked ?? _controller.text.trim();

  bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  List<int> get _ids {
    final messages = _messages ?? const <Message>[];
    return switch (_scope) {
      MoveScope.one => [?widget.messageId],
      MoveScope.all => [if (widget.messageId case final id?) id else if (messages.isNotEmpty) messages.last.id],
      MoveScope.range => [
          for (final m in messages)
            if (_start != null && _end != null && m.id >= _start! && m.id <= _end!) m.id,
        ],
    };
  }

  Future<void> _pick({required bool start}) async {
    final messages = _messages;
    if (messages == null || messages.isEmpty) return;
    final id = await showSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MessagePicker(
        messages: messages,
        selected: start ? _start : _end,
        title: start ? context.l10n.moveRangeStart : context.l10n.moveRangeEnd,
      ),
    );
    if (id == null || !mounted) return;
    setState(() {
      if (start) {
        _start = id;
      } else {
        _end = id;
      }
      // Picked the wrong way round: the range is still what was meant.
      if (_start! > _end!) {
        final first = _end;
        _end = _start;
        _start = first;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final target = _target;
    final ids = _ids;
    final valid = (_picked != null || target.isNotEmpty) && !_same(target, widget.topic) && ids.isNotEmpty;
    final merge = valid && (_topics ?? const []).any((t) => _same(t.name, target));
    final typed = _controller.text.trim().toLowerCase();
    final others = [
      for (final t in _topics ?? const <Topic>[])
        if (!_same(t.name, widget.topic) &&
            (_picked != null || typed.isEmpty || topicLabel(context, t.name).toLowerCase().contains(typed)))
          t,
    ];
    final messages = _messages ?? const <Message>[];
    Message? byId(int? id) => id == null ? null : messages.where((m) => m.id == id).firstOrNull;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(l10n.moveTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          l10n.moveFrom(topicLabel(context, widget.topic)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium!.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: 14),
        SegmentedButton<MoveScope>(
          showSelectedIcon: false,
          segments: [
            if (widget.messageId != null) ButtonSegment(value: MoveScope.one, label: Text(l10n.moveScopeOne)),
            ButtonSegment(value: MoveScope.range, label: Text(l10n.moveScopeRange)),
            ButtonSegment(value: MoveScope.all, label: Text(l10n.moveScopeAll)),
          ],
          selected: {_scope},
          onSelectionChanged: (s) => setState(() => _scope = s.single),
        ),
        if (_scope == MoveScope.range) ...[
          const SizedBox(height: 10),
          if (_messages == null)
            const Padding(padding: EdgeInsets.all(12), child: Center(child: Loading()))
          else ...[
            _RangeRow(label: l10n.moveRangeStart, message: byId(_start), onTap: () => _pick(start: true)),
            _RangeRow(label: l10n.moveRangeEnd, message: byId(_end), onTap: () => _pick(start: false)),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text(l10n.moveRangeCount(ids.length),
                  style: theme.textTheme.bodySmall!.copyWith(color: colors.textTertiary)),
            ),
          ],
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _controller,
          maxLength: 60,
          decoration: InputDecoration(hintText: l10n.moveTargetHint, counterText: ''),
          onChanged: (_) => setState(() => _picked = null),
        ),
        const SizedBox(height: 6),
        Text(
          merge ? l10n.moveMergeNote : l10n.moveExistingHint,
          style: theme.textTheme.bodySmall!.copyWith(
            color: merge ? theme.colorScheme.primary : colors.textTertiary,
            fontWeight: merge ? FontWeight.w600 : null,
          ),
        ),
        const SizedBox(height: 4),
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(shrinkWrap: true, children: [
              for (final t in others)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(Icons.tag_rounded, size: 18, color: colors.textTertiary),
                  title: Text(topicLabel(context, t.name), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: _picked != null && _same(_picked!, t.name)
                      ? Icon(Icons.check_rounded, color: theme.colorScheme.primary)
                      : null,
                  onTap: () {
                    _controller.text = topicLabel(context, t.name);
                    setState(() => _picked = t.name);
                  },
                ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              onPressed: valid
                  ? () => Navigator.pop<_Move>(context, (
                        target: target,
                        scope: _scope,
                        ids: ids,
                        toEnd: messages.isNotEmpty && ids.last == messages.last.id,
                      ))
                  : null,
              child: Text(merge ? l10n.moveMergeAction : l10n.moveAction),
            ),
          ),
        ]),
      ]),
    );
  }
}

String _when(BuildContext context, Message m) =>
    '${DateFormat.MMMd(context.localeName).format(m.time)} ${timeFormat(context).format(m.time)}';

class _RangeRow extends StatelessWidget {
  const _RangeRow({required this.label, required this.message, required this.onTap});

  final String label;
  final Message? message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final m = message;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      onTap: onTap,
      leading: SizedBox(
        width: 40,
        child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: colors.textSecondary)),
      ),
      title: m == null
          ? const Text('-')
          : Text(messagePreview(context, m), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: m == null ? null : Text('${m.senderName} · ${_when(context, m)}'),
      trailing: const Icon(Icons.chevron_right_rounded),
    );
  }
}

/// The topic's messages, newest at the bottom as in the chat, to pick one.
class _MessagePicker extends StatelessWidget {
  const _MessagePicker({required this.messages, required this.selected, required this.title});

  final List<Message> messages;
  final int? selected;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(title, style: theme.textTheme.titleLarge),
        ),
        Expanded(
          child: ListView.builder(
            reverse: true,
            itemCount: messages.length,
            itemBuilder: (context, index) {
              final m = messages[messages.length - 1 - index];
              final picked = m.id == selected;
              return ListTile(
                selected: picked,
                selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.08),
                onTap: () => Navigator.pop(context, m.id),
                title: Text(messagePreview(context, m), maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('${m.senderName} · ${_when(context, m)}',
                    style: TextStyle(color: colors.textTertiary)),
                trailing: picked ? Icon(Icons.check_rounded, color: theme.colorScheme.primary) : null,
              );
            },
          ),
        ),
      ]),
    );
  }
}
