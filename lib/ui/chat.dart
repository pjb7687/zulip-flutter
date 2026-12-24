import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/models.dart';
import '../api/uri_origin.dart';
import '../settings/widgets.dart' show Tr;
import '../store/message_list.dart';
import '../store/starred.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'channels_tab.dart';
import 'chat_info_page.dart';
import 'common.dart';
import 'compose.dart';
import 'content.dart';
import 'emoji_picker.dart';
import 'friends_tab.dart';
import 'image_viewer.dart';
import 'move_topic.dart';
import 'network_image.dart';
import 'poll.dart';
import 'rich_clipboard.dart';
import 'scheduled.dart';
import 'search_page.dart';
import 'theme.dart';

part 'message_actions.dart';

/// A full-screen conversation.
class ChatPage extends StatelessWidget {
  const ChatPage({super.key, required this.narrow, required this.title, this.subtitle, this.focus});

  final Narrow narrow;
  final String title;
  final String? subtitle;

  /// A message to open at, lit up; see [ChatView.focus].
  final int? focus;

  static Route<void> route(Narrow narrow, String title, {String? subtitle}) => MaterialPageRoute(
    builder: (_) => ChatPage(narrow: narrow, title: title, subtitle: subtitle),
  );

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final theme = Theme.of(context);
    final narrow = this.narrow;
    // A DM's title is its people's names, which can change (e.g. by SCIM)
    // while it is open.
    final title = narrow is DmNarrow ? dmTitle(context, store, narrow) : this.title;
    Widget? leading;
    if (narrow is DmNarrow) {
      leading = narrow.userIds.length == 1
          ? UserAvatar(user: store.users[narrow.userIds.single], size: 34, fallbackName: title)
          : Avatar(name: title, icon: Icons.group_rounded, size: 34);
    }
    return Scaffold(
      backgroundColor: AppColors.of(context).chatBackground,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).chatBackground,
        // Right after the back button; with none (the conversation beside
        // the list, on a tablet or computer), a margin from the edge.
        titleSpacing: (ModalRoute.of(context)?.impliesAppBarDismissal ?? false) ? 0 : 16,
        title: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: 10)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (narrow is DmNarrow)
            IconButton(
              tooltip: context.l10n.searchIn(title),
              icon: const Icon(Icons.search_rounded),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => MessageSearchPage(within: narrow, withinName: title),
                ),
              ),
            ),
          if (narrow is DmNarrow)
            IconButton(
              tooltip: context.l10n.chatInfo,
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: () => Navigator.push(context, ChatInfoPage.route(narrow)),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: ChatView(narrow: narrow, focus: focus),
    );
  }
}

/// A conversation's messages with a compose box under them.
class ChatView extends StatefulWidget {
  const ChatView({
    super.key,
    required this.narrow,
    this.active = true,
    this.onTopicTap,
    this.onTopicLongPress,
    this.defaultTopic,
    this.topics = const [],
    this.focus,
  });

  final Narrow narrow;

  /// A message to open at, lit up (a search result); without one, the
  /// view opens at the first unread message, if any.
  final int? focus;

  /// Whether the view is on screen; its messages are marked read only then.
  final bool active;

  /// For a whole channel: called with a topic when its header is tapped.
  final ValueChanged<String>? onTopicTap;

  /// For a whole channel: called with a topic when its header is held.
  final ValueChanged<String>? onTopicLongPress;

  /// For a whole channel: the topic to send to unless the user picks another.
  final String? defaultTopic;

  /// For a whole channel: its topics, newest first, to pick one to send to.
  final List<Topic> topics;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  MessageListModel? _model;
  StarredMessages? _starred;
  final _scroll = ScrollController();
  final _scrolledUp = ValueNotifier(false);

  /// The keys for the conversation (PgUp, PgDn): focus is here or in the
  /// view (the box, a message) for them to reach [build]'s shortcuts.
  final _keys = FocusNode(debugLabel: 'ChatView', skipTraversal: true);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _takeKeys();
  }

  /// On a computer, once shown: the keys come here, unless something
  /// is being typed elsewhere (the search box, whose results this is).
  void _takeKeys() {
    if (!isDesktop || !widget.active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _keys.hasFocus) return;
      final typing = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>();
      if (typing == null) _keys.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = StoreScope.of(context);
    if (_model == null || _model!.store != store) {
      _model?.dispose();
      _model = _newModel(store);
      _resetStarred(store);
    }
  }

  @override
  void didUpdateWidget(ChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.narrow != widget.narrow) {
      _model?.dispose();
      _model = _newModel(StoreScope.of(context));
      _resetStarred(StoreScope.of(context));
      _takeKeys();
    } else {
      _model!.active = widget.active;
      // Shown now (the assistant's tab picked): to its first unread.
      if (widget.active && !oldWidget.active) {
        _onModel();
        _takeKeys();
      }
    }
  }

  MessageListModel _newModel(ZulipStore store) {
    _lit = const {};
    _targetId = null;
    return MessageListModel(store, widget.narrow, active: widget.active, focus: widget.focus)..addListener(_onModel);
  }

  /// The message the view goes to once loaded (the first unread, or the
  /// one asked for), found by this key; and the messages lit up there.
  final _targetKey = GlobalKey();
  int? _targetId;
  Set<int> _lit = const {};

  void _onModel() {
    final model = _model;
    // Not while hidden (the assistant's tab not picked): it would be done unseen.
    if (model == null || model.loading || model.target == null || !widget.active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _goToTarget(model));
  }

  /// Scrolls up to [MessageListModel.target] (unless it is already wholly
  /// on screen, near the newest, say) and lights up the messages to see.
  Future<void> _goToTarget(MessageListModel model) async {
    final id = model.target;
    if (id == null || !identical(model, _model) || !mounted) return;
    model.target = null;
    setState(() => _targetId = id);
    await WidgetsBinding.instance.endOfFrame;
    // The list builds only what is near the screen: go up until the
    // message is built, then to just above it.
    for (var i = 0; i < 400 && mounted && _scroll.hasClients; i++) {
      final box = _targetKey.currentContext?.findRenderObject();
      if (box != null && box.attached) {
        final viewport = RenderAbstractViewport.of(box);
        // The list is reversed: at [top] the message's top meets the
        // screen's top; at [bottom], its bottom the screen's bottom.
        final top = viewport.getOffsetToReveal(box, 1).offset;
        final bottom = viewport.getOffsetToReveal(box, 0).offset;
        final position = _scroll.position;
        if (position.pixels < top || position.pixels > bottom) {
          final to = (top + 56).clamp(position.minScrollExtent, position.maxScrollExtent);
          if ((to - position.pixels).abs() > 4000) {
            _scroll.jumpTo(to);
          } else {
            await _scroll.animateTo(to, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
          }
        }
        break;
      }
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) break;
      _scroll.jumpTo((position.pixels + position.viewportDimension * 0.8).clamp(0, position.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || !identical(model, _model)) return;
    setState(() => _lit = model.highlight);
    // Once: a message built again later (scrolled away and back) stays as it is.
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    if (mounted && identical(model, _model)) setState(() => _lit = const {});
  }

  /// The starred messages, for the bar at the top: not for messages from
  /// anywhere (someone's), which have no conversation to pin them to.
  void _resetStarred(ZulipStore store) {
    _starred?.dispose();
    _starred = widget.narrow is FilterNarrow ? null : StarredMessages(store, widget.narrow);
  }

  void _onScroll() {
    // The list is reversed, so the oldest messages are at the max extent.
    if (_scroll.position.extentAfter < 600) _model?.fetchOlder();
    _scrolledUp.value = _scroll.offset > 400;
  }

  /// To the newest messages: the list is reversed, so offset 0.  From far
  /// up at once, from near by scrolling.
  void _scrollToBottom() {
    if (!_scroll.hasClients || _scroll.offset == 0) return;
    if (_scroll.offset > 4000) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
  }

  /// A page up (older) or down (newer), for PgUp and PgDn: the list is
  /// reversed, so older messages are at larger offsets.
  void _page(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final to = (position.pixels + direction * position.viewportDimension * 0.85).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _scroll.animateTo(to, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _model?.dispose();
    _starred?.dispose();
    _scroll.dispose();
    _scrolledUp.dispose();
    _keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = _model!;
    final colors = AppColors.of(context);
    // PgUp and PgDn scroll the messages, also while typing: closer to the
    // box than the app's text editing keys, these come first.
    return _droppable(
      CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _page(1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _page(-1),
        },
        child: Focus(
          focusNode: _keys,
          child: Listener(
            // A click in the conversation brings the keys here, if they are
            // not already in it (the box keeps them).
            onPointerDown: (_) {
              if (isDesktop && !_keys.hasFocus) _keys.requestFocus();
            },
            child: ColoredBox(
              color: colors.chatBackground,
              child: Column(
                children: [
                  if (_starred case final starred?) _StarredBar(starred: starred),
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ListenableBuilder(
                            listenable: model,
                            builder: (context, _) {
                              if (model.loading && model.messages.isEmpty) return const Loading();
                              if (model.error != null && model.messages.isEmpty) {
                                return EmptyState(
                                  icon: Icons.cloud_off_rounded,
                                  mascot: Mascot.puzzled,
                                  text: context.l10n.loadFailed,
                                  detail: '${model.error}',
                                  action: FilledButton(onPressed: model.fetchInitial, child: Text(context.l10n.retry)),
                                );
                              }
                              if (model.messages.isEmpty &&
                                  widget.narrow is FilterNarrow &&
                                  (widget.narrow as FilterNarrow).isSearch) {
                                return EmptyState(
                                  icon: Icons.search_off_rounded,
                                  mascot: Mascot.puzzled,
                                  text: context.l10n.noSearchResults,
                                );
                              }
                              if (model.messages.isEmpty) {
                                return EmptyState(
                                  icon: Icons.waving_hand_outlined,
                                  mascot: Mascot.hello,
                                  text: context.l10n.noMessages,
                                  detail: context.l10n.noMessagesDetail,
                                );
                              }
                              return _MessageList(
                                model: model,
                                controller: _scroll,
                                targetKey: _targetKey,
                                targetId: _targetId,
                                lit: _lit,
                                onTopicTap: widget.onTopicTap,
                                onTopicLongPress: widget.onTopicLongPress,
                              );
                            },
                          ),
                        ),
                        Positioned(
                          right: 14,
                          bottom: 12,
                          child: ValueListenableBuilder(
                            valueListenable: _scrolledUp,
                            builder: (context, up, _) => AnimatedScale(
                              scale: up ? 1 : 0,
                              duration: const Duration(milliseconds: 180),
                              child: Material(
                                color: colors.card,
                                shape: const CircleBorder(),
                                elevation: 3,
                                shadowColor: Colors.black26,
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _scrollToBottom,
                                  child: Padding(
                                    padding: const EdgeInsets.all(9),
                                    child: Icon(Icons.keyboard_arrow_down_rounded, color: colors.textSecondary),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Messages from anywhere (someone's, the starred) take none.
                  if (widget.narrow is! FilterNarrow) ...[
                    TypingIndicator(narrow: widget.narrow),
                    ScheduledBanner(narrow: widget.narrow),
                    ComposeBox(
                      narrow: widget.narrow,
                      defaultTopic: widget.defaultTopic,
                      topics: widget.topics,
                      onSend: _scrollToBottom,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Files dragged over the conversation on a computer: shown where they
  /// would go, and dropped, put in the box as a picked file is.
  bool _dragging = false;

  Widget _droppable(Widget child) {
    // Messages from anywhere (a search, the starred) have no box to take them.
    if (!isDesktop || widget.narrow is FilterNarrow) return child;
    // A page over this one (its info) is not where they would go.
    bool here() => widget.active && (ModalRoute.of(context)?.isCurrent ?? true);
    return DropTarget(
      enable: widget.active,
      onDragEntered: (_) {
        if (here()) setState(() => _dragging = true);
      },
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        if (!here()) return;
        final files = details.files.whereType<DropItemFile>().toList();
        if (files.length < details.files.length) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.dropNoFolders)));
        }
        ComposeBox.upload(widget.narrow, files);
      },
      child: Stack(
        children: [
          child,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(child: _DropHint(text: context.l10n.dropFiles)),
            ),
        ],
      ),
    );
  }
}

/// Over a conversation while files are dragged over it.
class _DropHint extends StatelessWidget {
  const _DropHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary, width: 2),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.upload_file_rounded, size: 48, color: scheme.primary),
          const SizedBox(height: 12),
          Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: scheme.primary)),
        ],
      ),
    );
  }
}

/// "Someone is typing", under the messages while anyone in [narrow] types.
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key, required this.narrow});

  final Narrow narrow;

  /// Who is typing, as a sentence; null if nobody is.
  static String? describe(BuildContext context, ZulipStore store, List<int> typists) {
    if (typists.isEmpty) return null;
    String name(int id) => store.users[id]?.fullName ?? context.l10n.unknownUser;
    return switch (typists.length) {
      1 => context.l10n.typingOne(name(typists[0])),
      2 => context.l10n.typingTwo(name(typists[0]), name(typists[1])),
      _ => context.l10n.typingMany,
    };
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    return ListenableBuilder(
      listenable: store.typing,
      builder: (context, _) {
        final text = describe(context, store, store.typing.typistsIn(narrow));
        return AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.bottomLeft,
          child: text == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
                  child: Row(
                    children: [
                      TypingDots(color: colors.textTertiary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: fontFamily, fontSize: 12.5, color: colors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

/// Three dots that rise and fall in turn.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, required this.color, this.size = 5});

  final Color color;
  final double size;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Builder(
            builder: (context) {
              // Each dot's bump comes a third of a beat after the last one's.
              final t = (_controller.value - i * 0.18) % 1.0;
              final bump = t < 0.4 ? Curves.easeInOut.transform(1 - (t - 0.2).abs() / 0.2) : 0.0;
              return Padding(
                padding: EdgeInsets.only(right: i < 2 ? widget.size * 0.6 : 0),
                child: Transform.translate(
                  offset: Offset(0, -bump * widget.size * 0.8),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color.withValues(alpha: 0.5 + 0.5 * bump),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    ),
  );
}

class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.model,
    required this.controller,
    required this.targetKey,
    this.targetId,
    this.lit = const {},
    this.onTopicTap,
    this.onTopicLongPress,
  });

  final MessageListModel model;
  final ScrollController controller;

  /// Given to the message the view is going to, [targetId].
  final GlobalKey targetKey;
  final int? targetId;

  /// Messages that flash, to be seen: the unread, or a search's find.
  final Set<int> lit;
  final ValueChanged<String>? onTopicTap;
  final ValueChanged<String>? onTopicLongPress;

  static const _groupGap = 300;

  @override
  Widget build(BuildContext context) {
    final store = model.store;
    final messages = model.messages;
    final count = messages.length;
    final showTopics = model.narrow is ChannelNarrow;
    // Messages from anywhere: where each conversation starts, with its name.
    final showConversations = model.narrow is FilterNarrow;
    String conversation(Message m) => m.streamId != null
        ? '${m.streamId}:${(m.topic ?? '').toLowerCase()}'
        : DmNarrow.ofMessage(m, store.selfUserId).key;
    bool sameTopic(Message a, Message b) => showConversations
        ? conversation(a) == conversation(b)
        : !showTopics || (a.topic ?? '').toLowerCase() == (b.topic ?? '').toLowerCase();
    final list = ListView.builder(
      controller: controller,
      reverse: true,
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      itemCount: count + 1,
      itemBuilder: (context, index) {
        if (index == count) {
          return model.fetchingOlder
              ? const Padding(padding: EdgeInsets.all(16), child: Loading())
              : const SizedBox(height: 8);
        }
        // Index 0 is the newest message, at the bottom.
        final i = count - 1 - index;
        final message = messages[i];
        final previous = i > 0 ? messages[i - 1] : null;
        final next = i < count - 1 ? messages[i + 1] : null;
        final newDay = previous == null || !DateUtils.isSameDay(previous.time, message.time);
        final newTopic =
            (showTopics || showConversations) && (previous == null || newDay || !sameTopic(previous, message));
        final startsGroup =
            newDay ||
            newTopic ||
            previous.senderId != message.senderId ||
            message.timestamp - previous.timestamp > _groupGap;
        final endsGroup =
            next == null ||
            next.senderId != message.senderId ||
            next.timestamp - message.timestamp > _groupGap ||
            !DateUtils.isSameDay(next.time, message.time) ||
            !sameTopic(message, next) ||
            next.reactions.isNotEmpty != message.reactions.isNotEmpty;
        return Column(
          key: ValueKey(message.id),
          children: [
            if (newDay) _DaySeparator(time: message.time),
            if (newTopic && showConversations)
              _ConversationHeader(message: message)
            else if (newTopic)
              _TopicHeader(
                topic: message.topic ?? '',
                muted: store.topicPolicy(message.streamId!, message.topic ?? '') == TopicPolicy.muted,
                onTap: onTopicTap,
                onLongPress: onTopicLongPress,
              ),
            _Flash(
              key: message.id == targetId ? targetKey : null,
              on: lit.contains(message.id),
              child: _MessageItem(
                message: message,
                mine: message.senderId == store.selfUserId,
                startsGroup: startsGroup,
                endsGroup: endsGroup,
                narrow: model.narrow,
                wide: model.narrow is! DmNarrow,
              ),
            ),
          ],
        );
      },
    );
    // On a computer the text can be selected with the mouse (and copied
    // with Ctrl+C); a right click opens the message's menu, not the
    // selection's.
    final shown = isDesktop ? _Selectable(child: list) : list;
    return _ModelScope(
      model: model,
      child: LoadedMessagesScope(messages: messages, child: shown),
    );
  }
}

/// Lights a message up for a moment, twice, when [on] turns true: the
/// unread on opening a conversation, or the message a search found.
class _Flash extends StatefulWidget {
  const _Flash({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<_Flash> createState() => _FlashState();
}

class _FlashState extends State<_Flash> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final _strength = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 12),
    TweenSequenceItem(tween: Tween(begin: 1, end: 0.3), weight: 14),
    TweenSequenceItem(tween: Tween(begin: 0.3, end: 1), weight: 14),
    TweenSequenceItem(tween: ConstantTween(1), weight: 20),
    TweenSequenceItem(tween: Tween(begin: 1, end: 0), weight: 40),
  ]).animate(_controller);

  @override
  void initState() {
    super.initState();
    if (widget.on) _controller.forward();
  }

  @override
  void didUpdateWidget(_Flash old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _strength,
      builder: (context, child) => DecoratedBox(
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16 * _strength.value)),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// The text selected with the mouse in the messages on screen, which the
/// message menu offers to copy.
String? _selectedText;

class _Selectable extends StatefulWidget {
  const _Selectable({required this.child});

  final Widget child;

  @override
  State<_Selectable> createState() => _SelectableState();
}

class _SelectableState extends State<_Selectable> {
  @override
  void dispose() {
    _selectedText = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectionArea(
    contextMenuBuilder: null,
    onSelectionChanged: (content) => _selectedText = content?.plainText,
    child: widget.child,
  );
}

/// Where a topic starts in a whole channel's messages: its name and a rule
/// across, like a section heading, so it doesn't read as a message.  Tap to
/// see only that topic; hold for its actions.
class _TopicHeader extends StatelessWidget {
  const _TopicHeader({required this.topic, this.muted = false, this.onTap, this.onLongPress});

  final String topic;

  /// Whether we muted this topic.
  final bool muted;
  final ValueChanged<String>? onTap;
  final ValueChanged<String>? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 16, 4),
      child: Row(
        children: [
          Flexible(
            flex: 3,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTap == null ? null : () => onTap!(topic),
              onLongPress: mobileLongPress(onLongPress == null ? null : () => onLongPress!(topic)),
              onSecondaryTap: desktopRightClick(onLongPress == null ? null : () => onLongPress!(topic)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tag_rounded, size: 16, color: primary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        topicLabel(context, topic),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: fontFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textSecondary,
                          fontStyle: topic.isEmpty ? FontStyle.italic : null,
                        ),
                      ),
                    ),
                    if (muted) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.volume_off_rounded, size: 14, color: colors.textTertiary),
                    ],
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

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: dark ? colors.fill : Colors.black.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            DateFormat.yMMMMEEEEd(context.localeName).format(time),
            style: TextStyle(fontFamily: fontFamily, fontSize: 12, color: colors.textSecondary, height: 1.2),
          ),
        ),
      ),
    );
  }
}

/// Whether a message is a picture and nothing else, to show it without
/// the bubble's padding.
bool _onlyImage(Message message) =>
    message.content.contains('message_inline_image') && plainText(message.content).isEmpty;

class _MessageItem extends StatelessWidget {
  const _MessageItem({
    required this.message,
    required this.mine,
    required this.startsGroup,
    required this.endsGroup,
    required this.narrow,
    this.wide = false,
  });

  final Message message;
  final bool mine;
  final bool startsGroup;
  final bool endsGroup;

  /// The conversation shown, whose pictures the image viewer goes through.
  final Narrow narrow;

  /// A channel's layout: no bubble; the avatar at the left, as large as a
  /// DM's, and beside it who sent it, when, and the text. DMs keep bubbles
  /// to the sides.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    if (!wide) return _sideBubble(context);
    final colors = AppColors.of(context);
    final store = StoreScope.of(context);
    final sender = store.users[message.senderId];
    final poll = PollData.of(message, store.selfUserId);
    final call = poll == null ? _CallLink.of(store, message) : null;
    // No bubble: the text sits on the background, ours like anyone else's.
    final contentColors = ContentColors.bubble(context, mine: false);
    final metaStyle = TextStyle(fontFamily: fontFamily, fontSize: 11.5, color: colors.textTertiary, height: 1.2);
    final starred = message.flags.contains('starred');
    final collapsed = message.flags.contains('collapsed');
    // The avatar as large as a DM's, in a column of its own; the name, the
    // time and the message beside it.
    final header = Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Flexible(
            child: _ToProfile(
              user: sender,
              message: message,
              narrow: narrow,
              child: Text(
                sender?.fullName ?? message.senderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w600, color: colors.text),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            [timeFormat(context).format(message.time), if (message.edited) context.l10n.edited].join(' · '),
            style: metaStyle,
          ),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: mobileLongPress(() => _showActions(context, message)),
      onSecondaryTap: desktopRightClick(() => _showActions(context, message)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, startsGroup ? 12 : 4, 14, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 40,
              child: startsGroup
                  ? _ToProfile(
                      user: sender,
                      message: message,
                      narrow: narrow,
                      child: UserAvatar(user: sender, size: 38, fallbackName: message.senderName, presence: false),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (startsGroup) header,
                  if (collapsed)
                    _Collapsed(message: message, colors: contentColors)
                  else if (poll != null)
                    PollCard(message: message, poll: poll, colors: contentColors)
                  else if (call != null)
                    _CallCard(call: call, colors: contentColors)
                  else
                    ImageGalleryScope(
                      messageId: message.id,
                      narrow: narrow,
                      child: MessageContent(html: message.content, colors: contentColors),
                    ),
                  if (!startsGroup && message.edited)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(context.l10n.edited, style: metaStyle),
                    ),
                  if (message.reactions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ReactionChips(message: message),
                      ),
                    ),
                ],
              ),
            ),
            if (starred) ...[const SizedBox(width: 4), _StarMark(message: message)],
          ],
        ),
      ),
    );
  }

  /// A DM's layout: bubbles to the sides, the avatar beside them.
  Widget _sideBubble(BuildContext context) {
    final colors = AppColors.of(context);
    final store = StoreScope.of(context);
    final sender = store.users[message.senderId];
    final poll = PollData.of(message, store.selfUserId);
    final call = poll == null ? _CallLink.of(store, message) : null;
    final maxBubble = MediaQuery.sizeOf(context).width * (poll != null ? 0.8 : 0.7);
    final collapsed = message.flags.contains('collapsed');
    final starred = message.flags.contains('starred');
    final imageOnly = !collapsed && poll == null && call == null && _onlyImage(message);
    final contentColors = ContentColors.bubble(context, mine: mine);

    const big = Radius.circular(18);
    const small = Radius.circular(5);
    final radius = BorderRadius.only(
      topLeft: !mine && startsGroup ? small : big,
      topRight: mine && startsGroup ? small : big,
      bottomLeft: big,
      bottomRight: big,
    );
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxBubble),
      child: Container(
        padding: imageOnly ? const EdgeInsets.all(3) : const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: mine ? colors.bubbleMine : colors.bubbleOther,
          borderRadius: radius,
          boxShadow: mine || Theme.of(context).brightness == Brightness.dark
              ? null
              : [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 2, offset: const Offset(0, 1))],
        ),
        child: collapsed
            ? _Collapsed(message: message, colors: contentColors)
            : poll != null
            ? PollCard(message: message, poll: poll, colors: contentColors)
            : call != null
            ? _CallCard(call: call, colors: contentColors)
            : ImageGalleryScope(
                messageId: message.id,
                narrow: narrow,
                child: MessageContent(html: message.content, colors: contentColors),
              ),
      ),
    );

    final meta = endsGroup || starred
        ? Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Column(
              crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (starred) _StarMark(message: message),
                if (!endsGroup)
                  const SizedBox.shrink()
                else if (message.edited)
                  Text(context.l10n.edited, style: TextStyle(fontSize: 10.5, color: colors.textTertiary, height: 1.2)),
                if (endsGroup)
                  Text(
                    timeFormat(context).format(message.time),
                    style: TextStyle(fontSize: 11, color: colors.textTertiary, height: 1.2),
                  ),
              ],
            ),
          )
        : null;

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: mine
          ? [
              if (meta != null) ...[meta, const SizedBox(width: 6)],
              Flexible(child: bubble),
            ]
          : [
              Flexible(child: bubble),
              if (meta != null) ...[const SizedBox(width: 6), meta],
            ],
    );

    final body = Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!mine && startsGroup)
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 5),
            child: _ToProfile(
              user: sender,
              message: message,
              narrow: narrow,
              child: Text(
                sender?.fullName ?? message.senderName,
                style: TextStyle(
                  fontFamily: fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
        GestureDetector(
          onLongPress: mobileLongPress(() => _showActions(context, message)),
          onSecondaryTap: desktopRightClick(() => _showActions(context, message)),
          child: row,
        ),
        if (message.reactions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: ReactionChips(message: message),
          ),
      ],
    );

    if (mine) {
      return Padding(
        padding: EdgeInsets.fromLTRB(60, startsGroup ? 10 : 3, 14, 0),
        child: Align(alignment: Alignment.centerRight, child: body),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(12, startsGroup ? 12 : 3, 40, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: startsGroup
                ? _ToProfile(
                    user: sender,
                    message: message,
                    narrow: narrow,
                    child: UserAvatar(user: sender, size: 38, fallbackName: message.senderName, presence: false),
                  )
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: body),
          ),
        ],
      ),
    );
  }
}

/// A message's sender's avatar or name: a tap shows what to do about them
/// (their card on a computer, their profile on a phone).
class _ToProfile extends StatelessWidget {
  const _ToProfile({required this.user, required this.message, required this.narrow, required this.child});

  /// Null for someone the organization no longer lists: no profile then.
  final User? user;
  final Message message;
  final Narrow narrow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final user = this.user;
    if (user == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapUp: (details) =>
            showUserMenu(context, user, position: details.globalPosition, replyIn: narrow, replyTopic: message.topic),
        child: child,
      ),
    );
  }
}

/// A message that is only a link to a call on the organization's Jitsi server.
class _CallLink {
  const _CallLink(this.url, {required this.voice});

  final Uri url;
  final bool voice;

  static final _onlyLink = RegExp(r'^<p><a href="([^"]+)"[^>]*>[^<]*</a></p>$');

  static _CallLink? of(ZulipStore store, Message message) {
    final base = store.jitsiBase;
    if (base == null) return null;
    final href = _onlyLink.firstMatch(message.content.trim())?.group(1);
    if (href == null) return null;
    final url = Uri.tryParse(href.replaceAll('&amp;', '&'));
    if (url == null || url.originOrNull != base.origin || !url.path.startsWith(base.path)) return null;
    if (url.path.length <= base.path.length + 1) return null;
    return _CallLink(url, voice: url.fragment.contains('startWithVideoMuted=true'));
  }
}

class _CallCard extends StatelessWidget {
  const _CallCard({required this.call, required this.colors});

  final _CallLink call;
  final ContentColors colors;

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: c.codeBackground, shape: BoxShape.circle),
          child: Icon(call.voice ? Icons.call_rounded : Icons.videocam_rounded, size: 21, color: c.text),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            call.voice ? context.l10n.callVoice : context.l10n.callVideo,
            style: TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600, color: c.text),
          ),
        ),
        const SizedBox(width: 14),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: c.text,
            foregroundColor: c.text.computeLuminance() > 0.5 ? Colors.black : Colors.white,
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          onPressed: () => launchUrl(call.url, mode: LaunchMode.externalApplication),
          child: Text(context.l10n.callJoin),
        ),
      ],
    );
  }
}

/// An emoji from a reaction, as characters or the custom emoji's image.
class ReactionEmoji extends StatelessWidget {
  const ReactionEmoji({super.key, required this.reaction, this.size = 16});

  final Reaction reaction;
  final double size;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final image = store.emojiImage(reaction);
    if (image != null) {
      return networkImage(
        image.toString(),
        headers: store.headersFor(image),
        width: size + 2,
        height: size + 2,
        errorBuilder: (_, _, _) => Text(':${reaction.emojiName}:'),
      );
    }
    final chars = reaction.reactionType == 'unicode_emoji' ? emojiCharacters(reaction.emojiCode) : null;
    return Text(chars ?? ':${reaction.emojiName}:', style: TextStyle(fontSize: size, height: 1.15));
  }
}

/// A message's reactions, one chip per emoji; tap one to join or leave it.
/// Who reacted shows in a tooltip: on a computer under the mouse, on a
/// phone while the chip is held.
class ReactionChips extends StatelessWidget {
  const ReactionChips({super.key, required this.message});

  final Message message;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    final groups = <String, List<Reaction>>{};
    for (final r in message.reactions) {
      (groups[r.key] ??= []).add(r);
    }
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (final group in groups.values)
          Builder(
            builder: (context) {
              final mine = group.any((r) => r.userId == store.selfUserId);
              final names = [for (final r in group) store.users[r.userId]?.fullName ?? '?'];
              return Tooltip(
                message: context.l10n.reactedWith(_nameList(context, names), ':${group.first.emojiName}:'),
                waitDuration: const Duration(milliseconds: 300),
                child: Material(
                  color: mine ? primary.withValues(alpha: 0.12) : colors.card,
                  shape: StadiumBorder(
                    side: BorderSide(color: mine ? primary.withValues(alpha: 0.55) : colors.divider),
                  ),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => _toggle(context, store, message, group.first),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 3, 9, 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ReactionEmoji(reaction: group.first, size: 14),
                          const SizedBox(width: 4),
                          Text(
                            '${group.length}',
                            style: TextStyle(
                              fontFamily: fontFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: mine ? primary : colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  /// "A, B and C" in English; "A, B, C" in Korean.
  static String _nameList(BuildContext context, List<String> names) {
    if (names.length < 2 || context.l10n.localeName == 'ko') return names.join(', ');
    return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  }
}

Future<void> _toggle(BuildContext context, ZulipStore store, Message message, Reaction reaction) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  try {
    await store.toggleReaction(message, reaction);
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.reactionFailed('$e'))));
  }
}

Future<void> _deleteMessage(BuildContext context, ZulipStore store, Message message) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final ok = await confirm(
    context,
    title: l10n.deleteMessageConfirm,
    message: l10n.deleteMessageDetail,
    action: l10n.delete,
    destructive: true,
  );
  if (!ok) return;
  try {
    await store.api.deleteMessage(message.id);
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
  }
}

/// Edits one of our messages in a sheet, starting from what we wrote.
Future<void> _editMessage(BuildContext context, ZulipStore store, Message message) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final String raw;
  try {
    raw = await store.api.getRawContent(message.id);
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
    return;
  }
  if (!context.mounted) return;
  final content = await showSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _EditSheet(initial: raw),
  );
  if (content == null || content.trim().isEmpty || content.trim() == raw.trim()) return;
  try {
    await store.api.editMessage(message.id, content.trim());
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
  }
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.initial});

  final String initial;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.editMessageTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            minLines: 2,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            style: theme.textTheme.bodyLarge!.copyWith(fontSize: 15.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: () => Navigator.pop(context),
                  child: Text(l10n.cancel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    onPressed: _controller.text.trim().isEmpty ? null : () => Navigator.pop(context, _controller.text),
                    child: Text(l10n.save),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Quick reactions, as Zulip names them.
const _quickReactions = [
  ('+1', '1f44d'),
  ('heart', '2764'),
  ('joy', '1f602'),
  ('tada', '1f389'),
  ('open_mouth', '1f62e'),
  ('cry', '1f622'),
];

Future<void> _showActions(BuildContext context, Message message) async {
  if (isDesktop) return _showActionsMenu(context, message);
  HapticFeedback.mediumImpact();
  final store = StoreScope.of(context);
  final l10n = context.l10n;
  final colors = AppColors.of(context);
  final actions = _messageActions(context, message);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final (name, code) in _quickReactions)
                    Builder(
                      builder: (_) {
                        final reaction = Reaction(
                          emojiName: name,
                          emojiCode: code,
                          reactionType: 'unicode_emoji',
                          userId: store.selfUserId,
                        );
                        final picked = message.reactions.any(
                          (r) => r.key == reaction.key && r.userId == store.selfUserId,
                        );
                        return Material(
                          color: picked ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.14) : colors.fill,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _toggle(context, store, message, reaction);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(emojiCharacters(code)!, style: const TextStyle(fontSize: 24, height: 1.1)),
                            ),
                          ),
                        );
                      },
                    ),
                  Material(
                    color: colors.fill,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () async {
                        Navigator.pop(sheetContext);
                        final choice = await showEmojiPicker(context);
                        if (choice == null || !context.mounted) return;
                        _toggle(context, store, message, choice.toReaction(store.selfUserId));
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(11),
                        child: Tooltip(
                          message: l10n.emojiMore,
                          child: Icon(Icons.add_reaction_outlined, size: 24, color: colors.textSecondary),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final (i, a) in actions.indexed) ...[
              if (a.dividerBefore || i == 0) Divider(indent: 20, endIndent: 20, color: colors.divider),
              ListTile(
                dense: true,
                visualDensity: const VisualDensity(vertical: -1),
                leading: Icon(a.icon, color: a.destructive ? colors.badge : a.iconColor),
                title: Text(a.label, style: TextStyle(fontSize: 15, color: a.destructive ? colors.badge : null)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  a.onTap();
                },
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

/// A message's actions on a computer: the menu at the mouse, the quick
/// reactions on top, as the phone's sheet has them.
Future<void> _showActionsMenu(BuildContext context, Message message) {
  final store = StoreScope.of(context);
  final l10n = context.l10n;
  final colors = AppColors.of(context);
  final primary = Theme.of(context).colorScheme.primary;
  final selected = (_selectedText?.trim().isEmpty ?? true) ? null : _selectedText;
  return showContextMenu(
    context,
    keepFocus: selected != null,
    header: (close) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (name, code) in _quickReactions)
          Builder(
            builder: (_) {
              final reaction = Reaction(
                emojiName: name,
                emojiCode: code,
                reactionType: 'unicode_emoji',
                userId: store.selfUserId,
              );
              final picked = message.reactions.any((r) => r.key == reaction.key && r.userId == store.selfUserId);
              return IconButton(
                style: IconButton.styleFrom(backgroundColor: picked ? primary.withValues(alpha: 0.14) : null),
                onPressed: () {
                  close();
                  _toggle(context, store, message, reaction);
                },
                icon: Text(emojiCharacters(code)!, style: const TextStyle(fontSize: 20, height: 1.1)),
              );
            },
          ),
        IconButton(
          tooltip: l10n.emojiMore,
          onPressed: () async {
            close();
            final choice = await showEmojiPicker(context);
            if (choice == null || !context.mounted) return;
            _toggle(context, store, message, choice.toReaction(store.selfUserId));
          },
          icon: Icon(Icons.add_reaction_outlined, size: 22, color: colors.textSecondary),
        ),
      ],
    ),
    actions: _messageActions(context, message, selected: selected),
  );
}
