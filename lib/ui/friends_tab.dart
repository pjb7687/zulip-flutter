import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../api/models.dart';
import '../config/list_filters.dart';
import '../settings/org_lists.dart' show UserAdminPage;
import '../settings/profile_pages.dart';
import '../settings/settings_data.dart';
import '../settings/widgets.dart' show Choice, Tr, formatDate, pickChoice, roleName;
import '../store/presence.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'chat.dart';
import 'common.dart';
import 'compose.dart';
import 'compose_suggestions.dart' show userMention;
import 'theme.dart';

/// Everyone in the organization, Korean names first in 가나다 order, then
/// other names alphabetically, under initial-letter headers; or, in the
/// other tab, only those online.  Our own row stays on top whatever the
/// filter.
class FriendsTab extends StatefulWidget {
  const FriendsTab({super.key});

  @override
  State<FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends State<FriendsTab> {
  String _query = '';

  /// The 접속 중 tab rather than 전체.
  bool _onlineOnly = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store.presence, store.settings, ListFilters.instance]),
      builder: (context, _) => _build(context, store),
    );
  }

  Widget _build(BuildContext context, ZulipStore store) {
    final l10n = context.l10n;
    final colors = AppColors.of(context);
    final self = store.self;
    final query = _query.trim().toLowerCase();
    final filter = currentPeopleFilter(store);
    final people =
        peopleIn(store, filter)
            .where(
              (u) =>
                  query.isEmpty ||
                  u.fullName.toLowerCase().contains(query) ||
                  (u.visibleEmail?.toLowerCase().contains(query) ?? false),
            )
            .toList()
          ..sort(compareNames);

    Widget row(User user) {
      final status = userStatus(store, user.userId);
      final deactivated = !user.isActive;
      return ListRow(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Opacity(
          opacity: deactivated ? 0.45 : 1,
          child: UserAvatar(user: user, size: 44),
        ),
        title: user.fullName,
        titleStyle: TextStyle(fontWeight: FontWeight.w500, color: deactivated ? colors.textTertiary : null),
        subtitleLeading: !deactivated && hasStatusEmoji(status)
            ? StatusEmoji(status, size: 14, placeholder: false)
            : null,
        subtitle: deactivated ? l10n.deactivatedAccount : statusLine(status),
        onTap: () => showProfile(context, user),
      );
    }

    // Deactivated accounts are never online: no tabs then.
    final tabs = filter != PeopleFilter.deactivated;
    final online = !tabs
        ? const <User>[]
        : [
            for (final u in people)
              if (store.presence.status(u.userId) != PresenceStatus.offline) u,
          ];
    final onlineOnly = tabs && _onlineOnly;
    final shown = onlineOnly ? online : people;
    final rows = <Widget>[];
    if (onlineOnly) {
      rows.addAll(online.map(row));
    } else {
      String? section;
      for (final user in people) {
        final initial = nameInitial(user.fullName);
        if (initial != section) {
          section = initial;
          rows.add(SectionLabel(initial, padding: const EdgeInsets.fromLTRB(20, 14, 20, 4)));
        }
        rows.add(row(user));
      }
    }

    Widget tab(String label, bool selected, bool value) => ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _onlineOnly = value),
    );

    final filterButton = IconButton(
      tooltip: l10n.peopleFilter,
      icon: const Icon(Icons.more_horiz_rounded),
      onPressed: () => pickPeopleFilter(context, store, filter),
    );

    // Ours stays on top whatever the filter; a search looks only for others.
    final showSelf = self != null && query.isEmpty;
    return Scaffold(
      appBar: TabAppBar(
        title: l10n.tabFriends,
        // With the online and all tabs, the filter button sits at their right.
        actions: [if (!tabs) filterButton],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l10n.searchHint,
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
          ),
          // Without the online and all tabs (deactivated accounts), the
          // filter on a row of its own; else at the tabs' right.
          if (!tabs && filter != PeopleFilter.everyone)
            SliverToBoxAdapter(child: PeopleFilterChip(store: store, filter: filter)),
          if (showSelf) SliverToBoxAdapter(child: _SelfRow(user: self)),
          if (showSelf) SliverToBoxAdapter(child: Divider(indent: 20, endIndent: 20, color: colors.divider)),
          if (tabs)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
                child: Row(
                  children: [
                    tab(l10n.peopleOnline(online.length), onlineOnly, true),
                    const SizedBox(width: 8),
                    tab(l10n.peopleAll(people.length), !onlineOnly, false),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: filter == PeopleFilter.everyone
                            ? null
                            : PeopleFilterChip(store: store, filter: filter, inline: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    filterButton,
                  ],
                ),
              ),
            ),
          if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: query.isNotEmpty
                    ? Icons.search_off_rounded
                    : onlineOnly
                    ? Icons.wifi_off_rounded
                    : Icons.people_outline_rounded,
                mascot: query.isEmpty ? null : Mascot.puzzled,
                text: query.isNotEmpty
                    ? l10n.noSearchResults
                    : onlineOnly
                    ? l10n.peopleNoneOnline
                    : l10n.noFriends,
              ),
            )
          else ...[
            SliverList.list(children: rows),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ],
      ),
    );
  }
}

/// A user's status (`emoji_*`, `status_text`, `away`), or empty.
Map<String, dynamic> userStatus(ZulipStore store, int userId) =>
    store.settings.statuses[userId] ?? const <String, dynamic>{};

bool hasStatusEmoji(Map<String, dynamic> status) => (status['emoji_code'] as String?)?.isNotEmpty == true;

/// The status message, or for a status that is only an emoji, null.
String? statusLine(Map<String, dynamic> status) {
  final text = (status['status_text'] as String?)?.trim() ?? '';
  if (text.isNotEmpty) return text;
  return hasStatusEmoji(status) ? '' : null;
}

/// Our own row at the top, with our status message; the pencil edits our
/// profile.
class _SelfRow extends StatelessWidget {
  const _SelfRow({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final status = userStatus(store, user.userId);
    final line = statusLine(status);
    return ListRow(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 14),
      leading: UserAvatar(user: user, size: 56),
      title: user.fullName,
      titleStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      subtitleLeading: hasStatusEmoji(status) ? StatusEmoji(status, size: 14, placeholder: false) : null,
      subtitle: line,
      trailing: IconButton(
        tooltip: context.t('프로필 편집', 'Edit profile'),
        icon: Icon(Icons.edit_outlined, size: 20, color: colors.textTertiary),
        onPressed: () => showPageDialog(context, const ProfilePage()),
      ),
      onTap: () => showProfile(context, user),
    );
  }
}

/// A person's profile, with a button to message them; opened from a
/// conversation ([replyIn], to [replyTopic] in a whole channel), with a
/// reply mentioning them too.
Future<void> showProfile(BuildContext context, User user, {Narrow? replyIn, String? replyTopic}) {
  return showSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ProfileSheet(user: user, opener: context, replyIn: replyIn, replyTopic: replyTopic),
  );
}

/// What a tap on someone in a conversation opens: on a computer a card at
/// the mouse ([position]) with what to do, as Zulip's web app has it; on a
/// phone their profile, with the same.
Future<void> showUserMenu(
  BuildContext context,
  User user, {
  Offset? position,
  Narrow? replyIn,
  String? replyTopic,
}) {
  if (!isDesktop) return showProfile(context, user, replyIn: replyIn, replyTopic: replyTopic);
  final store = StoreScope.of(context);
  return showContextMenu(
    context,
    position: position,
    header: (_) => _UserCard(user: user),
    actions: userActions(context, store, user, replyIn: replyIn, replyTopic: replyTopic),
  );
}

/// What can be done about someone: see their profile, message them, reply
/// mentioning them, see what they sent, mute them, manage them. [inSheet]:
/// for their profile, which has its own buttons for the first and last.
List<SheetAction> userActions(
  BuildContext context,
  ZulipStore store,
  User user, {
  Narrow? replyIn,
  String? replyTopic,
  bool inSheet = false,
}) {
  final isSelf = user.userId == store.selfUserId;
  final muted = store.settings.mutedUsers.any((m) => m['id'] == user.userId);
  final messenger = ScaffoldMessenger.of(context);
  final name = user.fullName;
  return [
    if (!inSheet) ...[
      SheetAction(
        icon: Icons.account_circle_outlined,
        label: context.t('프로필 보기', 'View profile'),
        onTap: () => showProfile(context, user, replyIn: replyIn, replyTopic: replyTopic),
      ),
      SheetAction(
        icon: Icons.send_outlined,
        label: isSelf ? context.l10n.notesToSelf : context.t('메시지 보내기', 'Send direct message'),
        shortcut: const MenuKey(LogicalKeyboardKey.keyR, ['⇧', 'R'], shift: true),
        onTap: () => openPage(
          context,
          ChatPage(narrow: DmNarrow([user.userId]), title: isSelf ? context.l10n.notesToSelf : name),
          pane: DetailPane.chats,
        ),
      ),
    ],
    if (replyIn != null && replyIn is! FilterNarrow)
      SheetAction(
        icon: Icons.alternate_email_rounded,
        label: context.t('멘션하며 답장', 'Reply mentioning user'),
        shortcut: const MenuKey.char('@'),
        onTap: () => ComposeBox.insert(
          replyIn,
          userMention(name, user.userId, duplicate: store.users.values.where((u) => u.fullName == name).length > 1),
          topic: replyTopic,
        ),
      ),
    SheetAction(
      icon: Icons.chat_outlined,
      label: context.t('보낸 메시지 보기', 'View messages sent'),
      dividerBefore: !inSheet,
      onTap: () => openPage(
        context,
        ChatPage(narrow: FilterNarrow.sender(user.userId), title: context.t('$name 님이 보낸 메시지', 'Messages sent by $name')),
        pane: DetailPane.chats,
      ),
    ),
    if (!isSelf)
      SheetAction(
        icon: muted ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        label: muted ? context.t('뮤트 해제하기', 'Unmute this user') : context.t('이 사용자 뮤트하기', 'Mute this user'),
        dividerBefore: true,
        onTap: () async {
          final done = muted ? context.t('뮤트를 해제했습니다.', 'Unmuted.') : context.t('뮤트했습니다.', 'Muted.');
          final failed = context.l10n.actionFailed;
          try {
            if (muted) {
              await store.api.delete('users/me/muted_users/${user.userId}', const {});
            } else {
              await store.api.post('users/me/muted_users/${user.userId}', const {});
            }
            messenger.showSnackBar(SnackBar(content: Text(done)));
          } on Object catch (e) {
            messenger.showSnackBar(SnackBar(content: Text(failed('$e'))));
          }
        },
      ),
    if (!inSheet && !isSelf && !user.isBot && store.settings.isAdmin)
      SheetAction(
        icon: Icons.manage_accounts_outlined,
        label: context.t('이 사용자 관리', 'Manage this user'),
        onTap: () => showPageDialog(context, UserAdminPage(userId: user.userId)),
      ),
  ];
}

/// The time where someone is, from their profile's time zone: null when
/// they have none.
String? localTimeOf(BuildContext context, ZulipStore store, int userId) {
  final zone = store.settings.users[userId]?['timezone'];
  if (zone is! String || zone.isEmpty) return null;
  try {
    if (!_zonesLoaded) {
      tz_data.initializeTimeZones();
      _zonesLoaded = true;
    }
    final now = tz.TZDateTime.now(tz.getLocation(zone));
    return timeFormat(context).format(DateTime(now.year, now.month, now.day, now.hour, now.minute));
  } on Object {
    return null;
  }
}

bool _zonesLoaded = false;

/// Someone's card, over the menu of what to do about them: their picture,
/// name, role, whether they are here, their time and email.
class _UserCard extends StatelessWidget {
  const _UserCard({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final raw = store.settings.users[user.userId] ?? const <String, dynamic>{};
    final role = (raw['role'] as int?) ?? user.role;
    final status = userStatus(store, user.userId);
    final line = statusLine(status);
    final presence = presenceLabel(context, store.presence.status(user.userId));
    final time = localTimeOf(context, store, user.userId);
    final email = user.userId == store.selfUserId ? user.deliveryEmail ?? store.account.email : user.visibleEmail;
    final small = theme.textTheme.bodySmall!.copyWith(color: colors.textSecondary, fontSize: 12.5);
    Widget info(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(children: [
        Icon(icon, size: 15, color: colors.textTertiary),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: small, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            UserAvatar(user: user, size: 52),
            const SizedBox(width: 12),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  user.fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(roleName(context, role), style: small),
              ]),
            ),
          ]),
          if (line != null) info(Icons.chat_bubble_outline_rounded, line),
          if (presence != null) info(Icons.schedule_rounded, presence),
          if (time != null) info(Icons.public_rounded, context.t('현지 시각 $time', '$time local time')),
          if (email != null) info(Icons.mail_outline_rounded, email),
        ],
      ),
    );
  }
}

class _ProfileSheet extends StatelessWidget {
  const _ProfileSheet({required this.user, required this.opener, this.replyIn, this.replyTopic});

  final User user;
  final Narrow? replyIn;
  final String? replyTopic;

  /// Where the sheet was opened from, to open the chat from once it closes.
  final BuildContext opener;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store.presence, store.settings]),
      builder: (context, _) => _build(context, store),
    );
  }

  Widget _build(BuildContext context, ZulipStore store) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    final data = store.settings;
    final isSelf = user.userId == store.selfUserId;
    final raw = data.users[user.userId] ?? const <String, dynamic>{};
    final status = userStatus(store, user.userId);
    final line = statusLine(status);
    final presence = store.presence.status(user.userId);
    final role = (raw['role'] as int?) ?? user.role;
    final joined = DateTime.tryParse((raw['date_joined'] as String?) ?? '');

    final localTime = isSelf ? null : localTimeOf(context, store, user.userId);
    final info = <(IconData, String, String)>[
      if ((isSelf ? user.deliveryEmail ?? store.account.email : user.visibleEmail) case final email?)
        (Icons.mail_outline_rounded, context.t('이메일', 'Email'), email),
      if (role != Role.member) (Icons.verified_user_outlined, context.t('역할', 'Role'), roleName(context, role)),
      if (joined != null)
        (Icons.event_outlined, context.t('가입일', 'Joined'), formatDate(context, joined.millisecondsSinceEpoch ~/ 1000)),
      if (localTime case final time?)
        (Icons.public_rounded, context.t('현지 시각', 'Local time'), time),
      for (final field in data.profileFields)
        if (profileFieldText(data, field, user.userId) case final text when text.isNotEmpty)
          (_fieldIcon(field['type'] as int?), field['name'] as String, text),
    ];

    final chatLabel = isSelf ? context.l10n.notesToSelf : context.l10n.sendMessage;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: UserAvatar(user: user, size: 96)),
          const SizedBox(height: 14),
          Text(
            user.fullName,
            style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          if (line != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (hasStatusEmoji(status)) ...[
                  StatusEmoji(status, size: 16, placeholder: false),
                  const SizedBox(width: 2),
                ],
                Flexible(
                  child: Text(
                    line,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium!.copyWith(color: colors.textSecondary),
                  ),
                ),
              ],
            ),
          if (presenceLabel(context, presence) case final label?) ...[
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall!.copyWith(color: presenceColor(presence), fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(color: colors.fill, borderRadius: BorderRadius.circular(16)),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final (icon, label, value) in info)
                  InkWell(
                    onLongPress: mobileLongPress(() => _copyInfo(context, value)),
                    onSecondaryTap: desktopRightClick(() => _copyInfo(context, value)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 20, color: colors.textTertiary),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 72,
                            child: Text(
                              label,
                              style: theme.textTheme.bodyMedium!.copyWith(color: colors.textSecondary),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.chat_bubble_rounded, size: 18),
            label: Text(chatLabel),
            onPressed: () {
              Navigator.pop(context);
              openPage(
                opener,
                ChatPage(narrow: DmNarrow([user.userId]), title: isSelf ? context.l10n.notesToSelf : user.fullName),
                pane: DetailPane.chats,
              );
            },
          ),
          // Administrators change someone's role, channels and groups.
          if (!isSelf && !user.isBot && store.settings.isAdmin) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              icon: const Icon(Icons.manage_accounts_outlined, size: 18),
              label: Text(context.l10n.memberSettingsOne),
              onPressed: () {
                Navigator.pop(context);
                showPageDialog(opener, UserAdminPage(userId: user.userId));
              },
            ),
          ],
          const SizedBox(height: 8),
          for (final a in userActions(opener, store, user, replyIn: replyIn, replyTopic: replyTopic, inSheet: true))
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Icon(a.icon, color: colors.textSecondary),
              title: Text(a.label),
              onTap: () {
                Navigator.pop(context);
                a.onTap();
              },
            ),
          if (isSelf) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    icon: const Icon(Icons.add_reaction_outlined, size: 18),
                    label: Text(context.t('상태 메시지', 'Status')),
                    onPressed: () => editStatus(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(context.t('프로필 편집', 'Edit profile')),
                    onPressed: () {
                      Navigator.pop(context);
                      showPageDialog(opener, const ProfilePage());
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static IconData _fieldIcon(int? type) => switch (type) {
    FieldType.date => Icons.cake_outlined,
    FieldType.link => Icons.link_rounded,
    FieldType.user => Icons.people_outline_rounded,
    FieldType.external => Icons.alternate_email_rounded,
    FieldType.pronouns => Icons.badge_outlined,
    _ => Icons.info_outline_rounded,
  };
}

const _initialConsonants = [
  'ㄱ', 'ㄱ', 'ㄴ', 'ㄷ', 'ㄷ', 'ㄹ', 'ㅁ', 'ㅂ', 'ㅂ', 'ㅅ', //
  'ㅅ', 'ㅇ', 'ㅈ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ',
];

bool _isHangulSyllable(int c) => c >= 0xAC00 && c <= 0xD7A3;
bool _isLatin(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

/// 0 for a Korean name, 1 for a Latin one, 2 for anything else.
int _nameGroup(String name) {
  if (name.isEmpty) return 2;
  final c = name.trimLeft().codeUnitAt(0);
  if (_isHangulSyllable(c)) return 0;
  if (_isLatin(c)) return 1;
  return 2;
}

/// The section a name is listed under: its initial consonant (double
/// consonants with their plain one, as ㄲ under ㄱ), its first Latin letter,
/// or `#`.
String nameInitial(String name) {
  final trimmed = name.trimLeft();
  if (trimmed.isEmpty) return '#';
  final c = trimmed.codeUnitAt(0);
  if (_isHangulSyllable(c)) return _initialConsonants[(c - 0xAC00) ~/ 588];
  if (_isLatin(c)) return trimmed[0].toUpperCase();
  return '#';
}

/// Korean names in 가나다 order (Unicode order of syllables), then Latin
/// names case-insensitively, then the rest.
int compareNames(User a, User b) {
  final group = _nameGroup(a.fullName).compareTo(_nameGroup(b.fullName));
  if (group != 0) return group;
  final byName = a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
  return byName != 0 ? byName : a.userId.compareTo(b.userId);
}

void _copyInfo(BuildContext context, String value) {
  Clipboard.setData(ClipboardData(text: value));
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('복사했습니다', 'Copied'))));
}

/// The People tab's filter for the account in use, which the new chat page
/// shares; a group since deleted counts as everyone.
PeopleFilter currentPeopleFilter(ZulipStore store, {bool deactivated = true}) {
  final filter = ListFilters.instance.people(store.account.key);
  if (filter.groupId case final id? when store.settings.groupById(id) == null) return PeopleFilter.everyone;
  if (!deactivated && filter == PeopleFilter.deactivated) return PeopleFilter.everyone;
  return filter;
}

/// The people [filter] lists, in no order.
List<User> peopleIn(ZulipStore store, PeopleFilter filter) => switch (filter) {
  PeopleFilter(groupId: final id?) => [
    for (final u in store.people)
      if (store.settings.isInGroup(id, u.userId)) u,
  ],
  PeopleFilter.members => [
    for (final u in store.people)
      if (u.role < 600) u,
  ],
  PeopleFilter.guests => [
    for (final u in store.people)
      if (u.role >= 600) u,
  ],
  PeopleFilter.deactivated => store.deactivatedPeople,
  _ => store.people,
};

/// The user groups to filter by: the organization's own, not the built-in
/// ones by role.
List<Map<String, dynamic>> _filterGroups(ZulipStore store) => [
  for (final g in store.settings.groups)
    if (g['is_system_group'] != true && g['deactivated'] != true) g,
]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));

String peopleFilterLabel(BuildContext context, ZulipStore store, PeopleFilter filter) {
  final l10n = context.l10n;
  if (filter.groupId case final id?) return '${store.settings.groupById(id)?['name'] ?? '#$id'}';
  return switch (filter) {
    PeopleFilter.members => l10n.peopleMembers,
    PeopleFilter.guests => l10n.peopleGuests,
    PeopleFilter.deactivated => l10n.deactivatedAccount,
    _ => l10n.peopleEveryone,
  };
}

/// Picks whom to list, for the People tab and the new chat page alike;
/// [deactivated] offers the deactivated accounts too.
Future<void> pickPeopleFilter(
  BuildContext context,
  ZulipStore store,
  PeopleFilter current, {
  bool deactivated = true,
}) async {
  String label(PeopleFilter f) => peopleFilterLabel(context, store, f);
  final picked = await pickChoice<PeopleFilter>(
    context,
    title: context.l10n.peopleFilter,
    current: current,
    choices: [
      for (final f in [PeopleFilter.everyone, PeopleFilter.members, PeopleFilter.guests]) Choice(f, label(f), label(f)),
      for (final g in _filterGroups(store)) Choice(PeopleFilter.group(g['id'] as int), '${g['name']}', '${g['name']}'),
      if (deactivated) Choice(PeopleFilter.deactivated, label(PeopleFilter.deactivated), label(PeopleFilter.deactivated)),
    ],
  );
  if (picked == null) return;
  await ListFilters.instance.setPeople(store.account.key, picked.value);
}

/// The filter in use, under the search field: a tap picks another, its x
/// lists everyone again.
class PeopleFilterChip extends StatelessWidget {
  const PeopleFilterChip({
    super.key,
    required this.store,
    required this.filter,
    this.deactivated = true,
    this.inline = false,
  });

  final ZulipStore store;
  final PeopleFilter filter;
  final bool deactivated;

  /// In a row of other chips, without a row of its own.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final chip = InputChip(
      label: Text(peopleFilterLabel(context, store, filter), overflow: TextOverflow.ellipsis),
      onPressed: () => pickPeopleFilter(context, store, filter, deactivated: deactivated),
      onDeleted: () => ListFilters.instance.setPeople(store.account.key, PeopleFilter.everyone),
      deleteButtonTooltipMessage: context.l10n.peopleFilterClear,
    );
    if (inline) return chip;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Align(alignment: Alignment.centerLeft, child: chip),
    );
  }
}
