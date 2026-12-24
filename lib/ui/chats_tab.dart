import 'package:material_ui/material_ui.dart';

import '../config/list_filters.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'chat.dart';
import 'common.dart';
import 'new_chat_page.dart';
import 'search_page.dart';
import 'theme.dart';

/// DM conversations, newest first.
class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store.typing, ListFilters.instance]),
      builder: (context, _) {
        // Chats with only deactivated people are hidden unless asked for.
        final showDeactivated = ListFilters.instance.deactivatedChats;
        final conversations = [
          for (final c in store.dmConversations)
            if (showDeactivated || !store.onlyDeactivated(c.narrow)) c,
        ];
        return Scaffold(
        appBar: TabAppBar(title: context.l10n.tabChats, actions: [
          const SearchButton(),
          IconButton(
            tooltip: context.l10n.moreOptions,
            icon: const Icon(Icons.more_horiz_rounded),
            onPressed: () => showActionSheet(context, actions: [
              SheetAction(
                icon: showDeactivated ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                label: showDeactivated ? context.l10n.deactivatedChatsHide : context.l10n.deactivatedChatsShow,
                onTap: () => ListFilters.instance.setDeactivatedChats(!showDeactivated),
              ),
            ]),
          ),
        ]),
        floatingActionButton: BubbleFab(
          tooltip: context.l10n.newChat,
          onPressed: () => openPage(context, const NewChatPage()),
        ),
        body: conversations.isEmpty
            ? EmptyState(
                text: context.l10n.noChats,
                detail: context.l10n.noChatsDetail,
                icon: Icons.chat_bubble_outline_rounded,
                mascot: Mascot.hello,
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: conversations.length,
                itemBuilder: (context, i) {
                  final conversation = conversations[i];
                  final narrow = conversation.narrow;
                  final title = dmTitle(context, store, narrow);
                  final last = conversation.last;
                  final unread = store.unreadDmCount(narrow);
                  final group = narrow.userIds.length > 1;
                  String? preview;
                  if (last != null) {
                    final text = messagePreview(context, last);
                    if (group && last.senderId != store.selfUserId) {
                      preview = '${store.users[last.senderId]?.fullName ?? last.senderName}: $text';
                    } else {
                      preview = text;
                    }
                  }
                  final leading = group
                      ? Avatar(name: title, icon: Icons.group_rounded, size: 50)
                      : UserAvatar(user: store.users[narrow.userIds.single], size: 50);
                  final typing = store.typing.typistsIn(narrow).isNotEmpty;
                  return ListRow(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                    leading: leading,
                    title: title,
                    titleSuffix: group
                        ? Text('${narrow.userIds.length + 1}',
                            style: TextStyle(
                                fontSize: 15, color: colors.textTertiary, fontWeight: FontWeight.w500))
                        : null,
                    subtitle: typing ? context.l10n.typing : preview,
                    subtitleColor: typing ? Theme.of(context).colorScheme.primary : null,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (last != null)
                          Text(
                            shortTime(context, last.time),
                            style: TextStyle(fontSize: 12, color: colors.textTertiary),
                          ),
                        const SizedBox(height: 6),
                        SizedBox(height: 20, child: UnreadBadge(count: unread)),
                      ],
                    ),
                    onTap: () => openPage(context, ChatPage(narrow: narrow, title: title)),
                  );
                },
              ),
      );
      },
    );
  }
}
