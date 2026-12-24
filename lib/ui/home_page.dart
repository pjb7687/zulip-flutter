import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../notifications/desktop_notifications.dart';
import '../notifications/notifications.dart';
import '../store/session.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'channels_tab.dart';
import 'chat.dart';
import 'chats_tab.dart';
import 'common.dart';
import 'friends_tab.dart';
import 'more_tab.dart';
import '../config/app_config.g.dart';
import 'org_chooser.dart' show showOrgMenu, showOrgSheet;
import 'search_page.dart';
import 'theme.dart';

/// The four tabs: friends, chats, channels, more.  In an app for any
/// organization ([AppConfig.generic]) a button between channels and More
/// switches organizations (on a computer, one at the rail's foot).
///
/// On a phone they are pages with a tab bar below. Wide (a tablet, a desktop
/// window; [isWideLayout]) they are on a rail at the left, and the first
/// three show their list beside a [DetailPane] with the conversation opened
/// from it; More takes the whole width.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 1;

  // The tabs keep their state when the layout changes (a tablet turned,
  // a window resized).
  final _tabKeys = List.generate(4, (_) => GlobalKey());

  /// The tabs whose list has a pane beside it in the wide layout: chats and
  /// channels.  People and More take the whole width.
  static const _listedTabs = [DetailPane.chats, DetailPane.channels];

  /// Their panes.
  final _paneKeys = [for (final _ in _listedTabs) GlobalKey()];

  /// Shows tab [i]; in the wide layout its pane is where [openPage] opens
  /// (the chats tab's, for the other tabs: a person tapped in People opens
  /// in the chats tab).
  void _select(int i) {
    setState(() => _index = i);
    DetailPane.activeTab = i == DetailPane.channels ? i : DetailPane.chats;
  }

  @override
  void initState() {
    super.initState();
    Notifications.tapped.addListener(_openTapped);
    // A notification that launched the app was tapped before we existed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) DesktopNotifications.follow(StoreScope.of(context));
      _openTapped();
    });
  }

  @override
  void dispose() {
    Notifications.tapped.removeListener(_openTapped);
    DesktopNotifications.follow(null);
    super.dispose();
  }

  /// Opens the conversation of a tapped notification.
  void _openTapped() {
    final target = Notifications.tapped.value;
    if (target == null || !mounted) return;
    final store = StoreScope.of(context);
    if (target.userId != store.selfUserId ||
        Uri.parse(target.realmUrl).origin != store.api.realmUrl.origin) {
      // Another organization's: switch to it, keeping the target for its
      // home page, which opens it once loaded.
      final session = SessionScope.of(context);
      final account = session.accounts
          .where((a) => a.userId == target.userId && Uri.parse(a.realmUrl).origin == Uri.parse(target.realmUrl).origin)
          .firstOrNull;
      if (account == null) {
        Notifications.tapped.value = null;
      } else {
        unawaited(session.switchTo(account));
      }
      return;
    }
    Notifications.tapped.value = null;
    final navigator = Navigator.of(context);
    navigator.popUntil((route) => route.isFirst);
    final narrow = target.narrow;
    switch (narrow) {
      case DmNarrow():
        openPage(context, ChatPage(narrow: narrow, title: dmTitle(context, store, narrow)), pane: DetailPane.chats);
      case TopicNarrow(:final streamId, :final topic):
        final channel = store.subscriptions[streamId]?.name;
        openPage(context, channel == null
            ? ChatPage(narrow: narrow, title: target.title)
            : ChatPage(narrow: narrow, title: '#$channel', subtitle: topicLabel(context, topic)),
            pane: DetailPane.channels);
      case ChannelNarrow() || FilterNarrow():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l10n = context.l10n;
    final unreadChannels = store.subscriptions.values
        .where((s) => !s.muted)
        .fold<int>(0, (sum, s) => sum + store.unreadStreamCount(s.streamId));
    final items = [
          _TabItem(Icons.person_outline_rounded, Icons.person_rounded, l10n.tabFriends),
          _TabItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, l10n.tabChats,
              badge: store.unreadDmTotal),
          _TabItem(Icons.tag_rounded, Icons.tag_rounded, l10n.tabChannels,
              badge: unreadChannels),
          _TabItem(Icons.more_horiz_rounded, Icons.more_horiz_rounded, l10n.tabMore),
    ];
    final tabs = [
      FriendsTab(key: _tabKeys[0]),
      ChatsTab(key: _tabKeys[1]),
      ChannelsTab(key: _tabKeys[2]),
      MoreTab(key: _tabKeys[3]),
    ];
    final select = _select;
    return _shortcuts(isWideLayout(context) ? _wide(context, tabs, items, select) : _narrow(tabs, items, select));
  }

  /// On a computer, Ctrl+F (⌘F on a Mac) searches messages.
  Widget _shortcuts(Widget child) {
    if (!isDesktop) return child;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return CallbackShortcuts(
      bindings: {
        SingleActivator(LogicalKeyboardKey.keyF, control: !mac, meta: mac): () => openMessageSearch(context),
      },
      child: child,
    );
  }

  Widget _narrow(List<Widget> tabs, List<_TabItem> items, ValueChanged<int> select) {
    return Scaffold(
      body: Stack(children: [
        IndexedStack(index: _index, children: tabs),
        const _ConnectionBanner(),
      ]),
      // While typing, the keyboard takes the tab bar's place.
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0 ? null : _TabBar(
        index: _index,
        onSelect: select,
        items: items,
        switcher: _switcher(context),
      ),
    );
  }

  /// The button that switches organizations, among the tabs before More.
  _TabItem? _switcher(BuildContext context) => appConfig.generic
      ? _TabItem(Icons.swap_horiz_rounded, Icons.swap_horiz_rounded, context.l10n.orgSwitch,
          onTap: () => showOrgSheet(context))
      : null;

  Widget _wide(BuildContext context, List<Widget> tabs, List<_TabItem> items, ValueChanged<int> select) {
    final colors = AppColors.of(context);
    final listedAt = _listedTabs.indexOf(_index);
    final listed = listedAt >= 0;
    final wholeTabs = [for (var i = 0; i < tabs.length; i++) if (!_listedTabs.contains(i)) i];
    final width = MediaQuery.sizeOf(context).width - _Rail.width;
    return Scaffold(
      body: Row(children: [
        _Rail(index: _index, onSelect: select, items: items, switcher: _switcher(context)),
        Expanded(
          child: Stack(children: [
            // Chats and channels: the list, and what it opened.
            Offstage(
              offstage: !listed,
              child: Row(children: [
                SizedBox(
                  width: (width * 0.38).clamp(300.0, 400.0),
                  child: IndexedStack(index: listed ? listedAt : 0, children: [for (final i in _listedTabs) tabs[i]]),
                ),
                VerticalDivider(width: 1, thickness: 1, color: colors.divider),
                // Each tab's own: what it opened.  A conversation opened
                // from People or More shows in the chats tab's.
                Expanded(
                  child: IndexedStack(
                    index: listed ? listedAt : 0,
                    children: [
                      for (var j = 0; j < _listedTabs.length; j++)
                        DetailPane(
                          key: _paneKeys[j],
                          tab: _listedTabs[j],
                          // Opening something here shows this pane's tab.
                          onOpen: () {
                            if (_index != _listedTabs[j]) select(_listedTabs[j]);
                          },
                        ),
                    ],
                  ),
                ),
              ]),
            ),
            Offstage(
              offstage: listed,
              child: IndexedStack(
                index: listed ? 0 : wholeTabs.indexOf(_index),
                children: [for (final i in wholeTabs) tabs[i]],
              ),
            ),
            const _ConnectionBanner(),
          ]),
        ),
      ]),
    );
  }
}

/// The tabs at the left of the wide layout; on a computer, at the bottom,
/// a button to switch organizations and More.
class _Rail extends StatelessWidget {
  const _Rail({required this.index, required this.onSelect, required this.items, this.switcher});

  /// On a computer narrower, and its buttons as tall as the lists' title
  /// bars ([TabAppBar]), the first beside the title.
  static double get width => isDesktop ? 68 : 76;
  static double get _buttonHeight => isDesktop ? 60 : 68;

  static const _desktopTabs = [0, 1, 2];
  static const _desktopBottom = [3];

  final int index;
  final ValueChanged<int> onSelect;
  final List<_TabItem> items;

  /// Away from a computer, the organization switcher before More.
  final _TabItem? switcher;

  Widget _button(int tab) => SizedBox(
    // The rail's whole width, so a click beside the icon counts.
    width: double.infinity,
    height: _buttonHeight,
    child: _TabButton(item: items[tab], selected: tab == index, onTap: () => onSelect(tab)),
  );

  @override
  Widget build(BuildContext context) {
    // In the organization's colour, as is the phone's tab bar.
    return ColoredBox(
      color: AppColors.of(context).nav,
      child: SafeArea(
        right: false,
        child: SizedBox(
          width: width,
          child: Column(children: [
            // Room above the first button (People), off the window's edge.
            SizedBox(height: isDesktop ? 10 : 12),
            if (isDesktop) ...[
              for (final tab in _desktopTabs) _button(tab),
              const Spacer(),
              // Another organization, from a menu beside the button.
              Builder(
                builder: (context) => SizedBox(
                  width: double.infinity,
                  height: _buttonHeight,
                  child: _TabButton(
                    item: _TabItem(Icons.swap_horiz_rounded, Icons.swap_horiz_rounded, context.l10n.orgSwitch),
                    selected: false,
                    onTap: () {
                      final box = context.findRenderObject()! as RenderBox;
                      showOrgMenu(context, box.localToGlobal(Offset.zero) & box.size);
                    },
                  ),
                ),
              ),
              for (final tab in _desktopBottom) _button(tab),
              const SizedBox(height: 8),
            ] else
              for (var i = 0; i < items.length; i++) ...[
                if (i == items.length - 1 && switcher != null)
                  SizedBox(
                    width: double.infinity,
                    height: _buttonHeight,
                    child: _TabButton(item: switcher!, selected: false, onTap: switcher!.onTap!),
                  ),
                _button(i),
              ],
          ]),
        ),
      ),
    );
  }
}

class _TabItem {
  const _TabItem(this.icon, this.selectedIcon, this.label, {this.badge = 0, this.onTap});

  /// For a button that does this instead of showing a tab.
  final VoidCallback? onTap;

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badge;
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onSelect, required this.items, this.switcher});

  final int index;
  final ValueChanged<int> onSelect;
  final List<_TabItem> items;

  /// The organization switcher, before More.
  final _TabItem? switcher;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.of(context).nav,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(children: [
            for (var i = 0; i < items.length; i++) ...[
              // The organization switcher, before More.
              if (i == items.length - 1 && switcher != null)
                Expanded(child: _TabButton(item: switcher!, selected: false, onTap: switcher!.onTap!)),
              Expanded(
                child: _TabButton(
                  item: items[i],
                  selected: i == index,
                  onTap: () => onSelect(i),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// A tab on the navigation, in its colours: the selected one at full
/// strength and bold, the one under the mouse highlighted whole.
class _TabButton extends StatefulWidget {
  const _TabButton({required this.item, required this.selected, required this.onTap});

  final _TabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabButton> createState() => _TabButtonState();
}

class _TabButtonState extends State<_TabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final item = widget.item;
    final selected = widget.selected;
    final on = colors.onNav;
    final color = selected || _hovered ? on : on.withValues(alpha: 0.68);
    // Under the mouse: the whole button, its label too. Nothing on a click.
    final highlight = on.withValues(alpha: _hovered ? 0.1 : 0);
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              // As tall as the slot: on a computer, as the lists' title bar ([TabAppBar]).
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(color: highlight, borderRadius: BorderRadius.circular(12)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(
                  height: 28,
                  child: Badge(
                    isLabelVisible: item.badge > 0,
                    // On any colour the navigation may have.
                    backgroundColor: on,
                    textColor: colors.nav,
                    offset: const Offset(10, -4),
                    label: Text(item.badge > 99 ? '99+' : '${item.badge}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 10)),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      child: Icon(
                        selected ? item.selectedIcon : item.icon,
                        key: ValueKey(selected),
                        size: 24,
                        color: color,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                    letterSpacing: -0.1,
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pill at the top while the connection to the server is down.
///
/// It waits a moment before showing, so a brief drop goes unnoticed.
class _ConnectionBanner extends StatefulWidget {
  const _ConnectionBanner();

  @override
  State<_ConnectionBanner> createState() => _ConnectionBannerState();
}

class _ConnectionBannerState extends State<_ConnectionBanner> {
  Timer? _timer;
  bool _show = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final connected = StoreScope.of(context).connected;
    if (connected) {
      _timer?.cancel();
      _timer = null;
      _show = false;
    } else if (!_show && _timer == null) {
      _timer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _show = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      top: _show ? top + 8 : -60,
      left: 0,
      right: 0,
      child: Center(
        child: Material(
          color: const Color(0xFF2B2F36),
          shape: const StadiumBorder(),
          elevation: 4,
          shadowColor: Colors.black26,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: store.retryNow,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox.square(
                  dimension: 13,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Text(
                  context.l10n.reconnecting,
                  style: const TextStyle(
                    fontFamily: fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
