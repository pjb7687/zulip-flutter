import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'common.dart';
import 'content.dart';
import 'theme.dart';

/// A Zulip poll, as its message's submessages describe it.
///
/// The poll is the message's first submessage (`widget_type: poll`, with
/// the question and the options it started with); every later one is an
/// event: a vote, a new option or a new question.  This follows Zulip's
/// web client (web/src/poll_data.ts), so both see the same poll.
class PollData {
  PollData._(this.question, this.options, this.nextIdx);

  final String question;

  /// By key: `canned,<index>` for the options the poll started with,
  /// `<user ID>,<idx>` for ones added later.  In the order they came.
  final Map<String, PollOption> options;

  /// The idx for our next new option.
  final int nextIdx;

  /// The poll in [message], if it is one.
  static PollData? of(Message message, int selfUserId) {
    if (message.submessages.isEmpty) return null;
    final first = message.submessages.first;
    if (first.msgType != 'widget') return null;
    final Map<String, dynamic> widget;
    try {
      widget = jsonDecode(first.content) as Map<String, dynamic>;
    } on Object {
      return null;
    }
    if (widget['widget_type'] != 'poll') return null;
    final extra = (widget['extra_data'] as Map<String, dynamic>?) ?? const {};
    var question = (extra['question'] as String?) ?? '';
    final options = <String, PollOption>{};
    var nextIdx = 1;

    bool addOption(String key, String text) {
      if (options.values.any((o) => o.text == text)) return false;
      options[key] = PollOption(key, text);
      return true;
    }

    for (final (i, text) in ((extra['options'] as List?) ?? const []).cast<String>().indexed) {
      addOption('canned,$i', text);
    }
    for (final s in message.submessages.skip(1)) {
      if (s.msgType != 'widget') continue;
      final Map<String, dynamic> event;
      try {
        event = jsonDecode(s.content) as Map<String, dynamic>;
      } on Object {
        continue;
      }
      switch (event['type']) {
        case 'new_option':
          final idx = event['idx'];
          final text = event['option'];
          if (idx is! int || text is! String || idx < 0 || idx > 1000) continue;
          if (addOption('${s.senderId},$idx', text) && s.senderId == selfUserId && idx >= nextIdx) {
            nextIdx = idx + 1;
          }
        case 'question':
          if (s.senderId == message.senderId && event['question'] is String) {
            question = event['question'] as String;
          }
        case 'vote':
          final option = options[event['key']];
          if (option == null) continue;
          if (event['vote'] == 1) {
            option.voters.add(s.senderId);
          } else if (event['vote'] == -1) {
            option.voters.remove(s.senderId);
          }
      }
    }
    return PollData._(question, options, nextIdx);
  }
}

class PollOption {
  PollOption(this.key, this.text);

  final String key;
  final String text;
  final Set<int> voters = {};
}

/// The message to send to start a poll: Zulip's server makes it a poll.
String pollMessage(String question, List<String> options) =>
    ['/poll ${question.trim()}', for (final o in options) if (o.trim().isNotEmpty) o.trim()].join('\n');

/// A poll in a chat bubble: tap an option to vote for it, or again to take
/// the vote back; anyone can add an option.
class PollCard extends StatefulWidget {
  const PollCard({super.key, required this.message, required this.poll, required this.colors});

  final Message message;
  final PollData poll;
  final ContentColors colors;

  @override
  State<PollCard> createState() => _PollCardState();
}

class _PollCardState extends State<PollCard> {
  final _newOption = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _newOption.dispose();
    super.dispose();
  }

  Future<void> _send(Map<String, Object?> event) async {
    final store = StoreScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await store.api.sendSubmessage(widget.message.id, event);
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _vote(PollOption option, int selfUserId) =>
      _send({'type': 'vote', 'key': option.key, 'vote': option.voters.contains(selfUserId) ? -1 : 1});

  Future<void> _addOption() async {
    final text = _newOption.text.trim();
    if (text.isEmpty || _adding) return;
    setState(() => _adding = true);
    await _send({'type': 'new_option', 'idx': widget.poll.nextIdx, 'option': text});
    if (!mounted) return;
    _newOption.clear();
    setState(() => _adding = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final c = widget.colors;
    final poll = widget.poll;
    final me = store.selfUserId;
    final total = poll.options.values.fold<int>(0, (n, o) => n + o.voters.length);
    String names(Set<int> ids) => [for (final id in ids) store.users[id]?.fullName ?? '?'].join(', ');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Icon(Icons.poll_outlined, size: 18, color: c.secondary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            poll.question.isEmpty ? context.l10n.attachPoll : poll.question,
            style: TextStyle(fontFamily: fontFamily, fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      for (final option in poll.options.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _OptionTile(
            option: option,
            mine: option.voters.contains(me),
            share: total == 0 ? 0 : option.voters.length / total,
            voters: names(option.voters),
            colors: c,
            onTap: () => _vote(option, me),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _newOption,
              onSubmitted: (_) => _addOption(),
              maxLength: 120,
              style: TextStyle(fontSize: 14, color: c.text),
              decoration: InputDecoration(
                hintText: context.l10n.pollNewOptionHint,
                hintStyle: TextStyle(fontSize: 14, color: c.secondary),
                isDense: true,
                counterText: '',
                filled: true,
                fillColor: c.codeBackground,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                focusedBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(
            tooltip: context.l10n.pollAddOption,
            onPressed: _adding ? null : _addOption,
            icon: Icon(Icons.add_circle_outline_rounded, color: c.text),
          ),
        ]),
      ),
    ]);
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.mine,
    required this.share,
    required this.voters,
    required this.colors,
    required this.onTap,
  });

  final PollOption option;
  final bool mine;
  final double share;
  final String voters;
  final ContentColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final count = option.voters.length;
    return Material(
      color: c.codeBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: mine ? c.text.withValues(alpha: 0.7) : Colors.transparent, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(children: [
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: share,
              child: ColoredBox(color: c.text.withValues(alpha: 0.10)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(mine ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    size: 18, color: mine ? c.text : c.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(option.text,
                      style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 14.5,
                          fontWeight: mine ? FontWeight.w600 : FontWeight.w500,
                          color: c.text)),
                ),
                const SizedBox(width: 8),
                Text(context.l10n.pollVoters(count),
                    style: TextStyle(fontFamily: fontFamily, fontSize: 12.5, color: c.secondary)),
              ]),
              if (voters.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 26, top: 3),
                  child: Text(voters,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: fontFamily, fontSize: 12, color: c.secondary)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Asks for a poll's question and options; the message to send, or null.
Future<String?> showCreatePoll(BuildContext context) => showSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CreatePoll(),
    );

class _CreatePoll extends StatefulWidget {
  const _CreatePoll();

  @override
  State<_CreatePoll> createState() => _CreatePollState();
}

class _CreatePollState extends State<_CreatePoll> {
  final _question = TextEditingController();
  final _options = [TextEditingController(), TextEditingController()];

  @override
  void dispose() {
    _question.dispose();
    for (final o in _options) {
      o.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _question.text.trim().isNotEmpty && _options.where((o) => o.text.trim().isNotEmpty).length >= 2;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.pollCreateTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _question,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(hintText: l10n.pollQuestion),
          ),
          const SizedBox(height: 14),
          for (final (i, option) in _options.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: option,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  hintText: l10n.pollOption(i + 1),
                  prefixIcon: Icon(Icons.radio_button_unchecked_rounded, size: 18, color: colors.textTertiary),
                  suffixIcon: _options.length <= 2
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () {
                            final removed = _options[i];
                            setState(() => _options.removeAt(i));
                            WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
                          },
                        ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _options.add(TextEditingController())),
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.pollAddOption),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _ready
                ? () => Navigator.pop(context, pollMessage(_question.text, [for (final o in _options) o.text]))
                : null,
            child: Text(l10n.pollCreate),
          ),
        ]),
      ),
    );
  }
}
