import 'package:material_ui/material_ui.dart';

import '../store/store.dart';
import 'common.dart';
import 'new_chat_page.dart';
import 'theme.dart';

/// Who is in a channel: add people, and, where we may, remove them.  From the
/// channel's `…` and from More › channel admin.
class ChannelMembersPage extends StatefulWidget {
  const ChannelMembersPage({super.key, required this.streamId, required this.name});

  final int streamId;
  final String name;

  @override
  State<ChannelMembersPage> createState() => _ChannelMembersPageState();
}

class _ChannelMembersPageState extends State<ChannelMembersPage> {
  Set<int>? _members;
  Object? _error;
  String _query = '';
  final _removing = <int>{};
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
    setState(() => _error = null);
    try {
      final members = await store.api.channelMembers(widget.streamId);
      if (mounted) setState(() => _members = members);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Organization administrators and the channel's administrators remove
  /// people; the server decides in the end.
  bool _canRemove(ZulipStore store) {
    if (store.self?.isAdmin ?? false) return true;
    final sub = store.subscriptions[widget.streamId];
    return sub != null && store.canAdminister(sub);
  }

  Future<void> _remove(ZulipStore store, int userId, String name) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirm(
      context,
      title: l10n.channelRemoveMemberConfirm(name, widget.name),
      message: l10n.channelRemoveMemberDetail,
      action: l10n.channelRemoveMember,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _removing.add(userId));
    try {
      await store.api.removeFromChannel(widget.name, userId);
      if (!mounted) return;
      setState(() => _members = {...?_members}..remove(userId));
      messenger.showSnackBar(SnackBar(content: Text(l10n.channelMemberRemoved(name))));
    } on Object catch (e) {
      showError(messenger, l10n.actionFailed('$e'));
    } finally {
      if (mounted) setState(() => _removing.remove(userId));
    }
  }

  Future<void> _add() async {
    await Navigator.push(context, NewChatPage.addToChannel(widget.streamId, widget.name));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final l10n = context.l10n;
    final sub = store.subscriptions[widget.streamId];
    final canRemove = _canRemove(store);
    final query = _query.trim().toLowerCase();

    String nameOf(int id) => id == store.selfUserId
        ? '${store.users[id]?.fullName ?? ''} (${l10n.channelMemberYou})'
        : store.users[id]?.fullName ?? l10n.unknownUser;
    final members = _members?.toList()
      ?..retainWhere((id) {
        if (query.isEmpty) return true;
        final user = store.users[id];
        return (user?.fullName.toLowerCase().contains(query) ?? false) ||
            (user?.email.toLowerCase().contains(query) ?? false);
      })
      ..sort((a, b) {
        if ((a == store.selfUserId) != (b == store.selfUserId)) return a == store.selfUserId ? -1 : 1;
        return nameOf(a).toLowerCase().compareTo(nameOf(b).toLowerCase());
      });

    Widget body;
    if (_error != null) {
      body = EmptyState(
        icon: Icons.cloud_off_rounded,
        mascot: Mascot.puzzled,
        text: l10n.loadFailed,
        detail: '$_error',
        action: FilledButton(onPressed: _load, child: Text(l10n.retry)),
      );
    } else if (members == null) {
      body = const Loading();
    } else if (members.isEmpty) {
      body = EmptyState(icon: Icons.group_outlined, text: l10n.noSearchResults);
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          itemCount: members.length,
          itemBuilder: (context, i) {
            final id = members[i];
            final user = store.users[id];
            final self = id == store.selfUserId;
            final admin = sub?.administrators.contains(id) ?? false;
            return ListRow(
              leading: UserAvatar(user: user, fallbackName: nameOf(id)),
              title: nameOf(id),
              subtitle: admin
                  ? l10n.channelMemberAdmin
                  : (user?.isBot ?? false)
                  ? l10n.channelMemberBot
                  : user?.email,
              trailing: canRemove && !self
                  ? _removing.contains(id)
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                        : IconButton(
                            tooltip: l10n.channelRemoveMember,
                            icon: Icon(Icons.person_remove_alt_1_outlined, color: colors.textTertiary),
                            onPressed: () => _remove(store, id, user?.fullName ?? l10n.unknownUser),
                          )
                  : null,
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_members == null ? l10n.channelMembers : l10n.channelMembersCount(_members!.length)),
        actions: [
          IconButton(tooltip: l10n.channelAddMembers, icon: const Icon(Icons.person_add_alt_rounded), onPressed: _add),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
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
          Expanded(child: body),
        ],
      ),
    );
  }
}
