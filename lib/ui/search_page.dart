import 'dart:async';

import 'package:flutter/services.dart';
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

  /// Where the search looks: the conversation it was opened from, until
  /// its chip is closed; then (or from the lists) everywhere.
  late Narrow? _within = widget.within;

  void _searchEverywhere() => setState(() => _within = null);

  /// Results follow the typing, once it pauses.
  Timer? _typing;
  static const _pause = Duration(milliseconds: 350);

  @override
  void dispose() {
    _typing?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _typing?.cancel();
    _typing = Timer(_pause, () {
      if (mounted) _search(text);
    });
  }

  /// Back to where the search was opened from: the list's empty pane on a
  /// computer or tablet, the list itself on a phone.
  void _close() => Navigator.of(context).maybePop();

  void _search(String text) {
    _typing?.cancel();
    final trimmed = text.trim();
    final query = trimmed.isEmpty ? null : trimmed;
    if (query != _query) setState(() => _query = query);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = AppColors.of(context);
    final query = _query;
    final theme = Theme.of(context);
    final within = _within;
    // The scope, as a filter at the start of the box.
    final scope = Padding(
      padding: const EdgeInsetsDirectional.only(start: 6, end: 8),
      child: InputChip(
        avatar: Icon(within == null ? Icons.public_rounded : Icons.filter_alt_outlined, size: 16),
        label: Text(
          within == null ? l10n.searchScopeAll : (widget.withinName ?? ''),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        labelStyle: theme.textTheme.labelMedium,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onDeleted: within == null ? null : _searchEverywhere,
        deleteButtonTooltipMessage: l10n.searchScopeRemove,
      ),
    );
    // Esc closes the search wherever the focus is on it.
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
      child: Scaffold(
        backgroundColor: colors.chatBackground,
        appBar: AppBar(
          backgroundColor: colors.chatBackground,
          titleSpacing: (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) ? 0 : 16,
          title: TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: _onChanged,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: l10n.searchMessages,
              prefixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Padding(padding: EdgeInsetsDirectional.only(start: 10), child: Icon(Icons.search_rounded)),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: scope),
                ],
              ),
              // Closes the search, as Esc does.
              suffixIcon: IconButton(
                tooltip: l10n.searchClose,
                icon: const Icon(Icons.close_rounded),
                onPressed: _close,
              ),
              isDense: true,
            ),
          ),
          actions: const [SizedBox(width: 12)],
        ),
        body: query == null
            ? EmptyState(icon: Icons.search_rounded, text: l10n.searchMessagesPrompt, detail: l10n.searchMessagesDetail)
            : ChatView(
                key: ValueKey((query, within)),
                narrow: FilterNarrow.search(query, within: within),
              ),
      ),
    );
  }
}
