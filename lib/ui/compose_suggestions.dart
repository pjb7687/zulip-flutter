import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../settings/group_pages.dart' show ownGroups;
import '../store/store.dart';
import 'channels_tab.dart' show ChannelIcon;
import 'common.dart';
import 'friends_tab.dart' show compareNames;
import 'theme.dart';

/// What the text before the cursor asks to complete: a mention after `@`,
/// a channel after `#`, or a command after `/` at the start of the message.
typedef SuggestionTrigger = ({int start, String query, bool command, bool channel});

/// The completion the text before [cursor] asks for, if any.
SuggestionTrigger? suggestionTrigger(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  final before = text.substring(0, cursor);
  if (RegExp(r'^/([a-z]*)$').firstMatch(before) case final m?) {
    return (start: 0, query: m.group(1)!, command: true, channel: false);
  }
  final at = before.lastIndexOf('@');
  final hash = before.lastIndexOf('#');
  final start = at > hash ? at : hash;
  if (start < 0) return null;
  // Only at a word's start, not inside an email address.
  if (start > 0 && !RegExp(r'[\s(\[]').hasMatch(before[start - 1])) return null;
  final query = before.substring(start + 1);
  // A finished mention, a new line, or two spaces end it; names may have one.
  if (query.contains('*') || query.contains('\n') || query.startsWith(' ') || query.contains('  ')) return null;
  if (query.length > 30) return null;
  return (start: start, query: query, command: false, channel: start == hash);
}

/// The Markdown that mentions a user; with the ID when another active user
/// has the same name, as Zulip's web app writes it.
String userMention(String fullName, int userId, {required bool duplicate}) =>
    duplicate ? '@**$fullName|$userId** ' : '@**$fullName** ';

String groupMention(String name) => '@*$name* ';

/// One row of the menu.
class Suggestion {
  const Suggestion({required this.title, this.subtitle, required this.leading, required this.apply, required this.completion});

  final String title;
  final String? subtitle;
  final Widget leading;

  /// The text Tab puts in place of what is being completed, going through
  /// the suggestions one by one.
  final String completion;

  /// What picking it does, given the trigger it completes.
  final void Function(SuggestionTrigger trigger) apply;
}

/// The people, groups and wildcards matching a mention's [query], best first.
List<Suggestion> mentionSuggestions(
  BuildContext context,
  ZulipStore store,
  Narrow narrow,
  String query, {
  required void Function(SuggestionTrigger trigger, String insert) insert,
}) {
  final l10n = context.l10n;
  final q = query.toLowerCase();
  bool matches(String s) => s.toLowerCase().contains(q);
  int rank(String name) => name.toLowerCase().startsWith(q) ? 0 : 1;

  final people = [...store.people, ...store.users.values.where((u) => u.isBot && u.isActive)]
      .where((u) => q.isEmpty || matches(u.fullName) || (u.visibleEmail != null && matches(u.visibleEmail!)))
      .toList()
    ..sort((a, b) {
      final r = rank(a.fullName).compareTo(rank(b.fullName));
      return r != 0 ? r : compareNames(a, b);
    });
  final names = <String, int>{};
  for (final u in store.users.values) {
    if (u.isActive) names[u.fullName] = (names[u.fullName] ?? 0) + 1;
  }

  final wildcards = <(String, String)>[
    if (narrow is DmNarrow) ('all', l10n.mentionAllDm) else ...[
      ('all', l10n.mentionAllChannel),
      ('topic', l10n.mentionTopic),
    ],
  ];

  final groups = ownGroups(store.settings).where((g) => q.isEmpty || matches('${g['name']}')).toList();

  return [
    for (final (name, description) in wildcards)
      if (q.isEmpty || name.startsWith(q) || description.contains(query))
        Suggestion(
          title: '@$name',
          subtitle: description,
          leading: const SuggestionIcon(Icons.campaign_rounded),
          apply: (t) => insert(t, '@**$name** '),
          completion: '@**$name** ',
        ),
    for (final u in people.take(8))
      Suggestion(
        title: u.fullName,
        subtitle: u.visibleEmail,
        leading: UserAvatar(user: u, size: 32),
        apply: (t) => insert(t, userMention(u.fullName, u.userId, duplicate: (names[u.fullName] ?? 0) > 1)),
        completion: userMention(u.fullName, u.userId, duplicate: (names[u.fullName] ?? 0) > 1),
      ),
    for (final g in groups.take(4))
      Suggestion(
        title: '${g['name']}',
        subtitle: l10n.mentionGroup(((g['members'] as List?) ?? const []).length),
        leading: const SuggestionIcon(Icons.groups_rounded),
        apply: (t) => insert(t, groupMention('${g['name']}')),
        completion: groupMention('${g['name']}'),
      ),
  ];
}

/// The channels matching [query] (by name), best first: a link to one.
List<Suggestion> channelSuggestions(
  ZulipStore store,
  String query, {
  required void Function(SuggestionTrigger trigger, String insert) insert,
}) {
  final q = query.toLowerCase();
  final channels = store.subscriptions.values.where((c) => c.name.toLowerCase().contains(q)).toList()
    ..sort((a, b) {
      final r = (a.name.toLowerCase().startsWith(q) ? 0 : 1).compareTo(b.name.toLowerCase().startsWith(q) ? 0 : 1);
      return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return [
    for (final c in channels.take(8))
      Suggestion(
        title: '#${c.name}',
        subtitle: c.description,
        leading: ChannelIcon.of(c, size: 32),
        apply: (t) => insert(t, '#**${c.name}** '),
        completion: '#**${c.name}** ',
      ),
  ];
}

/// A round icon in place of an avatar.
class SuggestionIcon extends StatelessWidget {
  const SuggestionIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: AppColors.of(context).fill, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: AppColors.of(context).textSecondary),
      );
}

/// The menu over the compose box.  Taps on it count as inside the text
/// field, which keeps the keyboard up.  [selected]: the one Tab is on.
class SuggestionPanel extends StatefulWidget {
  const SuggestionPanel({super.key, required this.trigger, required this.suggestions, this.selected});

  final SuggestionTrigger trigger;
  final List<Suggestion> suggestions;
  final int? selected;

  @override
  State<SuggestionPanel> createState() => _SuggestionPanelState();
}

class _SuggestionPanelState extends State<SuggestionPanel> {
  final _selectedKey = GlobalKey();

  @override
  void didUpdateWidget(SuggestionPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The one Tab moved to, scrolled into view.
    if (widget.selected != null && widget.selected != oldWidget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final row = _selectedKey.currentContext;
        if (row != null && row.mounted) Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        final again = _selectedKey.currentContext;
        if (again != null && again.mounted) Scrollable.ensureVisible(again, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    return TextFieldTapRegion(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 232),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (var i = 0; i < widget.suggestions.length; i++)
              _row(widget.suggestions[i], i == widget.selected, colors, theme),
          ]),
        ),
      ),
    );
  }

  Widget _row(Suggestion s, bool selected, AppColors colors, ThemeData theme) => Material(
        key: selected ? _selectedKey : null,
        color: selected ? colors.fill : Colors.transparent,
        child: InkWell(
          onTap: () => s.apply(widget.trigger),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            child: Row(children: [
              s.leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                  if (s.subtitle != null && s.subtitle!.isNotEmpty)
                    Text(s.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall!.copyWith(color: colors.textSecondary)),
                ]),
              ),
            ]),
          ),
        ),
      );
}
