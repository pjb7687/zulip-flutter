import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../config/list_filters.dart';
import '../settings/widgets.dart' show Choice, pickChoice;
import '../store/store.dart';
import 'adaptive.dart';
import 'channel_pages.dart';
import 'chat.dart';
import 'common.dart';
import 'content.dart';
import 'move_topic.dart';
import 'new_chat_page.dart';
import 'search_page.dart';
import 'theme.dart';

/// The channels we are subscribed to: pinned first, muted last, then by name;
/// all of them at first, or those the "..." menu picks ([ChannelFilter]).
class ChannelsTab extends StatelessWidget {
  const ChannelsTab({super.key});

  Future<void> _pickFilter(BuildContext context) async {
    final picked = await pickChoice<ChannelFilter>(
      context,
      title: context.l10n.channelFilter,
      current: ListFilters.instance.channels,
      choices: [
        for (final f in ChannelFilter.values) Choice(f, _label(context, f), _label(context, f)),
      ],
    );
    if (picked != null) await ListFilters.instance.setChannels(picked.value);
  }

  static String _label(BuildContext context, ChannelFilter filter) => switch (filter) {
        ChannelFilter.recent => context.l10n.channelFilterRecent,
        ChannelFilter.unread => context.l10n.channelFilterUnread,
        ChannelFilter.all => context.l10n.channelFilterAll,
      };

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store.channelActivity, ListFilters.instance]),
      builder: (context, _) => _build(context, store),
    );
  }

  Widget _build(BuildContext context, ZulipStore store) {
    final activity = store.channelActivity;
    final filter = ListFilters.instance.channels;
    if (filter == ChannelFilter.recent) unawaited(activity.load(store.subscriptions.keys));
    final since = DateTime.now().subtract(const Duration(days: 90));
    bool shown(Subscription s) {
      if (filter == ChannelFilter.all || s.pinned || store.unreadStreamCount(s.streamId) > 0) return true;
      if (filter == ChannelFilter.unread) return false;
      // Not fetched yet: shown until it is.
      if (!activity.known(s.streamId)) return true;
      return activity.lastPost(s.streamId)?.isAfter(since) ?? false;
    }

    final all = store.subscriptions.values;
    final subs = all.where(shown).toList()
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        if (a.muted != b.muted) return a.muted ? 1 : -1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    final hidden = all.length - subs.length;
    return Scaffold(
      appBar: TabAppBar(title: context.l10n.tabChannels, actions: [
        const SearchButton(),
        IconButton(
          tooltip: context.l10n.channelFilter,
          icon: const Icon(Icons.more_horiz_rounded),
          onPressed: () => _pickFilter(context),
        ),
      ]),
      floatingActionButton: BubbleFab(
        tooltip: context.l10n.newChannel,
        onPressed: () => showChannelMenu(context),
      ),
      body: all.isEmpty
          ? EmptyState(
              text: context.l10n.noChannels,
              icon: Icons.tag_rounded,
              action: FilledButton(
                onPressed: () => openPage(context, const BrowseChannelsPage()),
                child: Text(context.l10n.browseChannels),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: subs.length + (hidden > 0 ? 1 : 0),
              itemBuilder: (context, i) => i < subs.length
                  ? _ChannelRow(sub: subs[i])
                  // The hidden ones, a tap away.
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: TextButton(
                          onPressed: () => ListFilters.instance.setChannels(ChannelFilter.all),
                          child: Text(context.l10n.channelFilterShowHidden(hidden)),
                        ),
                      ),
                    ),
            ),
    );
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({required this.sub});

  final Subscription sub;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final description = plainText(sub.renderedDescription);
    return Opacity(
      opacity: sub.muted ? 0.55 : 1,
      child: ListRow(
        leading: ChannelIcon.of(sub),
        title: sub.name,
        titleSuffix: sub.muted
            ? Icon(Icons.notifications_off_outlined, size: 15, color: colors.textTertiary)
            : sub.pinned
                ? Icon(Icons.push_pin_rounded, size: 14, color: colors.textTertiary)
                : null,
        subtitle: description,
        trailing: UnreadBadge(count: store.unreadStreamCount(sub.streamId), muted: sub.muted),
        onTap: () => openPage(context, ChannelPage(streamId: sub.streamId)),
        onLongPress: () => showChannelActions(context, sub),
      ),
    );
  }
}

Color? _parseColor(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// A channel's mark: `#` or a lock on the channel's color.
class ChannelIcon extends StatelessWidget {
  const ChannelIcon({super.key, this.color, required this.inviteOnly, this.size = 44});

  ChannelIcon.of(Subscription sub, {Key? key, double size = 44})
      : this(key: key, color: sub.color, inviteOnly: sub.inviteOnly, size: size);

  /// Zulip's `#rrggbb` color for the channel; the brand color if null.
  final String? color;
  final bool inviteOnly;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = (this.color == null ? null : _parseColor(this.color!)) ??
        Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(color);
    // Zulip's channel colors are pale; deepen them so the mark reads well.
    final strong = hsl
        .withSaturation((hsl.saturation * 1.1).clamp(0.0, 1.0))
        .withLightness(dark ? 0.62 : (hsl.lightness * 0.62).clamp(0.28, 0.42))
        .toColor();
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: strong.withValues(alpha: dark ? 0.2 : 0.13),
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(size * 0.36)),
      ),
      child: Icon(
        inviteOnly ? Icons.lock_rounded : Icons.tag_rounded,
        color: strong,
        size: size * 0.5,
      ),
    );
  }
}

/// A channel's messages, all topics together as in Zulip, with the
/// channel's topics as filters above them.
class ChannelPage extends StatefulWidget {
  const ChannelPage({super.key, required this.streamId, this.topic, this.focus});

  final int streamId;

  /// A message to open at, lit up (in [topic]); see [ChatView.focus].
  final int? focus;

  /// The topic to show alone at first; null for all of them.
  final String? topic;

  static Route<void> route(int streamId, {String? topic}) =>
      MaterialPageRoute(builder: (_) => ChannelPage(streamId: streamId, topic: topic));

  @override
  State<ChannelPage> createState() => _ChannelPageState();
}

class _ChannelPageState extends State<ChannelPage> {
  List<Topic> _topics = const [];
  String? _filter;
  StreamSubscription<MessageChange>? _changes;

  @override
  void initState() {
    super.initState();
    _filter = widget.topic;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_changes == null) {
      final store = StoreScope.of(context);
      _changes = store.changes.listen(_onChange);
      _loadTopics(store);
    }
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _loadTopics(ZulipStore store) async {
    try {
      final topics = await store.api.getTopics(widget.streamId);
      topics.sort((a, b) => b.maxId.compareTo(a.maxId));
      if (mounted) setState(() => _topics = topics);
    } on Object {
      // The messages still show; the filters are a convenience.
    }
  }

  /// What can be done with a topic: show it alone, move or merge it, and
  /// for administrators delete it with all its messages.
  Future<void> _topicActions(String topic) async {
    HapticFeedback.mediumImpact();
    final store = StoreScope.of(context);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final streamId = widget.streamId;
    final policy = store.topicPolicy(streamId, topic);
    final muted = store.isTopicMuted(streamId, topic);
    final channelMuted = store.subscriptions[streamId]?.muted ?? false;
    await showActionSheet(
      context,
      header: Text(topicLabel(context, topic),
          maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
      actions: [
        SheetAction(
          icon: Icons.filter_list_rounded,
          label: l10n.topicShowOnly,
          onTap: () => setState(() => _filter = topic),
        ),
        SheetAction(
          icon: muted ? Icons.volume_up_outlined : Icons.volume_off_outlined,
          label: muted ? l10n.topicUnmute : l10n.topicMute,
          // In a muted channel, unmuting a topic takes "unmuted"; elsewhere
          // just dropping the mute does.
          onTap: () => _setPolicy(store, topic,
              muted ? (channelMuted ? TopicPolicy.unmuted : TopicPolicy.none) : TopicPolicy.muted),
        ),
        SheetAction(
          icon: policy == TopicPolicy.followed ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
          label: policy == TopicPolicy.followed ? l10n.topicUnfollow : l10n.topicFollow,
          onTap: () => _setPolicy(
              store, topic, policy == TopicPolicy.followed ? TopicPolicy.none : TopicPolicy.followed),
        ),
        SheetAction(
          icon: Icons.drive_file_move_outline,
          label: l10n.topicMove,
          onTap: () => moveTopic(context, streamId: streamId, topic: topic),
        ),
        if (store.settings.isAdmin)
          SheetAction(
            icon: Icons.delete_outline_rounded,
            label: l10n.topicDelete,
            destructive: true,
            onTap: () => _deleteTopic(store, topic),
          ),
      ],
    );
  }

  Future<void> _setPolicy(ZulipStore store, String topic, int policy) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await store.setTopicPolicy(widget.streamId, topic, policy);
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    }
  }

  Future<void> _deleteTopic(ZulipStore store, String topic) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirm(
      context,
      title: l10n.topicDeleteConfirm(topicLabel(context, topic)),
      message: l10n.topicDeleteDetail,
      action: l10n.delete,
      destructive: true,
    );
    if (!ok) return;
    try {
      await store.api.deleteTopic(widget.streamId, topic);
      if (!mounted) return;
      setState(() {
        _topics = [for (final t in _topics) if (t.name.toLowerCase() != topic.toLowerCase()) t];
        if (_filter?.toLowerCase() == topic.toLowerCase()) _filter = null;
      });
      messenger.showSnackBar(SnackBar(content: Text(l10n.topicDeleted)));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    }
  }

  /// Keeps the filters in step: a new message brings its topic to the front.
  void _onChange(MessageChange change) {
    if (change is MessagesMoved) {
      _loadTopics(StoreScope.of(context));
      return;
    }
    if (change is! MessageAdded || change.message.streamId != widget.streamId) return;
    final name = change.message.topic ?? '';
    setState(() {
      _topics = [
        Topic(name: name, maxId: change.message.id),
        ..._topics.where((t) => t.name.toLowerCase() != name.toLowerCase()),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sub = store.subscriptions[widget.streamId];
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    if (sub == null) {
      // We left the channel while looking at it.
      return Scaffold(appBar: AppBar(), body: EmptyState(text: context.l10n.noChannels));
    }
    final description = plainText(sub.renderedDescription);
    final filter = _filter;
    final Narrow narrow =
        filter == null ? ChannelNarrow(widget.streamId) : TopicNarrow(widget.streamId, filter);

    return Scaffold(
      backgroundColor: colors.chatBackground,
      appBar: AppBar(
        backgroundColor: colors.chatBackground,
        // As a conversation's: a margin from the edge when there is no back button.
        titleSpacing: (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) ? 0 : 16,
        title: Row(children: [
          ChannelIcon.of(sub, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sub.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (description.isNotEmpty)
                Text(description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall!.copyWith(fontSize: 12)),
            ]),
          ),
        ]),
        actions: [
          IconButton(
            tooltip: context.l10n.searchIn('#${sub.name}'),
            icon: const Icon(Icons.search_rounded),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => MessageSearchPage(
                        within: ChannelNarrow(sub.streamId), withinName: '#${sub.name}'))),
          ),
          IconButton(
            tooltip: context.l10n.channelAddMembers,
            icon: const Icon(Icons.person_add_alt_rounded),
            onPressed: () => Navigator.push(context, NewChatPage.addToChannel(sub.streamId, sub.name)),
          ),
          IconButton(
            tooltip: context.l10n.channelMenu,
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => showChannelActions(context, sub, popAfter: true),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              children: [
                _TopicChip(
                  label: context.l10n.allTopics,
                  selected: filter == null,
                  unread: 0,
                  onTap: () => setState(() => _filter = null),
                ),
                if (filter != null &&
                    !_topics.any((t) => t.name.toLowerCase() == filter.toLowerCase()))
                  _TopicChip(
                    label: topicLabel(context, filter),
                    selected: true,
                    unread: store.unreadTopicCount(widget.streamId, filter),
                    onTap: () {},
                  ),
                for (final topic in _topics)
                  _TopicChip(
                    label: topicLabel(context, topic.name),
                    selected: filter?.toLowerCase() == topic.name.toLowerCase(),
                    unread: store.unreadTopicCount(widget.streamId, topic.name),
                    muted: store.isTopicMuted(widget.streamId, topic.name),
                    mutedIcon: store.topicPolicy(widget.streamId, topic.name) == TopicPolicy.muted,
                    onTap: () => setState(() => _filter = topic.name),
                    onLongPress: () => _topicActions(topic.name),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: ChatView(
        key: ValueKey(narrow),
        narrow: narrow,
        // The message asked for, in the topic first shown.
        focus: filter == widget.topic ? widget.focus : null,
        onTopicTap: (topic) => setState(() => _filter = topic),
        onTopicLongPress: _topicActions,
        defaultTopic: _topics.isEmpty ? '' : _topics.first.name,
        topics: _topics,
      ),
    );
  }
}

class _TopicChip extends StatelessWidget {
  const _TopicChip({
    required this.label,
    required this.selected,
    required this.unread,
    required this.onTap,
    this.onLongPress,
    this.muted = false,
    this.mutedIcon = false,
  });

  /// Whether to show that the topic itself is muted.
  final bool mutedIcon;

  final String label;
  final bool selected;
  final int unread;
  final bool muted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: selected ? primary : colors.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? primary : colors.divider)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          onLongPress: mobileLongPress(onLongPress),
          onSecondaryTap: desktopRightClick(onLongPress),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 0, unread > 0 ? 6 : 14, 0),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? Colors.white : colors.text,
                  ),
                ),
              ),
              if (mutedIcon) ...[
                const SizedBox(width: 4),
                Icon(Icons.volume_off_rounded, size: 14, color: selected ? Colors.white70 : colors.textTertiary),
              ],
              if (unread > 0) ...[
                const SizedBox(width: 6),
                UnreadBadge(count: unread, muted: muted),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
