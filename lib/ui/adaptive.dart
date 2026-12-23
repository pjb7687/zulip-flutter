import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'common.dart';
import 'theme.dart';

/// From this width on, a tablet or a desktop window shows the home page's
/// tabs on a rail at the side, and a list beside the conversation it opened.
const double wideLayoutWidth = 720; // also in windows/runner/win32_window.cpp: the smallest window

/// A screen whose shorter side is this long is a tablet's; a phone's is
/// shorter, and keeps the phone layout even turned sideways.
const double tabletShortestSide = 600;

/// Whether the app runs on a computer (Windows), with a keyboard and mouse.
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.windows || TargetPlatform.linux || TargetPlatform.macOS => true,
  _ => false,
};

bool isWideLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width >= wideLayoutWidth && (isDesktop || size.shortestSide >= tabletShortestSide);
}

/// Opens [page], a conversation or a screen that leads to one.
///
/// When the home page shows [DetailPane]s, [page] takes the place of what
/// [pane]'s showed ([DetailPane.chats] for a direct message, so it opens in
/// the chats tab from wherever), or else the active tab's; otherwise it opens
/// as a new screen, in place of the current one with [replace] (as
/// [NavigatorState.pushReplacement]).
Future<void> openPage(BuildContext context, Widget page, {bool replace = false, int? pane}) async {
  final shown = DetailPane._panes[pane ?? DetailPane.activeTab];
  if (shown != null && shown.mounted) {
    shown._show(page);
    return;
  }
  final route = MaterialPageRoute<void>(builder: (_) => page);
  final navigator = Navigator.of(context);
  await (replace ? navigator.pushReplacement(route) : navigator.push(route));
}

/// The right side of the wide home page, one for each tab with a list:
/// what [openPage] opened from that tab, with the screens it opens in turn,
/// or a hint while nothing is open.
class DetailPane extends StatefulWidget {
  const DetailPane({super.key, required this.tab, required this.onOpen});

  /// The home page tab this pane belongs to.
  final int tab;

  /// Called when [openPage] shows a page here, so the home page can show
  /// the pane if a full-width tab hides it.
  final VoidCallback onOpen;

  static final _panes = <int, _DetailPaneState>{};

  /// The chats and channels tabs' panes.
  static const chats = 1;
  static const channels = 2;

  /// The tab whose pane [openPage] uses; the home page keeps it current.
  static int activeTab = 1;

  @override
  State<DetailPane> createState() => _DetailPaneState();
}

class _DetailPaneState extends State<DetailPane> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    DetailPane._panes[widget.tab] = this;
  }

  @override
  void dispose() {
    if (DetailPane._panes[widget.tab] == this) DetailPane._panes.remove(widget.tab);
    super.dispose();
  }

  void _show(Widget page) {
    // A sheet or a screen over the home page closes, so the page is seen.
    Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
    _navigator.currentState?.pushAndRemoveUntil(_PaneRoute(page), (route) => route.isFirst);
    widget.onOpen();
  }

  @override
  Widget build(BuildContext context) {
    return NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: Navigator(
        key: _navigator,
        onGenerateRoute: (settings) =>
            PageRouteBuilder<void>(
              settings: settings,
              pageBuilder: (_, _, _) => _NothingOpen(channels: widget.tab == DetailPane.channels),
            ),
      ),
    );
  }
}

/// A page the pane shows: it fades in over the last one, and its app bar
/// has no back button (the list beside it is the way to another).
class _PaneRoute extends PageRouteBuilder<void> {
  _PaneRoute(Widget page)
    : super(
        pageBuilder: (_, _, _) => page,
        transitionDuration: const Duration(milliseconds: 150),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      );

  @override
  bool get impliesAppBarDismissal => false;
}

/// The hint while nothing is open: a conversation to pick, or in the
/// channels tab a channel.
class _NothingOpen extends StatelessWidget {
  const _NothingOpen({required this.channels});

  final bool channels;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.of(context).chatBackground,
    body: EmptyState(
      text: channels ? context.l10n.paneNothingOpenChannel : context.l10n.paneNothingOpen,
      icon: channels ? Icons.tag_rounded : Icons.forum_outlined,
    ),
  );
}

// Menus: a phone opens one with a long press and shows it as a bottom sheet;
// a computer opens one with a right click and shows it at the mouse.

/// [onPress] for a long press, on a phone only.
VoidCallback? mobileLongPress(VoidCallback? onPress) => isDesktop ? null : onPress;

/// [onPress] for a right click, on a computer only.
VoidCallback? desktopRightClick(VoidCallback? onPress) => isDesktop ? onPress : null;

/// Where and when the mouse's right button was last pressed; set by
/// [RightClickTracker].
Offset? _lastRightClick;
DateTime? _lastRightClickAt;

/// Whether what is opening was opened by a right click just now (rather than
/// a button or a key).
bool get openedByRightClick =>
    _lastRightClickAt != null && DateTime.now().difference(_lastRightClickAt!) < const Duration(milliseconds: 800);

/// Notes where the right button is pressed, so a menu opened by that click
/// shows there ([showContextMenu]). Around the whole app.
class RightClickTracker extends StatelessWidget {
  const RightClickTracker({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (event) {
      if (event.buttons & kSecondaryMouseButton != 0) {
        _lastRightClick = event.position;
        _lastRightClickAt = DateTime.now();
      }
    },
    child: child,
  );
}

/// [actions] as a popup menu at the mouse, a computer's context menu; under
/// [header], given a function that closes the menu (for its own buttons).
Future<void> showContextMenu(
  BuildContext context, {
  Widget Function(VoidCallback close)? header,
  required List<SheetAction> actions,
  bool keepFocus = false,
  Offset? position,
}) async {
  // On the window's own overlay, where the click was: a pane or a dialog
  // has its own navigator, whose overlay does not start at the window's
  // corner.
  final overlay = Overlay.of(context, rootOverlay: true).context.findRenderObject()! as RenderBox;
  final click = position ?? _lastRightClick;
  final at = click == null ? overlay.size.center(Offset.zero) : overlay.globalToLocal(click);
  final colors = AppColors.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  // A key picks its item while the menu is open.
  var open = true;
  bool onKey(KeyEvent event) {
    if (!open) return false;
    for (var i = 0; i < actions.length; i++) {
      if (actions[i].shortcut?.matches(event) ?? false) {
        navigator.pop(i);
        return true;
      }
    }
    return false;
  }

  HardwareKeyboard.instance.addHandler(onKey);
  final int? picked;
  try {
    picked = await _showMenu(context, header, actions, keepFocus, at, overlay, colors);
  } finally {
    open = false;
    HardwareKeyboard.instance.removeHandler(onKey);
  }
  // After the menu has closed, so an action's own dialog is not closed with it.
  if (picked != null) actions[picked].onTap();
}

Future<int?> _showMenu(
  BuildContext context,
  Widget Function(VoidCallback close)? header,
  List<SheetAction> actions,
  bool keepFocus,
  Offset at,
  RenderBox overlay,
  AppColors colors,
) {
  final hasKeys = actions.any((a) => a.shortcut != null);
  return showMenu<int>(
    context: context,
    useRootNavigator: true,
    // [keepFocus]: the focus stays where it is, so text selected with the
    // mouse stays selected while the menu is open (a selection is cleared
    // when it loses the focus).
    requestFocus: keepFocus ? false : null,
    // Room for a header's row of buttons (the quick reactions).
    constraints: header == null && !hasKeys ? null : const BoxConstraints(minWidth: 112, maxWidth: 400),
    position: RelativeRect.fromRect(at & Size.zero, Offset.zero & overlay.size),
    items: [
      if (header != null) ...[_MenuHeader(builder: header), const PopupMenuDivider()],
      for (var i = 0; i < actions.length; i++) ...[
        if (actions[i].dividerBefore && i > 0) const PopupMenuDivider(),
        PopupMenuItem<int>(
          value: i,
          height: 38,
          child: Row(
            children: [
              Icon(
                actions[i].icon,
                size: 19,
                color: actions[i].destructive ? colors.badge : actions[i].iconColor ?? colors.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(actions[i].label, style: TextStyle(color: actions[i].destructive ? colors.badge : null)),
              ),
              if (actions[i].shortcut case final key?) ...[
                const SizedBox(width: 16),
                for (final label in key.shown) _KeyCap(label, colors: colors),
              ],
            ],
          ),
        ),
      ],
    ],
  );
}

/// A key, as a menu shows it: a small box with its name.
class _KeyCap extends StatelessWidget {
  const _KeyCap(this.label, {required this.colors});

  final String label;
  final AppColors colors;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 3),
    constraints: const BoxConstraints(minWidth: 20),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: colors.divider),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 11.5, color: colors.textSecondary, height: 1.3),
    ),
  );
}

class _MenuHeader extends PopupMenuEntry<int> {
  const _MenuHeader({required this.builder});

  final Widget Function(VoidCallback close) builder;

  @override
  double get height => 52;

  @override
  bool represents(int? value) => false;

  @override
  State<_MenuHeader> createState() => _MenuHeaderState();
}

class _MenuHeaderState extends State<_MenuHeader> {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: widget.builder(() => Navigator.pop(context)),
  );
}

/// A sheet of its own content (a form, a picker, a profile): from the bottom
/// on a phone, as [showModalBottomSheet] shows it; in the middle of the
/// window on a computer, as a dialog.
Future<T?> showSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
}) {
  if (!isDesktop) {
    return showModalBottomSheet<T>(
      context: context,
      builder: builder,
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      showDragHandle: showDragHandle,
    );
  }
  return showDialog<T>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Builder(builder: builder),
        ),
      ),
    ),
  );
}

/// A page (a settings page with its app bar) as a new screen on a phone; on
/// a computer in a dialog in the middle of the window, with a close button,
/// and the pages it opens in turn inside the dialog too.
Future<void> showPageDialog(BuildContext context, Widget page) async {
  if (!isDesktop) {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final height = MediaQuery.sizeOf(dialogContext).height;
      final theme = Theme.of(dialogContext);
      return Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 560,
          height: math.min(height * 0.85, 820),
          child: Stack(
            children: [
              // The app bars' own buttons make room for the close button.
              Theme(
                data: theme.copyWith(
                  appBarTheme: theme.appBarTheme.copyWith(actionsPadding: const EdgeInsets.only(right: 48)),
                ),
                // The page sits on an empty route that closes the dialog
                // once the page is closed; it has no back button of its
                // own (the pages it opens do).
                child: Navigator(
                  onGenerateInitialRoutes: (_, _) => [
                    _ClosesDialog(() => Navigator.of(dialogContext).pop()),
                    _DialogPageRoute(builder: (_) => page),
                  ],
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(dialogContext).closeButtonTooltip,
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DialogPageRoute extends MaterialPageRoute<void> {
  _DialogPageRoute({required super.builder});

  @override
  bool get impliesAppBarDismissal => false;
}

class _ClosesDialog extends PageRouteBuilder<void> {
  _ClosesDialog(this.close) : super(pageBuilder: (_, _, _) => const SizedBox.shrink());

  final VoidCallback close;

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    super.didPopNext(nextRoute);
    close();
  }
}
