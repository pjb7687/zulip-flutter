import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import 'adaptive.dart';
import 'chat.dart';
import 'common.dart';
import 'theme.dart';

/// Opens [MessageSearchPage] for the whole organization: beside the list
/// on a computer or tablet, over it on a phone.
void openMessageSearch(BuildContext context) => openPage(context, const MessageSearchPage());

/// The search button in the chats and channels tabs' title bars.
class SearchButton extends StatelessWidget {
  const SearchButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.searchMessages,
    icon: const Icon(Icons.search_rounded),
    onPressed: () => openMessageSearch(context),
  );
}

/// Finds messages by their words: everywhere, or in one conversation
/// ([within], named [withinName]).  The results are messages from
/// anywhere, each under its conversation, which a tap opens.
class MessageSearchPage extends StatefulWidget {
  const MessageSearchPage({super.key, this.within, this.withinName});

  final Narrow? within;
  final String? withinName;

  @override
  State<MessageSearchPage> createState() => _MessageSearchPageState();
}

class _MessageSearchPageState extends State<MessageSearchPage> {
  final _controller = TextEditingController();
  String? _query;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search(String text) {
    final query = text.trim();
    setState(() => _query = query.isEmpty ? null : query);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = AppColors.of(context);
    final query = _query;
    final name = widget.withinName;
    return Scaffold(
      backgroundColor: colors.chatBackground,
      appBar: AppBar(
        backgroundColor: colors.chatBackground,
        titleSpacing: (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) ? 0 : 16,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: _search,
          decoration: InputDecoration(
            hintText: name == null ? l10n.searchMessages : l10n.searchIn(name),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => _controller.text.isEmpty
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: l10n.searchClear,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _controller.clear();
                        _search('');
                      },
                    ),
            ),
            isDense: true,
          ),
        ),
        actions: const [SizedBox(width: 12)],
      ),
      body: query == null
          ? EmptyState(icon: Icons.search_rounded, text: l10n.searchMessagesPrompt, detail: l10n.searchMessagesDetail)
          : ChatView(
              key: ValueKey(query),
              narrow: FilterNarrow.search(query, within: widget.within),
            ),
    );
  }
}
