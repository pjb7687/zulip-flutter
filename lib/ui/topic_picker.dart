import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'common.dart';
import 'theme.dart';

/// Lets the user pick one of a channel's [topics], or name a new one, to
/// send to; with [allowEmpty], also "주제 없음" (the empty topic).  Null if
/// they close it.
Future<String?> showTopicPicker(
  BuildContext context, {
  required int streamId,
  required List<Topic> topics,
  required String? current,
  bool allowEmpty = true,
}) =>
    showSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TopicPicker(streamId: streamId, topics: topics, current: current, allowEmpty: allowEmpty),
    );

class _TopicPicker extends StatefulWidget {
  const _TopicPicker({required this.streamId, required this.topics, required this.current, required this.allowEmpty});

  final int streamId;
  final List<Topic> topics;
  final String? current;
  final bool allowEmpty;

  @override
  State<_TopicPicker> createState() => _TopicPickerState();
}

class _TopicPickerState extends State<_TopicPicker> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _pick(String topic) => Navigator.pop(context, topic.trim());

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final media = MediaQuery.of(context);
    final query = _field.text.trim();
    final q = query.toLowerCase();
    // "주제 없음" first when it may be used, whether or not it has messages yet.
    final emptyTopic = widget.topics.where((t) => t.name.isEmpty).firstOrNull ?? const Topic(name: '', maxId: 0);
    final matches = [
      if (widget.allowEmpty && (q.isEmpty || topicLabel(context, '').toLowerCase().contains(q))) emptyTopic,
      for (final t in widget.topics)
        if (t.name.isNotEmpty && (q.isEmpty || t.name.toLowerCase().contains(q))) t,
    ];
    final exists = widget.topics.any((t) => t.name.toLowerCase() == q);
    final canCreate = query.isNotEmpty && !exists;
    final sub = store.subscriptions[widget.streamId];

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: (media.size.height * 0.7).clamp(340, 680),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(children: [
              Expanded(child: Text(l10n.topicsTitle, style: theme.textTheme.titleLarge)),
              if (sub != null)
                Text('#${sub.name}', style: theme.textTheme.bodyMedium!.copyWith(color: colors.textSecondary)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _field,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (canCreate) {
                  _pick(query);
                } else if (matches.isNotEmpty) {
                  _pick(matches.first.name);
                }
              },
              maxLength: 60,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: l10n.topicSearchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                counterText: '',
              ),
            ),
          ),
          Expanded(
            child: ListView(padding: EdgeInsets.only(bottom: 16 + media.padding.bottom), children: [
              if (canCreate)
                _TopicRow(
                  icon: Icons.add_rounded,
                  highlighted: true,
                  label: l10n.topicCreate(query),
                  onTap: () => _pick(query),
                ),
              for (final t in matches)
                _TopicRow(
                  icon: t.name.isEmpty ? Icons.chat_bubble_outline_rounded : Icons.forum_outlined,
                  label: topicLabel(context, t.name),
                  italic: t.name.isEmpty,
                  selected: widget.current?.toLowerCase() == t.name.toLowerCase(),
                  unread: store.unreadTopicCount(widget.streamId, t.name),
                  muted: store.isTopicMuted(widget.streamId, t.name),
                  onTap: () => _pick(t.name),
                ),
              if (matches.isEmpty && !canCreate)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l10n.noTopics,
                      textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.italic = false,
    this.selected = false,
    this.highlighted = false,
    this.unread = 0,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool italic;
  final bool selected;
  final bool highlighted;
  final int unread;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final accent = highlighted || selected;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: ShapeDecoration(
              color: accent ? primary.withValues(alpha: 0.12) : colors.fill,
              shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: Icon(icon, size: 19, color: accent ? primary : colors.textSecondary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: 15.5,
                fontWeight: accent ? FontWeight.w600 : FontWeight.w500,
                fontStyle: italic ? FontStyle.italic : null,
                color: highlighted ? primary : colors.text,
              ),
            ),
          ),
          if (unread > 0) ...[const SizedBox(width: 8), UnreadBadge(count: unread, muted: muted)],
          if (selected) ...[const SizedBox(width: 8), Icon(Icons.check_rounded, size: 20, color: primary)],
        ]),
      ),
    );
  }
}
