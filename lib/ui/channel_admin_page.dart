import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'channel_members_page.dart';
import 'channel_pages.dart';
import 'channels_tab.dart';
import 'common.dart';
import 'content.dart';
import 'theme.dart';

/// Every channel we can see, from More: open or join one, make one, and,
/// where we may, rename it, change its description, or archive it; an
/// organization administrator also sees the archived channels, to restore.
class ChannelAdminPage extends StatefulWidget {
  const ChannelAdminPage({super.key});

  @override
  State<ChannelAdminPage> createState() => _ChannelAdminPageState();
}

class _ChannelAdminPageState extends State<ChannelAdminPage> {
  List<Channel>? _channels;
  Object? _error;
  bool _archived = false;
  String _query = '';
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    final store = StoreScope.of(context);
    setState(() {
      _error = null;
      _channels = null;
    });
    try {
      final channels = await store.api.getChannels(archived: _archived);
      channels.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (mounted) setState(() => _channels = channels);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Organization administrators manage every channel; others, those they
  /// administer.
  bool _canManage(ZulipStore store, Channel channel) {
    if (store.self?.isAdmin ?? false) return true;
    final sub = store.subscriptions[channel.streamId];
    if (sub != null) return store.canAdminister(sub);
    return channel.creatorId == store.selfUserId;
  }

  Future<void> _run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await action();
      await _load();
    } on Object catch (e) {
      showError(messenger, l10n.actionFailed('$e'));
    }
  }

  void _actions(ZulipStore store, Channel channel) {
    final l10n = context.l10n;
    final sub = store.subscriptions[channel.streamId];
    final manage = _canManage(store, channel);
    showActionSheet(
      context,
      header: Row(children: [
        sub != null ? ChannelIcon.of(sub, size: 40) : ChannelIcon(inviteOnly: channel.inviteOnly, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Text(channel.name,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
        ),
      ]),
      actions: [
        if (!_archived && sub != null)
          SheetAction(
            icon: Icons.forum_outlined,
            label: l10n.channelOpen,
            onTap: () => openPage(context, ChannelPage(streamId: channel.streamId), pane: DetailPane.channels),
          ),
        if (!_archived)
          SheetAction(
            icon: Icons.group_outlined,
            label: l10n.channelMembers,
            subtitle: l10n.channelMembersSubtitle,
            onTap: () => Navigator.push(context,
                MaterialPageRoute<void>(builder: (_) => ChannelMembersPage(streamId: channel.streamId, name: channel.name))),
          ),
        if (!_archived && sub == null)
          SheetAction(
            icon: Icons.add_rounded,
            label: l10n.join,
            onTap: () => _run(() async {
              await store.api.subscribe(channel.name);
              await store.waitForSubscription(channel.name);
            }),
          ),
        if (!_archived && manage) ...[
          SheetAction(
            icon: Icons.drive_file_rename_outline_rounded,
            label: l10n.channelRename,
            onTap: () async {
              final name = await promptText(context,
                  title: l10n.channelRename, initial: channel.name, action: l10n.save);
              if (name == null || name == channel.name) return;
              await _run(() => store.api.updateChannel(channel.streamId, name: name));
            },
          ),
          SheetAction(
            icon: Icons.notes_rounded,
            label: l10n.channelDescription,
            onTap: () async {
              final description = await promptText(context,
                  title: l10n.channelDescription, initial: channel.description, action: l10n.save, maxLength: 1024);
              if (description == null || description == channel.description) return;
              await _run(() => store.api.updateChannel(channel.streamId, description: description));
            },
          ),
          SheetAction(
            icon: Icons.archive_outlined,
            label: l10n.deleteChannel,
            destructive: true,
            onTap: () async {
              final ok = await confirm(context,
                  title: l10n.deleteChannelConfirm(channel.name),
                  message: l10n.deleteChannelDetail,
                  action: l10n.archive,
                  destructive: true);
              if (ok) await _run(() => store.api.archiveChannel(channel.streamId));
            },
          ),
        ],
        if (_archived && manage)
          SheetAction(
            icon: Icons.unarchive_outlined,
            label: l10n.channelUnarchive,
            onTap: () => _run(() => store.api.updateChannel(channel.streamId, archived: false)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final l10n = context.l10n;
    final admin = store.self?.isAdmin ?? false;
    final query = _query.trim().toLowerCase();
    final channels = _channels?.where((c) => query.isEmpty || c.name.toLowerCase().contains(query)).toList();

    Widget body;
    if (_error != null) {
      body = EmptyState(
        icon: Icons.cloud_off_rounded,
        mascot: Mascot.puzzled,
        text: l10n.loadFailed,
        detail: '$_error',
        action: FilledButton(onPressed: _load, child: Text(l10n.retry)),
      );
    } else if (channels == null) {
      body = const Loading();
    } else if (channels.isEmpty) {
      body = EmptyState(
        icon: _archived ? Icons.archive_outlined : Icons.tag_rounded,
        text: _archived ? l10n.channelNoArchived : l10n.noSearchResults,
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          itemCount: channels.length,
          itemBuilder: (context, i) {
            final channel = channels[i];
            final sub = store.subscriptions[channel.streamId];
            return ListRow(
              leading: sub != null ? ChannelIcon.of(sub) : ChannelIcon(inviteOnly: channel.inviteOnly),
              title: channel.name,
              subtitle: plainText(channel.renderedDescription),
              trailing: sub != null && !_archived
                  ? Text(l10n.joined,
                      style: TextStyle(fontSize: 13, color: colors.textTertiary, fontWeight: FontWeight.w500))
                  : null,
              onTap: () => _actions(store, channel),
              onLongPress: () => _actions(store, channel),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.channelAdmin),
        actions: [
          IconButton(
            tooltip: l10n.newChannel,
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const CreateChannelPage()));
              if (mounted) await _load();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: l10n.searchHint,
              prefixIcon: Icon(Icons.search_rounded, color: colors.textTertiary),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (admin)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 8, children: [
                for (final archived in [false, true])
                  ChoiceChip(
                    label: Text(archived ? l10n.channelArchived : l10n.channelActive),
                    selected: _archived == archived,
                    showCheckmark: false,
                    onSelected: (_) {
                      if (_archived == archived) return;
                      setState(() => _archived = archived);
                      _load();
                    },
                  ),
              ]),
            ),
          ),
        Expanded(child: body),
      ]),
    );
  }
}
