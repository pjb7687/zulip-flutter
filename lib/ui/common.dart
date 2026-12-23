import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../config/app_config.g.dart';
import '../l10n/app_localizations.dart';
import '../store/presence.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'content.dart';
import 'network_image.dart';
import 'theme.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
  String get localeName => Localizations.localeOf(this).toLanguageTag();
}

const _avatarColors = [
  Color(0xFF6C8CF5), Color(0xFF4DB6AC), Color(0xFFF28B66), Color(0xFFE57399), //
  Color(0xFF9C7CF4), Color(0xFF58A6E6), Color(0xFFE5A93D), Color(0xFF7CB86E),
];

/// The URL to load for a Zulip avatar, or null to draw a placeholder.
///
/// Gravatar's generated identicons are left out: with `d=404` a user
/// without a Gravatar gets our placeholder instead.
Uri? _avatarUrl(ZulipStore? store, String? url) {
  if (url == null || store == null) return null;
  final resolved = store.resolveUrl(url);
  if (resolved.path.endsWith('/default-avatar.png')) return null;
  if (resolved.host.endsWith('gravatar.com')) {
    return resolved.replace(queryParameters: {...resolved.queryParameters, 'd': '404'});
  }
  return resolved;
}

/// A rounded-square avatar: a picture, or the name's first letter on a
/// color picked from the name.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.url, this.size = 44, this.icon, this.color});

  final String name;
  final String? url;
  final double size;

  /// Shown instead of a picture or letter, e.g. for a group.
  final IconData? icon;

  /// The placeholder's color, instead of one picked from [name].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final background =
        color ?? _avatarColors[name.hashCode.abs() % _avatarColors.length];
    final placeholder = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(background, Colors.white, 0.12)!, background],
        ),
      ),
      child: icon != null
          ? Icon(icon, size: size * 0.5, color: Colors.white)
          : Text(
              name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
              style: TextStyle(
                fontFamily: fontFamily,
                fontSize: size * 0.4,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                height: 1,
              ),
            ),
    );
    final store = StoreScope.maybeOf(context);
    final resolved = icon == null ? _avatarUrl(store, url) : null;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(size * 0.4),
      child: resolved == null
          ? placeholder
          : networkImage(
              resolved.toString(),
              headers: store!.headersFor(resolved),
              width: size,
              height: size,
              fit: BoxFit.cover,
              frameBuilder: (context, child, frame, sync) =>
                  sync || frame != null ? child : placeholder,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

/// A user's avatar, always with a dot for whether they are online: green
/// while active, amber while away, gray when offline.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.size = 44, this.fallbackName, this.presence = true});

  final User? user;
  final double size;
  final String? fallbackName;

  /// Whether the dot of whether they are online shows (not in a
  /// conversation's messages).
  final bool presence;

  @override
  Widget build(BuildContext context) {
    final user = this.user;
    final avatar = Avatar(name: user?.fullName ?? fallbackName ?? '', url: user?.avatarUrl, size: size);
    final presence = this.presence ? StoreScope.maybeOf(context)?.presence : null;
    if (user == null || presence == null) return avatar;
    final dot = (size * 0.3).clamp(8.0, 22.0);
    final ring = (size * 0.05).clamp(1.5, 3.0);
    return ListenableBuilder(
      listenable: presence,
      builder: (context, child) => Stack(clipBehavior: Clip.none, children: [
        child!,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: dot,
            height: dot,
            decoration: BoxDecoration(
              color: presenceDotColor(context, presence.status(user.userId)),
              shape: BoxShape.circle,
              border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: ring),
            ),
          ),
        ),
      ]),
      child: avatar,
    );
  }
}

/// The dot on an avatar: offline too, in gray.
Color presenceDotColor(BuildContext context, PresenceStatus status) =>
    presenceColor(status) ??
    (Theme.of(context).brightness == Brightness.dark ? const Color(0xFF6B7280) : const Color(0xFFB0B7C3));

Color? presenceColor(PresenceStatus status) => switch (status) {
      PresenceStatus.active => const Color(0xFF22C55E),
      PresenceStatus.idle => const Color(0xFFF59E0B),
      PresenceStatus.offline => null,
    };

String? presenceLabel(BuildContext context, PresenceStatus status) => switch (status) {
      PresenceStatus.active => context.l10n.presenceActive,
      PresenceStatus.idle => context.l10n.presenceIdle,
      PresenceStatus.offline => null,
    };

class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count, this.muted = false});

  final int count;

  /// Grey instead of red, e.g. for a muted channel.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: muted ? colors.textTertiary : colors.badge,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 999 ? '999+' : '$count',
        style: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          height: 1.2,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// A tab's top bar, with a large title.
class TabAppBar extends StatelessWidget implements PreferredSizeWidget {
  const TabAppBar({super.key, required this.title, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) => AppBar(
        toolbarHeight: 60,
        title: Text(title),
        titleTextStyle: Theme.of(context).textTheme.headlineSmall,
        actions: [...actions, const SizedBox(width: 8)],
      );
}

/// A row in a list: leading picture, a title and a line under it, and
/// something at the end.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    this.leading,
    required this.title,
    this.titleStyle,
    this.titleSuffix,
    this.subtitle,
    this.subtitleColor,
    this.subtitleLeading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
  });

  final Widget? leading;
  final String title;
  final TextStyle? titleStyle;

  /// Right after the title, e.g. a muted icon.
  final Widget? titleSuffix;
  final String? subtitle;
  final Color? subtitleColor;

  /// Before the subtitle, e.g. a status emoji.
  final Widget? subtitleLeading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: mobileLongPress(onLongPress),
      onSecondaryTap: desktopRightClick(onLongPress),
      child: Padding(
        padding: padding,
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium!.merge(titleStyle),
                    ),
                  ),
                  if (titleSuffix != null) ...[const SizedBox(width: 4), titleSuffix!],
                ]),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(children: [
                    if (subtitleLeading != null) ...[subtitleLeading!, const SizedBox(width: 4)],
                    Flexible(
                      child: Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium!
                            .copyWith(fontSize: 14, color: subtitleColor ?? colors.textSecondary, height: 1.35),
                      ),
                    ),
                  ]),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      ),
    );
  }
}

/// A small heading above a group of rows.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 6)});

  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Text(
          text,
          style: TextStyle(
            fontFamily: fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
            color: AppColors.of(context).textSecondary,
          ),
        ),
      );
}

/// A centered message for an empty or failed screen.
/// A pose of the organization's mascot, for an app that has one (see
/// [AppConfig.mascot]).  Few screens use it, on purpose: the start of
/// something empty, and something that went wrong.
enum Mascot {
  /// Waving: nothing here yet, say hello.
  hello,

  /// Puzzled: an error, or nothing found.
  puzzled;

  bool get available => appConfig.mascot.contains(name);
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.text,
    this.icon = Icons.chat_bubble_outline_rounded,
    this.mascot,
    this.detail,
    this.action,
  });

  final String text;
  final IconData icon;

  /// Shown in place of [icon], if the app has this pose.
  final Mascot? mascot;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mascot case final mascot? when mascot.available)
            Image.asset('assets/app/mascot_${mascot.name}.png', height: 120, excludeFromSemantics: true)
          else
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: colors.fill, shape: BoxShape.circle),
              child: Icon(icon, size: 32, color: colors.textTertiary),
            ),
          const SizedBox(height: 18),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium!.copyWith(color: colors.text),
          ),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(fontSize: 14, color: colors.textSecondary),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 22), action!],
        ]),
      ),
    );
  }
}

/// A spinner in the middle of the screen.
class Loading extends StatelessWidget {
  const Loading({super.key});

  @override
  Widget build(BuildContext context) => const Center(
        child: SizedBox.square(dimension: 26, child: CircularProgressIndicator()),
      );
}

/// The time of day, in the 24-hour or 12-hour clock the user chose in
/// their Zulip settings.
DateFormat timeFormat(BuildContext context) =>
    StoreScope.maybeOf(context)?.settings.user['twenty_four_hour_time'] == true
        ? DateFormat.Hm(context.localeName)
        : DateFormat.jm(context.localeName);

/// A time for a list row: the time today, "Yesterday", or the date.
String shortTime(BuildContext context, DateTime time) {
  final now = DateTime.now();
  final locale = context.localeName;
  if (DateUtils.isSameDay(time, now)) return timeFormat(context).format(time);
  if (DateUtils.isSameDay(time, now.subtract(const Duration(days: 1)))) {
    return context.l10n.yesterday;
  }
  if (time.year == now.year) return DateFormat.MMMd(locale).format(time);
  return DateFormat.yMd(locale).format(time);
}

/// The title of a DM conversation: the other people's names.
String dmTitle(BuildContext context, ZulipStore store, DmNarrow narrow) {
  if (narrow.userIds.length == 1 && narrow.userIds.single == store.selfUserId) {
    return context.l10n.notesToSelf;
  }
  return narrow.userIds
      .map((id) => store.users[id]?.fullName ?? context.l10n.unknownUser)
      .join(', ');
}

/// A topic's name for display; the empty topic is the channel's general chat.
String topicLabel(BuildContext context, String topic) =>
    topic.isEmpty ? context.l10n.generalChat : topic;

/// A message flattened to one line, for a preview.
String messagePreview(BuildContext context, Message message) {
  final text = plainText(message.content, image: context.l10n.photo);
  return text.isEmpty ? context.l10n.photo : text;
}

/// The round `+` bubble at the bottom right of a tab.
class BubbleFab extends StatelessWidget {
  const BubbleFab({super.key, required this.onPressed, required this.tooltip, this.icon = Icons.add_rounded});

  final VoidCallback onPressed;
  final String tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) => FloatingActionButton(
        onPressed: onPressed,
        tooltip: tooltip,
        elevation: 3,
        highlightElevation: 6,
        shape: const CircleBorder(),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        child: Icon(icon, size: 30),
      );
}

/// Asks before doing something; true if the user agreed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String action,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: AppColors.of(context).textSecondary),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: destructive
              ? TextButton.styleFrom(foregroundColor: AppColors.of(context).badge)
              : null,
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class SheetAction {
  const SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
    this.shortcut,
    this.dividerBefore = false,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool destructive;

  /// On a computer, a key that picks it while the menu is open, shown
  /// beside it.
  final MenuKey? shortcut;

  /// A line above it, starting a group.
  final bool dividerBefore;
  final Color? iconColor;

  SheetAction withDivider() => SheetAction(
    icon: icon,
    label: label,
    onTap: onTap,
    subtitle: subtitle,
    destructive: destructive,
    shortcut: shortcut,
    dividerBefore: true,
    iconColor: iconColor,
  );
}

/// A key of a menu item: [key], with Shift or Ctrl if asked, shown as
/// [labels] (one box each).
class MenuKey {
  const MenuKey(LogicalKeyboardKey this.key, this.labels, {this.shift = false, this.ctrl = false}) : char = null;

  /// A key by what it types (`>`, `@`, `-`), wherever the layout has it.
  const MenuKey.char(String this.char) : key = null, labels = const [], shift = false, ctrl = false;

  final LogicalKeyboardKey? key;
  final String? char;
  final List<String> labels;
  final bool shift;
  final bool ctrl;

  List<String> get shown => char == null ? labels : [char!];

  bool matches(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (char != null) {
      final keyboard = HardwareKeyboard.instance;
      return event.character == char && !keyboard.isControlPressed && !keyboard.isAltPressed && !keyboard.isMetaPressed;
    }
    if (event.logicalKey != key) return false;
    final keyboard = HardwareKeyboard.instance;
    return keyboard.isShiftPressed == shift &&
        (keyboard.isControlPressed || keyboard.isMetaPressed) == ctrl &&
        !keyboard.isAltPressed;
  }
}

/// A bottom sheet of actions under an optional [header]; on a computer, a
/// menu at the mouse when a right click opened it ([showContextMenu]), else
/// a dialog in the middle of the window ([showSheet]).
Future<void> showActionSheet(BuildContext context, {Widget? header, required List<SheetAction> actions}) =>
    isDesktop && openedByRightClick
        ? showContextMenu(context, header: header == null ? null : (_) => header, actions: actions)
        : showSheet<void>(
      context: context,
      // As tall as its actions need (the default caps it at 9/16 of the
      // screen, which hid the last ones behind the navigation bar), and
      // scrolling if even the whole screen is too short.
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final colors = AppColors.of(sheetContext);
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (header != null) ...[
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: header),
              Divider(indent: 20, endIndent: 20, color: colors.divider),
            ],
            for (final (i, a) in actions.indexed) ...[
              if (a.dividerBefore && i > 0) Divider(indent: 20, endIndent: 20, color: colors.divider),
              InkWell(
                onTap: () {
                  Navigator.pop(sheetContext);
                  a.onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: ShapeDecoration(
                        color: a.destructive ? colors.badge.withValues(alpha: 0.12) : colors.fill,
                        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: Icon(a.icon,
                          size: 21, color: a.destructive ? colors.badge : colors.text),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.label,
                            style: theme.textTheme.titleMedium!.copyWith(
                                fontWeight: FontWeight.w500,
                                color: a.destructive ? colors.badge : null)),
                        if (a.subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(a.subtitle!, style: theme.textTheme.bodySmall),
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 8),
          ]),
          ),
        );
      },
    );

/// Shows an error from a failed action in a snack bar.
void showError(ScaffoldMessengerState messenger, String message) =>
    messenger.showSnackBar(SnackBar(content: Text(message)));

/// Asks for one line of text; null if the user cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? message,
  String initial = '',
  String? hint,
  required String action,
  int maxLength = 60,
}) async {
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (message != null) ...[Text(message), const SizedBox(height: 14)],
        TextField(
          controller: controller,
          autofocus: true,
          maxLength: maxLength,
          decoration: InputDecoration(hintText: hint, counterText: ''),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
          },
        ),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.of(context).textSecondary),
          child: Text(context.l10n.cancel),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => TextButton(
            onPressed: controller.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, controller.text.trim()),
            child: Text(action),
          ),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}
