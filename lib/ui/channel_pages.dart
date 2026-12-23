import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'channel_members_page.dart';
import 'channels_tab.dart';
import 'common.dart';
import 'content.dart';
import 'theme.dart';

/// The channels tab's `+`: make a channel, or find one to join.
void showChannelMenu(BuildContext context) => showActionSheet(context, actions: [
      SheetAction(
        icon: Icons.add_rounded,
        label: context.l10n.newChannel,
        subtitle: context.l10n.newChannelSubtitle,
        onTap: () => openPage(context, const CreateChannelPage()),
      ),
      SheetAction(
        icon: Icons.explore_outlined,
        label: context.l10n.browseChannels,
        subtitle: context.l10n.browseChannelsSubtitle,
        onTap: () => openPage(context, const BrowseChannelsPage()),
      ),
    ]);

/// Leave or delete a channel.  With [popAfter], the current screen (the
/// channel's) closes once that is done.
void showChannelActions(BuildContext context, Subscription sub, {bool popAfter = false}) {
  final store = StoreScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final l10n = context.l10n;

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
      if (popAfter && navigator.mounted) navigator.pop();
    } on Object catch (e) {
      showError(messenger, l10n.actionFailed('$e'));
    }
  }

  showActionSheet(
    context,
    header: Row(children: [
      ChannelIcon.of(sub, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Text(sub.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium),
      ),
    ]),
    actions: [
      SheetAction(
        icon: Icons.group_outlined,
        label: l10n.channelMembers,
        subtitle: l10n.channelMembersSubtitle,
        onTap: () => Navigator.push(
            context, MaterialPageRoute<void>(builder: (_) => ChannelMembersPage(streamId: sub.streamId, name: sub.name))),
      ),
      SheetAction(
        icon: Icons.logout_rounded,
        label: l10n.leaveChannel,
        onTap: () async {
          final ok = await confirm(context,
              title: l10n.leaveChannelConfirm(sub.name),
              message: sub.inviteOnly ? l10n.leaveChannelPrivateDetail : l10n.leaveChannelDetail,
              action: l10n.leave,
              destructive: sub.inviteOnly);
          if (ok) await run(() => store.api.unsubscribe(sub.name));
        },
      ),
      if (store.canAdminister(sub))
        SheetAction(
          icon: Icons.archive_outlined,
          label: l10n.deleteChannel,
          destructive: true,
          onTap: () async {
            final ok = await confirm(context,
                title: l10n.deleteChannelConfirm(sub.name),
                message: l10n.deleteChannelDetail,
                action: l10n.archive,
                destructive: true);
            if (ok) await run(() => store.api.archiveChannel(sub.streamId));
          },
        ),
    ],
  );
}

/// A form for a new channel: name, description, and who can see it.
class CreateChannelPage extends StatefulWidget {
  const CreateChannelPage({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const CreateChannelPage());

  @override
  State<CreateChannelPage> createState() => _CreateChannelPageState();
}

class _CreateChannelPageState extends State<CreateChannelPage> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  bool _private = false;
  // A default channel (new users join it): administrators only, public
  // channels only.
  bool _default = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final store = StoreScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    if (store.subscriptionByName(name) != null) {
      showError(messenger, l10n.channelExists(name));
      return;
    }
    setState(() => _busy = true);
    try {
      await store.api.createChannel(name,
          description: _description.text.trim(), inviteOnly: _private, isDefault: _default && !_private);
      final sub = await store.waitForSubscription(name);
      if (!mounted) return;
      if (sub != null) {
        openPage(context, ChannelPage(streamId: sub.streamId), replace: true);
      } else {
        navigator.pop();
      }
      messenger.showSnackBar(SnackBar(content: Text(l10n.channelCreated)));
    } on Object catch (e) {
      if (mounted) setState(() => _busy = false);
      showError(messenger, l10n.createFailed('$e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.newChannel)),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
            Text(l10n.channelName, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 60,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                hintText: l10n.channelNameHint,
                prefixIcon: Icon(_private ? Icons.lock_rounded : Icons.tag_rounded, size: 20),
                counterText: '',
              ),
            ),
            const SizedBox(height: 20),
            Text(l10n.channelDescription, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              maxLength: 1024,
              decoration: InputDecoration(hintText: l10n.channelDescriptionHint, counterText: ''),
            ),
            const SizedBox(height: 24),
            Text(l10n.channelVisibility, style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            _Choice(
              icon: Icons.tag_rounded,
              title: l10n.channelPublic,
              detail: l10n.channelPublicDetail,
              selected: !_private,
              onTap: () => setState(() => _private = false),
            ),
            const SizedBox(height: 10),
            _Choice(
              icon: Icons.lock_rounded,
              title: l10n.channelPrivate,
              detail: l10n.channelPrivateDetail,
              selected: _private,
              onTap: () => setState(() => _private = true),
            ),
            if (StoreScope.of(context).settings.isAdmin && !_private) ...[
              const SizedBox(height: 16),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _default,
                onChanged: (v) => setState(() => _default = v),
                title: Text(l10n.channelMakeDefault),
                subtitle: Text(l10n.channelMakeDefaultDetail),
              ),
            ],
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: ListenableBuilder(
              listenable: _name,
              builder: (context, _) => SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _name.text.trim().isEmpty || _busy ? null : _create,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2))
                      : Text(l10n.create),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Material(
      color: selected ? primary.withValues(alpha: 0.08) : colors.fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? primary : Colors.transparent, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(icon, color: selected ? primary : colors.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(detail, style: theme.textTheme.bodySmall),
              ]),
            ),
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? primary : colors.textTertiary),
          ]),
        ),
      ),
    );
  }
}

/// Every channel we can see, to join the ones we are not in.
class BrowseChannelsPage extends StatefulWidget {
  const BrowseChannelsPage({super.key});

  static Route<void> route() => MaterialPageRoute(builder: (_) => const BrowseChannelsPage());

  @override
  State<BrowseChannelsPage> createState() => _BrowseChannelsPageState();
}

class _BrowseChannelsPageState extends State<BrowseChannelsPage> {
  List<Channel>? _channels;
  Object? _error;
  final _joining = <int>{};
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
      final channels = await store.api.getChannels();
      channels.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (mounted) setState(() => _channels = channels);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _join(ZulipStore store, Channel channel) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    setState(() => _joining.add(channel.streamId));
    try {
      await store.api.subscribe(channel.name);
      await store.waitForSubscription(channel.name);
    } on Object catch (e) {
      showError(messenger, l10n.joinFailed('$e'));
    }
    if (mounted) setState(() => _joining.remove(channel.streamId));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final channels = _channels;
    Widget body;
    if (_error != null) {
      body = EmptyState(
        icon: Icons.cloud_off_rounded,
        mascot: Mascot.puzzled,
        text: context.l10n.loadFailed,
        detail: '$_error',
        action: FilledButton(onPressed: _load, child: Text(context.l10n.retry)),
      );
    } else if (channels == null) {
      body = const Loading();
    } else if (channels.isEmpty) {
      body = EmptyState(icon: Icons.tag_rounded, text: context.l10n.noOtherChannels);
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          itemCount: channels.length,
          itemBuilder: (context, i) {
            final channel = channels[i];
            final sub = store.subscriptions[channel.streamId];
            final joining = _joining.contains(channel.streamId);
            Widget trailing;
            if (sub != null) {
              trailing = Text(context.l10n.joined,
                  style: TextStyle(fontSize: 13, color: colors.textTertiary, fontWeight: FontWeight.w500));
            } else if (joining) {
              trailing = const SizedBox.square(
                  dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2));
            } else {
              trailing = FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => _join(store, channel),
                child: Text(context.l10n.join, style: const TextStyle(fontSize: 14)),
              );
            }
            return ListRow(
              leading: sub != null
                  ? ChannelIcon.of(sub)
                  : ChannelIcon(inviteOnly: channel.inviteOnly),
              title: channel.name,
              subtitle: plainText(channel.renderedDescription),
              trailing: trailing,
              onTap: sub == null ? null : () => Navigator.push(context, ChannelPage.route(sub.streamId)),
            );
          },
        ),
      );
    }
    return Scaffold(appBar: AppBar(title: Text(context.l10n.browseChannels)), body: body);
  }
}
