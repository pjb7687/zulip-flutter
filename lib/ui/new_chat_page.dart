import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../config/list_filters.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'chat.dart';
import 'common.dart';
import 'friends_tab.dart';
import 'theme.dart';

/// Picks people for a new DM conversation, one-on-one or in a group; or,
/// with [channel], people to add to that channel.
///
/// A DM conversation is its set of people, so none are added to one: that
/// would be another conversation.  A channel takes new members.
class NewChatPage extends StatefulWidget {
  const NewChatPage({super.key, this.channel});

  /// The channel to add people to: its ID and name.
  final ({int streamId, String name})? channel;

  static Route<void> route() => MaterialPageRoute(builder: (_) => const NewChatPage());

  static Route<void> addToChannel(int streamId, String name) =>
      MaterialPageRoute(builder: (_) => NewChatPage(channel: (streamId: streamId, name: name)));

  @override
  State<NewChatPage> createState() => _NewChatPageState();
}

class _NewChatPageState extends State<NewChatPage> {
  final _selected = <int>[];
  String _query = '';

  /// For a channel: who is in it already, not to be picked again.  Until it
  /// is known nobody is listed, so the list never shows members first.
  Set<int>? _members;
  Object? _membersError;
  bool _membersAsked = false;
  bool _adding = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.channel != null && !_membersAsked) {
      _membersAsked = true;
      _loadMembers();
    }
  }

  void _loadMembers() {
    setState(() => _membersError = null);
    StoreScope.of(context).api.channelMembers(widget.channel!.streamId).then((members) {
      if (mounted) setState(() => _members = members);
    }, onError: (Object e) {
      if (mounted) setState(() => _membersError = e);
    });
  }

  Future<void> _addToChannel(ZulipStore store) async {
    final channel = widget.channel!;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _adding = true);
    try {
      await store.api.addToChannel(channel.name, _selected);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l10n.channelMembersAdded(_selected.length))));
      Navigator.pop(context);
    } on Object catch (e) {
      if (mounted) setState(() => _adding = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    }
  }

  void _toggle(User user) => setState(() {
        if (!_selected.remove(user.userId)) _selected.add(user.userId);
      });

  Widget _personRow(User user) => ListRow(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: UserAvatar(user: user, size: 44),
        title: user.fullName,
        titleStyle: const TextStyle(fontWeight: FontWeight.w500),
        trailing: _Check(checked: _selected.contains(user.userId)),
        onTap: () => _toggle(user),
      );

  void _start(ZulipStore store, List<int> userIds) {
    final narrow = DmNarrow(userIds);
    openPage(context, ChatPage(narrow: narrow, title: dmTitle(context, store, narrow)), replace: true, pane: DetailPane.chats);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store.settings, ListFilters.instance]),
      builder: (context, _) => _build(context, store),
    );
  }

  Widget _build(BuildContext context, ZulipStore store) {
    final colors = AppColors.of(context);
    final query = _query.trim().toLowerCase();
    final channel = widget.channel;
    final members = _members ?? const <int>{};
    // The People tab's filter, shared; deactivated accounts take no chats.
    final filter = currentPeopleFilter(store, deactivated: false);
    final people = peopleIn(store, filter)
        .where((u) => !members.contains(u.userId))
        .where((u) =>
            query.isEmpty ||
            u.fullName.toLowerCase().contains(query) ||
            (u.visibleEmail?.toLowerCase().contains(query) ?? false))
        .toList()
      ..sort(compareNames);
    final self = store.self;

    return Scaffold(
      appBar: AppBar(
        title: Text(channel == null ? context.l10n.newChat : context.l10n.channelAddMembers),
        actions: [
          IconButton(
            tooltip: context.l10n.peopleFilter,
            icon: const Icon(Icons.more_horiz_rounded),
            onPressed: () => pickPeopleFilter(context, store, filter, deactivated: false),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: _selected.isEmpty
              ? const SizedBox(width: double.infinity)
              : SizedBox(
                  height: 92,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    children: [
                      for (final id in _selected)
                        _SelectedPerson(
                          user: store.users[id],
                          onRemove: () => setState(() => _selected.remove(id)),
                        ),
                    ],
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: context.l10n.searchHint,
              prefixIcon: Icon(Icons.search_rounded, color: colors.textTertiary),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (filter != PeopleFilter.everyone) PeopleFilterChip(store: store, filter: filter, deactivated: false),
        Expanded(
          child: channel != null && _members == null
              ? _membersError != null
                  ? EmptyState(
                      icon: Icons.cloud_off_rounded,
                      mascot: Mascot.puzzled,
                      text: context.l10n.loadFailed,
                      detail: '$_membersError',
                      action: FilledButton(onPressed: _loadMembers, child: Text(context.l10n.retry)),
                    )
                  : const Loading()
              : ListView(padding: const EdgeInsets.only(bottom: 16), children: [
            if (channel == null && self != null && query.isEmpty && _selected.isEmpty)
              ListRow(
                leading: UserAvatar(user: self, size: 44),
                title: context.l10n.notesToSelf,
                subtitle: self.fullName,
                trailing: Icon(Icons.chevron_right_rounded, color: colors.textTertiary),
                onTap: () => _start(store, [self.userId]),
              ),
            if (people.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 48),
                child: EmptyState(
                  icon: query.isNotEmpty
                      ? Icons.search_off_rounded
                      : channel != null
                          ? Icons.how_to_reg_outlined
                          : Icons.people_outline_rounded,
                  mascot: query.isEmpty ? null : Mascot.puzzled,
                  text: query.isNotEmpty
                      ? context.l10n.noSearchResults
                      : channel != null
                          ? context.l10n.channelAddMembersNone
                          : context.l10n.noFriends,
                ),
              )
            else if (people.isNotEmpty) ...[
              SectionLabel(context.l10n.selectPeople),
              for (final user in people) _personRow(user),
            ],
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: _selected.isEmpty || _adding
                    ? null
                    : channel != null
                        ? () => _addToChannel(store)
                        : () => _start(store, _selected),
                child: Text(channel != null
                    ? context.l10n.channelAddMembersAction(_selected.length)
                    : _selected.length > 1
                        ? context.l10n.startGroupChat(_selected.length + 1)
                        : context.l10n.startChat),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? primary : Colors.transparent,
        border: Border.all(color: checked ? primary : colors.textTertiary, width: 1.6),
      ),
      child: checked ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
    );
  }
}

class _SelectedPerson extends StatelessWidget {
  const _SelectedPerson({required this.user, required this.onRemove});

  final User? user;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GestureDetector(
      onTap: onRemove,
      child: SizedBox(
        width: 64,
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            UserAvatar(user: user, size: 50),
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: colors.textSecondary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2),
                ),
                child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
              ),
            ),
          ]),
          const SizedBox(height: 5),
          Text(
            user?.fullName ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: colors.textSecondary),
          ),
        ]),
      ),
    );
  }
}
