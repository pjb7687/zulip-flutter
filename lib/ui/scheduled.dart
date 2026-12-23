import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../store/scheduled_messages.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'chat.dart';
import 'common.dart';
import 'content.dart';
import 'theme.dart';

/// When a scheduled message goes out, for people: "오늘 오후 4:00",
/// "내일 오전 9:00" or "12월 21일 (월) 오전 9:00".
String scheduleLabel(BuildContext context, DateTime at) {
  final l10n = context.l10n;
  final time = timeFormat(context).format(at);
  final today = DateUtils.dateOnly(DateTime.now());
  final day = DateUtils.dateOnly(at);
  if (day == today) return l10n.scheduleToday(time);
  if (day == today.add(const Duration(days: 1))) return l10n.scheduleTomorrow(time);
  final date = at.year == today.year
      ? DateFormat.MMMEd(context.localeName).format(at)
      : DateFormat.yMMMEd(context.localeName).format(at);
  return l10n.scheduleAt(date, time);
}

/// The quick choices for when to send: 9 in the morning and 4 in the
/// afternoon, today and tomorrow, and next Monday morning; only those at
/// least five minutes away.
List<DateTime> schedulePresets(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final monday = DateTime(now.year, now.month, now.day + (DateTime.monday - now.weekday + 7) % 7);
  final nextMonday = monday.isAfter(tomorrow) ? monday : monday.add(const Duration(days: 7));
  final soonest = now.add(const Duration(minutes: 5));
  return [
    for (final at in [
      today.add(const Duration(hours: 9)),
      today.add(const Duration(hours: 16)),
      tomorrow.add(const Duration(hours: 9)),
      tomorrow.add(const Duration(hours: 16)),
      nextMonday.add(const Duration(hours: 9)),
    ])
      if (at.isAfter(soonest)) at,
  ];
}

/// Asks when to send a message; null if the user cancelled.
Future<DateTime?> pickScheduleTime(BuildContext context, {DateTime? initial}) async {
  final l10n = context.l10n;
  DateTime? picked;
  var custom = false;
  await showActionSheet(
    context,
    header: Text(l10n.scheduleSend, style: Theme.of(context).textTheme.titleMedium),
    actions: [
      for (final at in schedulePresets(DateTime.now()))
        SheetAction(icon: Icons.schedule_rounded, label: scheduleLabel(context, at), onTap: () => picked = at),
      SheetAction(icon: Icons.edit_calendar_outlined, label: l10n.scheduleCustom, onTap: () => custom = true),
    ],
  );
  if (!custom || !context.mounted) return picked;

  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(hours: 1));
  final date = await showDatePicker(
    context: context,
    initialDate: start.isBefore(now) ? now : start,
    firstDate: DateUtils.dateOnly(now),
    lastDate: now.add(const Duration(days: 365)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
  if (time == null || !context.mounted) return null;
  final at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (!at.isAfter(DateTime.now())) {
    showError(ScaffoldMessenger.of(context), l10n.scheduleTooSoon);
    return null;
  }
  return at;
}

/// Over the compose box: how many messages wait to go to this
/// conversation, and when the next one does; tap for the list.
class ScheduledBanner extends StatelessWidget {
  const ScheduledBanner({super.key, required this.narrow});

  final Narrow narrow;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListenableBuilder(
      listenable: store.scheduled,
      builder: (context, _) {
        final waiting = store.scheduled.inNarrow(narrow);
        if (waiting.isEmpty) return const SizedBox.shrink();
        final colors = AppColors.of(context);
        final theme = Theme.of(context);
        final failed = waiting.any((m) => m.failed);
        return Material(
          color: colors.fill,
          child: InkWell(
            onTap: () => Navigator.push(context, ScheduledMessagesPage.route(narrow: narrow)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                Icon(failed ? Icons.error_outline_rounded : Icons.schedule_send_outlined,
                    size: 18, color: failed ? colors.badge : theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${context.l10n.scheduledCount(waiting.length)} · ${scheduleLabel(context, waiting.first.deliverAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium!.copyWith(color: colors.textSecondary),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: colors.textTertiary),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// The user's scheduled messages, soonest first; with [narrow], only
/// those for that conversation.
class ScheduledMessagesPage extends StatelessWidget {
  const ScheduledMessagesPage({super.key, this.narrow});

  final Narrow? narrow;

  static Route<void> route({Narrow? narrow}) =>
      MaterialPageRoute(builder: (_) => ScheduledMessagesPage(narrow: narrow));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.scheduledMessages)),
      body: ListenableBuilder(
        listenable: store.scheduled,
        builder: (context, _) {
          final messages = narrow == null ? store.scheduled.all : store.scheduled.inNarrow(narrow!);
          if (messages.isEmpty) {
            return EmptyState(icon: Icons.schedule_send_outlined, text: l10n.scheduledMessagesNone);
          }
          final colors = AppColors.of(context);
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: messages.length,
            separatorBuilder: (_, _) => Divider(indent: 20, endIndent: 20, color: colors.divider),
            itemBuilder: (context, i) => _ScheduledItem(
              message: messages[i],
              // In one DM or topic, where it goes goes without saying.
              showDestination: narrow is! DmNarrow && narrow is! TopicNarrow,
              canOpen: narrow == null,
            ),
          );
        },
      ),
    );
  }
}

/// Where a scheduled message goes, for a title: "#채널 > 주제" or names.
String _destination(BuildContext context, ZulipStore store, Narrow narrow) => switch (narrow) {
      TopicNarrow(:final streamId, :final topic) =>
        '#${store.subscriptions[streamId]?.name ?? '?'} › ${topicLabel(context, topic)}',
      DmNarrow() => dmTitle(context, store, narrow),
      ChannelNarrow(:final streamId) => '#${store.subscriptions[streamId]?.name ?? '?'}',
      FilterNarrow() => '',
    };

class _ScheduledItem extends StatelessWidget {
  const _ScheduledItem({required this.message, required this.showDestination, required this.canOpen});

  final ScheduledMessage message;
  final bool showDestination;
  final bool canOpen;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final preview = plainText(message.renderedContent, image: l10n.photo);
    return InkWell(
      onTap: () => _actions(context, store),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (showDestination) ...[
            Text(_destination(context, store, message.narrow),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
          ],
          Row(children: [
            Icon(Icons.schedule_rounded, size: 15, color: theme.colorScheme.primary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(scheduleLabel(context, message.deliverAt),
                  style: theme.textTheme.bodyMedium!
                      .copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w600)),
            ),
            if (message.failed) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: colors.badge.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(l10n.scheduledFailed,
                    style: theme.textTheme.bodySmall!.copyWith(color: colors.badge, fontWeight: FontWeight.w600)),
              ),
            ],
          ]),
          const SizedBox(height: 6),
          Text(preview.isEmpty ? message.content : preview,
              maxLines: 4, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
        ]),
      ),
    );
  }

  Future<void> _actions(BuildContext context, ZulipStore store) {
    final l10n = context.l10n;
    return showActionSheet(context, actions: [
      SheetAction(icon: Icons.send_rounded, label: l10n.scheduledSendNow, onTap: () => _sendNow(context, store)),
      SheetAction(icon: Icons.schedule_rounded, label: l10n.scheduledReschedule, onTap: () => _reschedule(context, store)),
      SheetAction(icon: Icons.edit_outlined, label: l10n.scheduledEdit, onTap: () => _edit(context, store)),
      if (canOpen)
        SheetAction(icon: Icons.chat_bubble_outline_rounded, label: l10n.scheduledOpenChat, onTap: () => _open(context, store)),
      SheetAction(
          icon: Icons.delete_outline_rounded,
          label: l10n.scheduledCancel,
          destructive: true,
          onTap: () => _cancel(context, store)),
    ]);
  }

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    try {
      await action();
    } on Object catch (e) {
      showError(messenger, l10n.actionFailed('$e'));
    }
  }

  Future<void> _sendNow(BuildContext context, ZulipStore store) => _run(context, () async {
        await store.api.sendMessage(message.narrow, message.content);
        await store.api.deleteScheduledMessage(message.id);
      });

  Future<void> _reschedule(BuildContext context, ZulipStore store) async {
    final at = await pickScheduleTime(context, initial: message.deliverAt);
    if (at == null || !context.mounted) return;
    await _run(context, () => store.api.updateScheduledMessage(message.id, at: at));
  }

  Future<void> _edit(BuildContext context, ZulipStore store) async {
    final content = await _editText(context, message.content);
    if (content == null || content == message.content || !context.mounted) return;
    await _run(context, () => store.api.updateScheduledMessage(message.id, content: content));
  }

  void _open(BuildContext context, ZulipStore store) {
    final narrow = message.narrow;
    openPage(
      context,
      switch (narrow) {
        TopicNarrow(:final streamId, :final topic) => ChatPage(
            narrow: narrow, title: '#${store.subscriptions[streamId]?.name ?? '?'}',
            subtitle: topicLabel(context, topic)),
        _ => ChatPage(narrow: narrow, title: _destination(context, store, narrow)),
      },
      pane: narrow is TopicNarrow ? DetailPane.channels : DetailPane.chats,
    );
  }

  Future<void> _cancel(BuildContext context, ZulipStore store) async {
    final l10n = context.l10n;
    final ok = await confirm(context,
        title: l10n.scheduledCancel, message: l10n.scheduledCancelConfirm, action: l10n.scheduledCancel, destructive: true);
    if (!ok || !context.mounted) return;
    await _run(context, () => store.api.deleteScheduledMessage(message.id));
  }
}

/// Asks for a message's new text, several lines long; null if cancelled.
Future<String?> _editText(BuildContext context, String initial) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.scheduledEdit),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: controller,
          autofocus: true,
          minLines: 3,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.of(context).textSecondary),
          child: Text(context.l10n.cancel),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => TextButton(
            onPressed: controller.text.trim().isEmpty ? null : () => Navigator.pop(context, controller.text.trim()),
            child: Text(context.l10n.save),
          ),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}
