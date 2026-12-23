import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'common.dart';
import 'friends_tab.dart';
import 'theme.dart';

/// A DM conversation's details: everyone in it, us first, each opening
/// their profile.
class ChatInfoPage extends StatelessWidget {
  const ChatInfoPage({super.key, required this.narrow});

  final DmNarrow narrow;

  static Route<void> route(DmNarrow narrow) => MaterialPageRoute(builder: (_) => ChatInfoPage(narrow: narrow));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final others = [
      for (final id in narrow.userIds)
        if (id != store.selfUserId) id,
    ]..sort((a, b) {
        final ua = store.users[a], ub = store.users[b];
        if (ua == null || ub == null) return a.compareTo(b);
        return compareNames(ua, ub);
      });
    final people = [store.selfUserId, ...others];
    final title = dmTitle(context, store, narrow);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.chatInfo)),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const SizedBox(height: 8),
        Center(
          child: others.length <= 1
              ? UserAvatar(
                  user: store.users[others.isEmpty ? store.selfUserId : others.single], size: 72, fallbackName: title)
              : Avatar(name: title, icon: Icons.group_rounded, size: 72),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        ),
        SectionLabel(l10n.chatInfoPeople(people.length)),
        for (final id in people)
          _Person(user: store.users[id], me: id == store.selfUserId, colors: colors),
      ]),
    );
  }
}

class _Person extends StatelessWidget {
  const _Person({required this.user, required this.me, required this.colors});

  final User? user;
  final bool me;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = this.user;
    final badge = me ? l10n.chatInfoMe : (user?.isBot ?? false) ? l10n.chatInfoBot : null;
    return ListRow(
      leading: UserAvatar(user: user, size: 44),
      title: user?.fullName ?? l10n.unknownUser,
      titleStyle: const TextStyle(fontWeight: FontWeight.w500),
      titleSuffix: badge == null
          ? null
          : Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: colors.fill, borderRadius: BorderRadius.circular(6)),
              child: Text(badge, style: TextStyle(fontSize: 11, color: colors.textSecondary)),
            ),
      subtitle: user?.visibleEmail,
      onTap: user == null ? null : () => showProfile(context, user),
    );
  }
}
