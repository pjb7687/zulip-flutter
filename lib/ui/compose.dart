import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/models.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'clipboard_files.dart';
import 'common.dart';
import 'compose_suggestions.dart';
import 'emoji_picker.dart';
import 'poll.dart';
import 'rich_clipboard.dart';
import 'scheduled.dart';
import 'theme.dart';
import 'topic_picker.dart';

/// Where to write a message: for a whole channel, a topic button above it;
/// a + button for photos, the camera, files, polls and calls; an emoji
/// button; and send.
class ComposeBox extends StatefulWidget {
  const ComposeBox({super.key, required this.narrow, this.defaultTopic, this.topics = const [], this.onSend});

  final Narrow narrow;

  /// For a whole channel, the topic to send to at first.
  final String? defaultTopic;

  /// For a whole channel, its topics, newest first, to pick from.
  final List<Topic> topics;

  /// As a message is sent: the conversation goes to its newest messages.
  final VoidCallback? onSend;

  /// The boxes open now, the latest last.
  static final _open = <_ComposeBoxState>[];

  /// Text for a box not open yet, by its conversation.
  static final _pending = <Narrow, ({String text, String? topic, bool block})>{};

  /// Writes [text] into the box of [narrow] (a quote, a mention) at the
  /// cursor, on lines of its own if [block]; for a whole channel, to
  /// [topic]. A box that is not open yet gets it when it opens.
  static void insert(Narrow narrow, String text, {String? topic, bool block = false}) {
    for (final box in _open.reversed) {
      if (box.widget.narrow == narrow) {
        box._receive(text, topic, block);
        return;
      }
    }
    _pending[narrow] = (text: text, topic: topic, block: block);
  }

  /// Uploads [files] from the box of [narrow], as if picked there: dropped
  /// on the conversation.
  static void upload(Narrow narrow, List<XFile> files) {
    for (final box in _open.reversed) {
      if (box.widget.narrow == narrow) {
        box._upload(files);
        return;
      }
    }
  }

  @override
  State<ComposeBox> createState() => _ComposeBoxState();
}

class _ComposeBoxState extends State<ComposeBox> {
  final _controller = TextEditingController();
  // On a computer Enter sends and Shift+Enter starts a new line.
  late final _focus = FocusNode(onKeyEvent: _onKey);
  String _topic = '';
  bool _topicPicked = false;
  bool _sending = false;

  /// The mention or command being typed, for the menu over the box.
  SuggestionTrigger? _trigger;

  /// Tab going through the suggestions shown before it, as zsh does: what
  /// was being completed, those suggestions, the one in the text now, and
  /// the text before the first Tab (Esc puts it back).
  ({SuggestionTrigger trigger, List<Suggestion> list, int index, TextEditingValue before})? _cycle;

  /// While Tab writes a suggestion, so the change doesn't end the cycle.
  bool _cycling = false;

  /// Files being uploaded, by name.
  final List<String> _uploading = [];

  late ZulipStore _store;

  @override
  void initState() {
    super.initState();
    _topic = widget.defaultTopic ?? '';
    _controller.addListener(_updateTrigger);
    ComposeBox._open.add(this);
    if (ComposeBox._pending.remove(widget.narrow) case final p?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _receive(p.text, p.topic, p.block);
      });
    }
    // Starts following the clipboard, for the menu's Paste of files.
    ClipboardFiles.instance.refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = StoreScope.of(context);
  }

  void _receive(String text, String? topic, bool block) {
    if (topic != null && widget.narrow is ChannelNarrow) {
      setState(() {
        _topic = topic;
        _topicPicked = true;
      });
    }
    _insert(text, block: block);
    _focus.requestFocus();
  }

  @override
  void didUpdateWidget(ComposeBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_topicPicked && widget.defaultTopic != oldWidget.defaultTopic) {
      setState(() => _topic = widget.defaultTopic ?? '');
    }
  }

  @override
  void dispose() {
    ComposeBox._open.remove(this);
    _store.typingNotifier.stop();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// For a whole channel, whether it takes messages without a topic
  /// ("주제 없음"): `allow_empty_topic`, `disable_empty_topic` or
  /// `empty_topic_only`.  Null elsewhere.
  String? get _topicsPolicy => switch (widget.narrow) {
    ChannelNarrow(:final streamId) => _store.topicsPolicy(streamId),
    _ => null,
  };

  bool get _emptyTopicAllowed => _topicsPolicy != 'disable_empty_topic';

  /// Where a message goes: for a whole channel, the picked topic.
  Narrow get _destination => switch (widget.narrow) {
    ChannelNarrow(:final streamId) when _topicsPolicy == 'empty_topic_only' => TopicNarrow(streamId, ''),
    ChannelNarrow(:final streamId) => TopicNarrow(streamId, _topic.trim()),
    final other => other,
  };

  /// For a channel that needs a topic, asks for one if there is none yet.
  /// False if the user gave none.
  Future<bool> _ensureTopic() async {
    if (widget.narrow is! ChannelNarrow || _emptyTopicAllowed || _topic.trim().isNotEmpty) return true;
    await _pickTopic();
    return _topic.trim().isNotEmpty;
  }

  /// Where typing notices go, if anywhere.
  Narrow? get _typingTarget => switch (widget.narrow) {
    ChannelNarrow() when _topic.trim().isEmpty && !_emptyTopicAllowed => null,
    DmNarrow(:final userIds) when userIds.length == 1 && userIds.single == _store.selfUserId => null,
    _ => _destination,
  };

  void _onTextChanged(String text) {
    final target = _typingTarget;
    if (target == null) return;
    if (text.trim().isEmpty) {
      _store.typingNotifier.stop();
    } else {
      _store.typingNotifier.keystroke(target);
    }
  }

  Future<bool> _sendContent(String content) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    if (!await _ensureTopic()) return false;
    widget.onSend?.call();
    try {
      await _store.sendMessage(_destination, content);
      return true;
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.sendFailed('$e'))));
      return false;
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (_onCompletionKey(event.logicalKey) case final handled?) return handled;
    if (!isDesktop || event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey != LogicalKeyboardKey.enter && event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    // A word still being composed (Korean, Japanese) is the input method's.
    if (HardwareKeyboard.instance.isShiftPressed || _controller.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _controller.clear();
    _store.typingNotifier.stop();
    final sent = await _sendContent(text);
    if (!sent && _controller.text.isEmpty) _controller.text = text;
    if (mounted) setState(() => _sending = false);
  }

  /// Asks when to send what is written, and has the server send it then.
  Future<void> _schedule() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final text = _controller.text.trim();
    if (text.isEmpty) {
      showError(messenger, l10n.scheduleNeedsText);
      return;
    }
    if (_sending || !await _ensureTopic() || !mounted) return;
    final at = await pickScheduleTime(context);
    if (at == null || !mounted) return;
    final when = scheduleLabel(context, at);
    setState(() => _sending = true);
    try {
      await _store.api.scheduleMessage(_destination, text, at);
      if (_controller.text.trim() == text) _controller.clear();
      _store.typingNotifier.stop();
      messenger.showSnackBar(SnackBar(content: Text(l10n.scheduledFor(when))));
    } on Object catch (e) {
      showError(messenger, l10n.actionFailed('$e'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // Mentions and commands.

  void _updateTrigger() {
    // Typing (or moving the cursor) keeps the suggestion Tab put in.
    if (_cycle != null && !_cycling) setState(() => _cycle = null);
    final value = _controller.value;
    final trigger = value.selection.isCollapsed ? suggestionTrigger(value.text, value.selection.baseOffset) : null;
    if (trigger != _trigger) setState(() => _trigger = trigger);
  }

  /// Tab and Shift+Tab go through the suggestions; while they do, Enter
  /// takes the one in the text and Esc puts back what was typed.  Null: not
  /// a completion key now.
  KeyEventResult? _onCompletionKey(LogicalKeyboardKey key) {
    if (_controller.value.composing.isValid) return null;
    final cycle = _cycle;
    if (key == LogicalKeyboardKey.tab) {
      final back = HardwareKeyboard.instance.isShiftPressed;
      if (cycle != null) {
        final n = cycle.list.length;
        _writeCompletion((
          trigger: cycle.trigger,
          list: cycle.list,
          index: (cycle.index + (back ? n - 1 : 1)) % n,
          before: cycle.before,
        ));
        return KeyEventResult.handled;
      }
      final trigger = _trigger;
      if (trigger == null) return null;
      final list = _suggestions(trigger);
      if (list.isEmpty) return null;
      _writeCompletion((trigger: trigger, list: list, index: back ? list.length - 1 : 0, before: _controller.value));
      return KeyEventResult.handled;
    }
    if (cycle == null) return null;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      setState(() => _cycle = null);
      cycle.list[cycle.index].apply(cycle.trigger);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _cycling = true;
      _controller.value = cycle.before;
      _cycling = false;
      setState(() => _cycle = null);
      return KeyEventResult.handled;
    }
    return null;
  }

  /// Puts the cycle's current suggestion in place of what it completes.
  void _writeCompletion(
    ({SuggestionTrigger trigger, List<Suggestion> list, int index, TextEditingValue before}) cycle,
  ) {
    final value = _controller.value;
    final end = value.selection.isCollapsed ? value.selection.baseOffset : value.text.length;
    final insert = cycle.list[cycle.index].completion;
    _cycling = true;
    _controller.value = TextEditingValue(
      text: value.text.replaceRange(cycle.trigger.start, end, insert),
      selection: TextSelection.collapsed(offset: cycle.trigger.start + insert.length),
    );
    _cycling = false;
    setState(() => _cycle = cycle);
  }

  /// Puts [insert] in place of what [trigger] completes.
  void _complete(SuggestionTrigger trigger, String insert) {
    final value = _controller.value;
    final end = value.selection.isCollapsed ? value.selection.baseOffset : value.text.length;
    final text = value.text.replaceRange(trigger.start, end, insert);
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: trigger.start + insert.length),
    );
    _focus.requestFocus();
  }

  List<Suggestion> _suggestions(SuggestionTrigger trigger) {
    if (trigger.channel) return channelSuggestions(_store, trigger.query, insert: _complete);
    if (!trigger.command) {
      return mentionSuggestions(context, _store, _destination, trigger.query, insert: _complete);
    }
    final l10n = context.l10n;
    final jitsi = _store.jitsiBase;
    final commands = <(String, IconData, String, void Function(SuggestionTrigger))>[
      ('me', Icons.emoji_people_rounded, l10n.commandMe, (t) => _complete(t, '/me ')),
      (
        'poll',
        Icons.poll_outlined,
        l10n.attachPoll,
        (t) {
          _complete(t, '');
          _createPoll();
        },
      ),
      if (jitsi != null) ...[
        (
          'video',
          Icons.videocam_outlined,
          l10n.attachVideoCall,
          (t) {
            _complete(t, '');
            _startCall(jitsi);
          },
        ),
        (
          'voice',
          Icons.call_outlined,
          l10n.attachVoiceCall,
          (t) {
            _complete(t, '');
            _startCall(jitsi, voice: true);
          },
        ),
      ],
    ];
    return [
      for (final (name, icon, description, run) in commands)
        if (name.startsWith(trigger.query))
          Suggestion(
            title: '/$name',
            subtitle: description,
            leading: SuggestionIcon(icon),
            apply: run,
            completion: '/$name',
          ),
    ];
  }

  /// Puts [text] where the cursor is, on its own line if [block].
  void _insert(String text, {bool block = false}) {
    final value = _controller.value;
    final selection = value.selection.isValid ? value.selection : TextSelection.collapsed(offset: value.text.length);
    final before = value.text.substring(0, selection.start);
    final after = value.text.substring(selection.end);
    var insert = text;
    if (block) {
      if (before.isNotEmpty && !before.endsWith('\n')) insert = '\n$insert';
      if (after.isEmpty || !after.startsWith('\n')) insert = '$insert\n';
    }
    _controller.value = TextEditingValue(
      text: before + insert + after,
      selection: TextSelection.collapsed(offset: before.length + insert.length),
    );
  }

  // Topic.

  Future<void> _pickTopic() async {
    final streamId = (widget.narrow as ChannelNarrow).streamId;
    final topic = await showTopicPicker(
      context,
      streamId: streamId,
      topics: widget.topics,
      current: _topic,
      allowEmpty: _emptyTopicAllowed,
    );
    if (topic == null || !mounted) return;
    setState(() {
      _topic = topic;
      _topicPicked = true;
    });
    _focus.requestFocus();
  }

  // Emoji.

  Future<void> _pickEmoji() async {
    final choice = await showEmojiPicker(context);
    if (choice == null || !mounted) return;
    _insert(choice.isUnicode ? choice.text : '${choice.text} ');
    _focus.requestFocus();
  }

  // Attachments.

  Future<void> _showAttachments() async {
    final l10n = context.l10n;
    final jitsi = _store.jitsiBase;
    await showActionSheet(
      context,
      actions: [
        SheetAction(icon: Icons.photo_library_outlined, label: l10n.attachPhoto, onTap: _pickMedia),
        SheetAction(icon: Icons.photo_camera_outlined, label: l10n.attachCamera, onTap: _takePhoto),
        SheetAction(icon: Icons.attach_file_rounded, label: l10n.attachFile, onTap: _pickFiles),
        SheetAction(icon: Icons.poll_outlined, label: l10n.attachPoll, onTap: _createPoll),
        SheetAction(icon: Icons.schedule_send_outlined, label: l10n.scheduleSend, onTap: _schedule),
        if (jitsi != null) ...[
          SheetAction(icon: Icons.videocam_outlined, label: l10n.attachVideoCall, onTap: () => _startCall(jitsi)),
          SheetAction(
            icon: Icons.call_outlined,
            label: l10n.attachVoiceCall,
            onTap: () => _startCall(jitsi, voice: true),
          ),
        ],
      ],
    );
  }

  Future<void> _pickMedia() async {
    final files = await ImagePicker().pickMultipleMedia();
    await _upload(files);
  }

  Future<void> _takePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2560,
      maxHeight: 2560,
      imageQuality: 88,
    );
    if (photo != null) await _upload([photo]);
  }

  Future<void> _pickFiles() async {
    final files = await FilePicker.pickFiles();
    await _upload([for (final f in files) f.xFile]);
  }

  static const _insertableTypes = [
    ...kDefaultContentInsertionMimeTypes,
    'image/svg+xml',
    'video/mp4',
    'application/pdf',
  ];

  Future<void> _insertContent(KeyboardInsertedContent content) async {
    final data = content.data;
    if (data == null || data.isEmpty) return;
    await _upload([
      // The name goes in the path too: see ClipboardFiles.read.
      XFile.fromData(
        data,
        path: pastedName(content.mimeType),
        name: pastedName(content.mimeType),
        mimeType: content.mimeType,
        length: data.length,
      ),
    ]);
  }

  /// The text field's menu, whose Paste takes an image or a file from the
  /// clipboard too.  Flutter's own Paste takes text only, and isn't there
  /// at all when the clipboard holds no text.
  Widget _contextMenu(BuildContext context, EditableTextState state) {
    final items = state.contextMenuButtonItems;
    final hadPaste = items.any((item) => item.type == ContextMenuButtonType.paste);
    if (hadPaste || ClipboardFiles.instance.hasFile) {
      items.removeWhere((item) => item.type == ContextMenuButtonType.paste);
      items.add(
        ContextMenuButtonItem(
          type: ContextMenuButtonType.paste,
          onPressed: () {
            state.hideToolbar();
            _paste();
          },
        ),
      );
    }
    return AdaptiveTextSelectionToolbar.buttonItems(anchors: state.contextMenuAnchors, buttonItems: items);
  }

  Future<void> _pasteFile() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      final file = await ClipboardFiles.instance.read();
      if (file != null) {
        await _upload([file]);
        return;
      }
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.actionFailed('$e'))));
      return;
    }
    // Not a file after all: paste text as usual.
    await _pasteText();
  }

  /// Paste, from the menu or the keyboard: a file, or text, rich text as
  /// Markdown (rich_clipboard.dart).
  Future<void> _paste() => ClipboardFiles.instance.hasFile ? _pasteFile() : _pasteText();

  Future<void> _pasteText() async {
    final text = await RichClipboard.pasteText();
    if (text != null && text.isNotEmpty && mounted) _insert(text);
  }

  /// Uploads [files] one after another, putting a link to each in the
  /// message for the user to send, with words of their own if they like.
  Future<void> _upload(List<XFile> files) async {
    if (files.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final limit = _store.maxFileUploadSizeMib;
    for (final file in files) {
      final name = file.name;
      final length = await file.length();
      if (limit != null && length > limit * 1024 * 1024) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.uploadTooBig(name, limit))));
        continue;
      }
      if (!mounted) return;
      setState(() => _uploading.add(name));
      try {
        final url = await _store.api.uploadFile(file.openRead(), length, name);
        if (!mounted) return;
        _insert('[${name.replaceAll(RegExp(r'[\[\]]'), '')}]($url)', block: true);
      } on Object catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.uploadFailed(name, '$e'))));
      } finally {
        if (mounted) setState(() => _uploading.remove(name));
      }
    }
    if (mounted) _focus.requestFocus();
  }

  Future<void> _createPoll() async {
    final content = await showCreatePoll(context);
    if (content != null && mounted) await _sendContent(content);
  }

  /// Starts a Jitsi Meet call: sends its link here, then joins it.
  Future<void> _startCall(Uri base, {bool voice = false}) async {
    final l10n = context.l10n;
    final random = Random.secure();
    final id = [for (var i = 0; i < 15; i++) i == 0 ? 1 + random.nextInt(9) : random.nextInt(10)].join();
    final path = base.path.endsWith('/') ? '${base.path}$id' : '${base.path}/$id';
    final url = base.replace(path: path, fragment: 'config.startWithVideoMuted=$voice');
    final label = voice ? l10n.callVoiceLink : l10n.callVideoLink;
    if (await _sendContent('[$label]($url)')) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final channelWide = widget.narrow is ChannelNarrow && _topicsPolicy != 'empty_topic_only';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: colors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_cycle case final cycle?) ...[
              SuggestionPanel(trigger: cycle.trigger, suggestions: cycle.list, selected: cycle.index),
              Divider(height: 1, color: colors.divider),
            ] else if (_trigger case final trigger?)
              if (_suggestions(trigger) case final suggestions when suggestions.isNotEmpty) ...[
                SuggestionPanel(trigger: trigger, suggestions: suggestions),
                Divider(height: 1, color: colors.divider),
              ],
            // Where the message goes, as a line of its own like a mail's "To":
            // a label, the topic, and a chevron to change it.
            if (channelWide) ...[
              InkWell(
                onTap: _pickTopic,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  child: Row(
                    children: [
                      Text(
                        context.l10n.topicHint,
                        style: TextStyle(fontFamily: fontFamily, fontSize: 13, color: colors.textTertiary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _topic.isEmpty && !_emptyTopicAllowed
                              ? context.l10n.topicChoose
                              : topicLabel(context, _topic),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: fontFamily,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            fontStyle: _topic.isEmpty ? FontStyle.italic : null,
                            color: colors.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.unfold_more_rounded, size: 20, color: colors.textTertiary),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, indent: 16, endIndent: 16, color: colors.divider),
            ],
            if (_uploading.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: primary)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.l10n.uploading(_uploading.first),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(4, channelWide ? 4 : 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: context.l10n.attach,
                    onPressed: _showAttachments,
                    icon: Icon(Icons.add_circle_outline_rounded, color: colors.textSecondary, size: 26),
                  ),
                  Expanded(
                    // Ctrl+V or ⌘V as the menu's Paste.
                    child: Actions(
                      actions: {
                        PasteTextIntent: CallbackAction<PasteTextIntent>(
                          onInvoke: (_) {
                            _paste();
                            return null;
                          },
                        ),
                      },
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        onChanged: _onTextChanged,
                        // Pictures and files pasted, or inserted from the
                        // keyboard (its clipboard, GIFs, stickers), are uploaded
                        // and linked, as in Zulip's desktop app.
                        contentInsertionConfiguration: ContentInsertionConfiguration(
                          allowedMimeTypes: _insertableTypes,
                          onContentInserted: _insertContent,
                        ),
                        contextMenuBuilder: _contextMenu,
                        minLines: 1,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        style: theme.textTheme.bodyLarge!.copyWith(fontSize: 15.5),
                        decoration: InputDecoration(
                          hintText: context.l10n.messageHint,
                          isDense: true,
                          contentPadding: const EdgeInsets.fromLTRB(16, 11, 4, 11),
                          suffixIcon: IconButton(
                            tooltip: context.l10n.emoji,
                            onPressed: _pickEmoji,
                            icon: Icon(Icons.emoji_emotions_outlined, color: colors.textSecondary),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ListenableBuilder(
                    listenable: _controller,
                    builder: (context, _) {
                      final enabled = _controller.text.trim().isNotEmpty && !_sending;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(color: enabled ? primary : colors.fill, shape: BoxShape.circle),
                        // Tap sends; a long press (a right click on a computer)
                        // schedules it for later.
                        child: Material(
                          type: MaterialType.transparency,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: Semantics(
                            button: true,
                            enabled: enabled,
                            label: context.l10n.send,
                            onLongPressHint: context.l10n.scheduleSend,
                            child: InkWell(
                              onTap: enabled ? _send : null,
                              onLongPress: mobileLongPress(enabled ? _schedule : null),
                              onSecondaryTap: desktopRightClick(enabled ? _schedule : null),
                              // The plane's weight is at its tail; nudged right, it looks centered.
                              child: Padding(
                                padding: const EdgeInsets.only(left: 3),
                                child: Icon(
                                  Icons.send_rounded,
                                  color: enabled ? Colors.white : colors.textTertiary,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
