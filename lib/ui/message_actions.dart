part of 'chat.dart';

/// The messages on screen, for a message's actions (marking unread holds
/// their reading).
class _ModelScope extends InheritedWidget {
  const _ModelScope({required this.model, required super.child});

  final MessageListModel model;

  static MessageListModel? of(BuildContext context) => context.getInheritedWidgetOfExactType<_ModelScope>()?.model;

  @override
  bool updateShouldNotify(_ModelScope oldWidget) => oldWidget.model != model;
}

/// A part of a `#narrow/...` link, encoded as Zulip encodes it.
String hashEncode(String text) => Uri.encodeComponent(text).replaceAllMapped(
  RegExp(r'[%().]'),
  (m) => switch (m[0]) {
    '%' => '.',
    '(' => '.28',
    ')' => '.29',
    _ => '.2E',
  },
);

/// A link to [message], as Zulip's web app makes one.
Uri messageLink(ZulipStore store, Message message) {
  final String path;
  if (message.streamId case final streamId?) {
    final name = store.subscriptions[streamId]?.name ?? '';
    path =
        'narrow/channel/${hashEncode('$streamId-${name.replaceAll(' ', '-')}')}'
        '/topic/${hashEncode(message.topic ?? '')}/near/${message.id}';
  } else {
    final ids = [...?message.dmUserIds]..sort();
    path = 'narrow/dm/${ids.join(',')}-${ids.length > 2 ? 'group' : 'dm'}/near/${message.id}';
  }
  final realm = store.api.realmUrl;
  return realm.replace(path: realm.path.isEmpty ? '/' : realm.path, fragment: path);
}

/// The conversation [message] is in.
Narrow _conversationOf(ZulipStore store, Message message) => switch (message.streamId) {
  final int streamId => TopicNarrow(streamId, message.topic ?? ''),
  null => DmNarrow.ofMessage(message, store.selfUserId),
};

/// [raw] quoted, as Zulip's web app quotes: who said it, with a link to it.
String _quoteOf(BuildContext context, ZulipStore store, Message message, String raw) {
  var fence = '```';
  while (raw.contains(fence)) {
    fence += '`';
  }
  final name = store.users[message.senderId]?.fullName ?? message.senderName;
  final mention = '@_**$name|${message.senderId}**';
  final link = messageLink(store, message);
  final said = context.t('$mention 님이 [쓴 메시지]($link)', '$mention [said]($link):');
  return '$said\n${fence}quote\n$raw\n$fence';
}

/// A message's HTML with its links and pictures given whole addresses, to
/// make sense pasted elsewhere.
String _absoluteHtml(ZulipStore store, String html) {
  final fragment = html_parser.parseFragment(html);
  for (final el in fragment.querySelectorAll('a[href], img[src]')) {
    final attribute = el.localName == 'a' ? 'href' : 'src';
    el.attributes[attribute] = store.resolveUrl(el.attributes[attribute]!).toString();
  }
  return fragment.outerHtml;
}

/// The groups of a message's actions, with a line between groups.
List<SheetAction> _grouped(List<List<SheetAction>> groups) => [
  for (final group in groups.where((g) => g.isNotEmpty))
    for (final (i, a) in group.indexed) i == 0 ? a.withDivider() : a,
];

/// What can be done with [message]: on a computer in its menu, with keys;
/// on a phone in the sheet a long press opens.
List<SheetAction> _messageActions(BuildContext context, Message message, {String? selected}) {
  final store = StoreScope.of(context);
  final model = _ModelScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final starred = message.flags.contains('starred');
  final collapsed = message.flags.contains('collapsed');
  final canEdit = store.canEdit(message);
  void say(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));
  Future<void> run(Future<void> Function() action, [String? done]) async {
    try {
      await action();
      if (done != null) say(done);
    } on Object catch (e) {
      say(l10n.actionFailed('$e'));
    }
  }

  final unreadDone = context.t('읽지 않음으로 표시했습니다.', 'Marked as unread.');
  final linkDone = context.t('링크를 복사했습니다.', 'Link copied.');
  return _grouped([
    [
      if (selected != null)
        SheetAction(
          icon: Icons.content_copy_rounded,
          label: l10n.copySelection,
          onTap: () {
            Clipboard.setData(ClipboardData(text: selected));
            say(l10n.copied);
          },
        ),
    ],
    [
      // Among messages from anywhere: to the message in its conversation.
      if (model?.narrow is FilterNarrow)
        SheetAction(
          icon: Icons.forum_outlined,
          label: context.t('대화에서 보기', 'Show in conversation'),
          onTap: () => _openAt(context, store, message),
        ),
    ],
    [
      SheetAction(
        icon: Icons.format_quote_rounded,
        label: context.t('인용하기', 'Quote message'),
        shortcut: const MenuKey.char('>'),
        onTap: () => _quoteMessage(context, store, message, model?.narrow),
      ),
      SheetAction(
        icon: Icons.shortcut_rounded,
        label: context.t('전달하기', 'Forward message'),
        shortcut: const MenuKey.char('<'),
        onTap: () => _forwardMessage(context, store, message),
      ),
    ],
    [
      if (message.streamId case final streamId?)
        SheetAction(
          icon: Icons.drive_file_move_outline,
          label: l10n.messageMove,
          shortcut: const MenuKey(LogicalKeyboardKey.keyM, ['M']),
          onTap: () => moveTopic(context, streamId: streamId, topic: message.topic ?? '', messageId: message.id),
        ),
      if (canEdit)
        SheetAction(
          icon: Icons.edit_outlined,
          label: l10n.editMessage,
          shortcut: const MenuKey(LogicalKeyboardKey.keyE, ['E']),
          onTap: () => _editMessage(context, store, message),
        ),
      if (store.canDelete(message))
        SheetAction(
          icon: Icons.delete_outline_rounded,
          label: l10n.delete,
          destructive: true,
          onTap: () => _deleteMessage(context, store, message),
        ),
    ],
    [
      SheetAction(
        icon: starred ? Icons.star_rounded : Icons.star_outline_rounded,
        iconColor: starred ? _starColor : null,
        label: starred ? context.t('별표 해제', 'Unstar message') : context.t('별표 표시', 'Star message'),
        shortcut: const MenuKey(LogicalKeyboardKey.keyS, ['Ctrl', 'S'], ctrl: true),
        onTap: () => run(() => store.api.setFlag([message.id], 'starred', on: !starred)),
      ),
      SheetAction(
        icon: Icons.mark_chat_unread_outlined,
        label: context.t('여기부터 읽지 않음으로 표시', 'Mark as unread from here'),
        shortcut: const MenuKey(LogicalKeyboardKey.keyU, ['⇧', 'U'], shift: true),
        onTap: () {
          // Not marked read again while this conversation stays open.
          model?.readHeld = true;
          final narrow = model?.narrow ?? _conversationOf(store, message);
          run(() => store.api.markUnreadFrom(narrow.toApi(), message.id), unreadDone);
        },
      ),
      SheetAction(
        icon: Icons.alarm_add_outlined,
        label: context.t('나중에 다시 알림', 'Remind me about this'),
        onTap: () => _remindLater(context, store, message),
      ),
      SheetAction(
        icon: collapsed ? Icons.unfold_more_rounded : Icons.unfold_less_rounded,
        label: collapsed ? context.t('메시지 펼치기', 'Expand message') : context.t('메시지 접기', 'Collapse message'),
        shortcut: const MenuKey.char('-'),
        onTap: () => run(() => store.api.setFlag([message.id], 'collapsed', on: !collapsed)),
      ),
    ],
    [
      if (!canEdit)
        SheetAction(
          icon: Icons.code_rounded,
          label: context.t('원본 보기', 'View original message'),
          shortcut: const MenuKey(LogicalKeyboardKey.keyE, ['E']),
          onTap: () => _viewOriginal(context, store, message),
        ),
      SheetAction(
        icon: Icons.done_all_rounded,
        label: context.t('읽은 사람 보기', 'View read receipts'),
        shortcut: const MenuKey(LogicalKeyboardKey.keyV, ['⇧', 'V'], shift: true),
        onTap: () => _readReceipts(context, store, message),
      ),
      SheetAction(
        icon: selected != null ? Icons.notes_rounded : Icons.content_copy_rounded,
        label: l10n.copyText,
        // Its Markdown, as Zulip takes it, and its formatting for apps that take rich text.
        onTap: () => run(() async {
          final raw = await store.api.getRawContent(message.id);
          await RichClipboard.copy(text: raw, html: _absoluteHtml(store, message.content));
        }, l10n.copied),
      ),
      SheetAction(
        icon: Icons.link_rounded,
        label: context.t('메시지 링크 복사', 'Copy link to message'),
        shortcut: const MenuKey(LogicalKeyboardKey.keyL, ['L']),
        onTap: () {
          Clipboard.setData(ClipboardData(text: messageLink(store, message).toString()));
          say(linkDone);
        },
      ),
    ],
  ]);
}

const _starColor = Color(0xFFF5B301);

/// Quotes [message] in the box of the conversation shown ([shown]), or of
/// its own conversation when what is shown takes no messages.
Future<void> _quoteMessage(BuildContext context, ZulipStore store, Message message, Narrow? shown) async {
  final raw = await _raw(context, store, message);
  if (raw == null || !context.mounted) return;
  final quote = _quoteOf(context, store, message, raw);
  if (shown != null && shown is! FilterNarrow) {
    ComposeBox.insert(shown, quote, topic: message.topic, block: true);
    return;
  }
  await _writeTo(context, store, _conversationOf(store, message), quote, topic: message.topic);
}

/// Forwards [message]: picks where, opens it, and puts the quote in its box.
Future<void> _forwardMessage(BuildContext context, ZulipStore store, Message message) async {
  final raw = await _raw(context, store, message);
  if (raw == null || !context.mounted) return;
  final quote = _quoteOf(context, store, message, raw);
  final target = await showSheet<Narrow>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _ForwardSheet(),
  );
  if (target == null || !context.mounted) return;
  await _writeTo(context, store, target, quote, topic: message.topic);
}

/// Opens [narrow] (a channel for a [TopicNarrow] or [ChannelNarrow], to
/// [topic]) and writes [text] in its box.
Future<void> _writeTo(BuildContext context, ZulipStore store, Narrow narrow, String text, {String? topic}) async {
  final Narrow box;
  switch (narrow) {
    case DmNarrow():
      box = narrow;
      await openPage(
        context,
        ChatPage(narrow: narrow, title: dmTitle(context, store, narrow)),
        pane: DetailPane.chats,
      );
    case TopicNarrow(:final streamId) || ChannelNarrow(:final streamId):
      box = ChannelNarrow(streamId);
      await openPage(context, ChannelPage(streamId: streamId), pane: DetailPane.channels);
    case FilterNarrow():
      return;
  }
  // Once the page is built, into its box (or the box when it opens).
  WidgetsBinding.instance.addPostFrameCallback((_) => ComposeBox.insert(box, text, topic: topic, block: true));
}

/// What [message]'s sender wrote; null (and why, said) if it cannot be had.
Future<String?> _raw(BuildContext context, ZulipStore store, Message message) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  try {
    return await store.api.getRawContent(message.id);
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    return null;
  }
}

/// Where to forward to: a channel or someone, found by name.
class _ForwardSheet extends StatefulWidget {
  const _ForwardSheet();

  @override
  State<_ForwardSheet> createState() => _ForwardSheetState();
}

class _ForwardSheetState extends State<_ForwardSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return ListenableBuilder(
      listenable: _query,
      builder: (context, _) {
        final q = _query.text.trim().toLowerCase();
        final channels = store.subscriptions.values.where((s) => q.isEmpty || s.name.toLowerCase().contains(q)).toList()
          ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        final people =
            store.users.values.where((u) => u.isActive && (q.isEmpty || u.fullName.toLowerCase().contains(q))).toList()
              ..sort(compareNames);
        Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Text(text, style: theme.textTheme.labelLarge!.copyWith(color: colors.textSecondary)),
        );
        return SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(context.t('어디로 전달할까요', 'Forward to'), style: theme.textTheme.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _query,
                  autofocus: isDesktop,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: context.t('채널이나 사람 이름', 'Channel or person'),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    if (channels.isNotEmpty) label(context.t('채널', 'Channels')),
                    for (final s in channels)
                      ListTile(
                        leading: ChannelIcon.of(s, size: 36),
                        title: Text(s.name),
                        onTap: () => Navigator.pop(context, ChannelNarrow(s.streamId)),
                      ),
                    if (people.isNotEmpty) label(context.t('사람', 'People')),
                    for (final u in people)
                      ListTile(
                        leading: UserAvatar(user: u, size: 36, presence: false),
                        title: Text(u.userId == store.selfUserId ? context.l10n.notesToSelf : u.fullName),
                        onTap: () => Navigator.pop(context, DmNarrow([u.userId])),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Has the server remind us of [message] at a time picked from a few, or
/// any.
Future<void> _remindLater(BuildContext context, ZulipStore store, Message message) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final done = context.t('알림을 예약했습니다.', 'Reminder scheduled.');
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 9);
  final monday = DateTime(now.year, now.month, now.day + (8 - now.weekday), 9);
  final format = DateFormat.MMMEd(context.localeName).add_jm();
  DateTime? at;
  final choices = <(String, DateTime?)>[
    (context.t('20분 후', 'In 20 minutes'), now.add(const Duration(minutes: 20))),
    (context.t('1시간 후', 'In 1 hour'), now.add(const Duration(hours: 1))),
    (context.t('3시간 후', 'In 3 hours'), now.add(const Duration(hours: 3))),
    (context.t('내일 오전 9시', 'Tomorrow at 9 AM'), tomorrow),
    (context.t('다음 주 월요일 오전 9시', 'Next Monday at 9 AM'), monday),
    (context.t('날짜와 시간 정하기', 'Pick a date and time'), null),
  ];
  var custom = false;
  await showActionSheet(
    context,
    header: Text(context.t('언제 다시 알려 드릴까요', 'Remind me'), style: Theme.of(context).textTheme.titleMedium),
    actions: [
      for (final (label, time) in choices)
        SheetAction(
          icon: time == null ? Icons.edit_calendar_outlined : Icons.alarm_rounded,
          label: label,
          subtitle: time == null ? null : format.format(time),
          onTap: () => time == null ? custom = true : at = time,
        ),
    ],
  );
  if (custom && context.mounted) {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: tomorrow,
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (time == null) return;
    at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }
  final when = at;
  if (when == null) return;
  try {
    await store.api.remindAbout(message.id, when);
    messenger.showSnackBar(SnackBar(content: Text('$done ${format.format(when)}')));
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
  }
}

/// Who has read [message].
Future<void> _readReceipts(BuildContext context, ZulipStore store, Message message) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final List<int> ids;
  try {
    ids = await store.api.readReceipts(message.id);
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    return;
  }
  if (!context.mounted) return;
  final users = [for (final id in ids) ?store.users[id]]..sort(compareNames);
  await showSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                users.isEmpty
                    ? sheetContext.t('읽은 사람', 'Read by')
                    : sheetContext.t('읽은 사람 ${users.length}명', 'Read by ${users.length}'),
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (users.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Text(sheetContext.t('아직 읽은 사람이 없습니다.', 'No one has read it yet.')),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    for (final u in users)
                      ListTile(
                        leading: UserAvatar(user: u, size: 36, presence: false),
                        title: Text(u.fullName),
                        onTap: () => showProfile(sheetContext, u),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// What was written, as written (Markdown), to read or copy.
Future<void> _viewOriginal(BuildContext context, ZulipStore store, Message message) async {
  final raw = await _raw(context, store, message);
  if (raw == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final copied = context.l10n.copied;
  await showSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colors = AppColors.of(sheetContext);
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(sheetContext.t('원본 메시지', 'Original message'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6),
                decoration: BoxDecoration(color: colors.fill, borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.all(14),
                child: SingleChildScrollView(
                  child: SelectableText(
                    raw,
                    style: theme.textTheme.bodyMedium!.copyWith(fontFamily: 'monospace', fontSize: 13.5, height: 1.45),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    icon: const Icon(Icons.content_copy_rounded, size: 18),
                    label: Text(sheetContext.t('복사', 'Copy')),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: raw));
                      messenger.showSnackBar(SnackBar(content: Text(copied)));
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: () => Navigator.pop(sheetContext),
                    child: Text(sheetContext.t('닫기', 'Close')),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

/// A star beside a starred message; a tap takes it off.
class _StarMark extends StatelessWidget {
  const _StarMark({required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Tooltip(
      message: context.t('별표 해제', 'Unstar message'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => store.api.setFlag([message.id], 'starred', on: false).catchError((_) {}),
          child: const Padding(
            padding: EdgeInsets.all(2),
            child: Icon(Icons.star_rounded, size: 16, color: _starColor),
          ),
        ),
      ),
    );
  }
}

/// A collapsed message, in place of its text: a tap opens it again.
class _Collapsed extends StatelessWidget {
  const _Collapsed({required this.message, required this.colors});

  final Message message;
  final ContentColors colors;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => store.api.setFlag([message.id], 'collapsed', on: false).catchError((_) {}),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.unfold_more_rounded, size: 16, color: colors.secondary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                context.t('접힌 메시지입니다. 눌러서 펼칩니다.', 'Collapsed. Tap to expand.'),
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 13.5,
                  color: colors.secondary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens [message]'s conversation at it, lit up.
Future<void> _openAt(BuildContext context, ZulipStore store, Message message) {
  final streamId = message.streamId;
  if (streamId == null) {
    final dm = DmNarrow.ofMessage(message, store.selfUserId);
    return openPage(
      context,
      ChatPage(narrow: dm, title: dmTitle(context, store, dm), focus: message.id),
      pane: DetailPane.chats,
    );
  }
  return openPage(
    context,
    ChannelPage(streamId: streamId, topic: message.topic, focus: message.id),
    pane: DetailPane.channels,
  );
}

/// Where a conversation starts among messages from anywhere (someone's,
/// the starred, a search's): "#채널 › 주제" or the people; a tap opens it
/// at that message.
class _ConversationHeader extends StatelessWidget {
  const _ConversationHeader({required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final streamId = message.streamId;
    final dm = streamId == null ? DmNarrow.ofMessage(message, store.selfUserId) : null;
    final label = dm != null
        ? dmTitle(context, store, dm)
        : '${store.subscriptions[streamId]?.name ?? '?'} › ${topicLabel(context, message.topic ?? '')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 16, 4),
      child: Row(
        children: [
          Flexible(
            flex: 3,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _openAt(context, store, message),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(dm != null ? Icons.chat_bubble_outline_rounded : Icons.tag_rounded, size: 16, color: primary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 16, color: colors.textTertiary),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: Divider(height: 1, thickness: 1, color: colors.divider)),
        ],
      ),
    );
  }
}

/// The conversation's starred messages, pinned at its top: the newest, and
/// how many; a tap shows them all.
class _StarredBar extends StatelessWidget {
  const _StarredBar({required this.starred});

  final StarredMessages starred;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: starred,
    builder: (context, _) {
      if (starred.messages.isEmpty) return const SizedBox.shrink();
      final store = StoreScope.of(context);
      final colors = AppColors.of(context);
      final latest = starred.messages.first;
      final name = store.users[latest.senderId]?.fullName ?? latest.senderName;
      final count = starred.messages.length;
      return Material(
        color: colors.card,
        child: InkWell(
          onTap: () => _showStarred(context, starred),
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.divider)),
            ),
            padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
            child: Row(
              children: [
                const Icon(Icons.star_rounded, size: 19, color: _starColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$name  ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: plainText(latest.content)),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: fontFamily, fontSize: 13.5, color: colors.text),
                  ),
                ),
                if (count > 1) ...[
                  const SizedBox(width: 8),
                  Text(
                    context.t('$count개', '$count'),
                    style: TextStyle(fontFamily: fontFamily, fontSize: 12.5, color: colors.textSecondary),
                  ),
                ],
                Icon(Icons.expand_more_rounded, size: 20, color: colors.textTertiary),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// All the conversation's starred messages, newest first; each can be
/// unstarred.
Future<void> _showStarred(BuildContext context, StarredMessages starred) => showSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheetContext) => ListenableBuilder(
    listenable: starred,
    builder: (context, _) {
      final store = StoreScope.of(context);
      final theme = Theme.of(context);
      final colors = AppColors.of(context);
      final contentColors = ContentColors.bubble(context, mine: false);
      final format = DateFormat.MMMd(context.localeName).add_jm();
      final messages = starred.messages;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                context.t('별표한 메시지 ${messages.length}개', 'Starred messages (${messages.length})'),
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (messages.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                child: Text(context.t('별표한 메시지가 없습니다.', 'No starred messages.')),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 16),
                  itemCount: messages.length,
                  separatorBuilder: (_, _) => Divider(color: colors.divider),
                  itemBuilder: (context, i) {
                    final m = messages[i];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      store.users[m.senderId]?.fullName ?? m.senderName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(format.format(m.time), style: theme.textTheme.bodySmall),
                                  if (m.streamId != null && starred.narrow is ChannelNarrow) ...[
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        topicLabel(context, m.topic ?? ''),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: context.t('별표 해제', 'Unstar message'),
                              icon: const Icon(Icons.star_rounded, color: _starColor),
                              onPressed: () => store.api.setFlag([m.id], 'starred', on: false).catchError((_) {}),
                            ),
                          ],
                        ),
                        MessageContent(html: m.content, colors: contentColors),
                        const SizedBox(height: 6),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      );
    },
  ),
);
