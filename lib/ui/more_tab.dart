import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart' show AppMark;
import '../config/app_config.g.dart';
import '../config/app_language.dart';
import '../config/app_text_size.dart';
import '../desktop/desktop_window.dart';
import '../settings/group_pages.dart' show GroupsPage;
import '../settings/org_color_picker.dart';
import '../settings/org_lists.dart' show UsersPage;
import '../settings/settings_home.dart';
import '../settings/widgets.dart' show Choice, pickChoice, roleName;
import '../store/session.dart';
import '../store/store.dart';
import 'adaptive.dart';
import 'channel_admin_page.dart';
import 'common.dart';
import 'friends_tab.dart';
import 'org_chooser.dart';
import 'scheduled.dart';
import 'theme.dart';

/// Profile, organizations, settings and app-level actions, in grouped cards.
class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final session = SessionScope.of(context);
    final account = StoreScope.of(context).account;
    // The organization: in a generic app the one in use, else the app's own.
    final name = appConfig.generic
        ? account.realmName ?? Uri.parse(account.realmUrl).host
        : appConfig.nameFor(Localizations.localeOf(context));
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.logout),
        content: Text(context.l10n.logoutConfirm(name)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false), child: Text(context.l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.of(context).badge),
            child: Text(context.l10n.logout),
          ),
        ],
      ),
    );
    if (ok == true) await session.logOut();
  }

  Future<void> _pickLanguage(BuildContext context) async {
    final system = context.l10n.languageSystem;
    final picked = await pickChoice<String?>(
      context,
      title: context.l10n.language,
      current: AppLanguage.instance.locale?.languageCode,
      choices: [
        Choice(null, system, system),
        const Choice('ko', '한국어', '한국어'),
        const Choice('en', 'English', 'English'),
      ],
    );
    if (picked == null) return;
    await AppLanguage.instance.set(picked.value == null ? null : Locale(picked.value!));
  }

  static const _textSizes = [
    Choice(1.0, '기본', 'Default'),
    Choice(1.1, '조금 크게', 'Slightly large'),
    Choice(1.2, '크게', 'Large'),
    Choice(1.3, '더 크게', 'Larger'),
    Choice(1.45, '가장 크게', 'Largest'),
  ];

  Future<void> _pickTextSize(BuildContext context) async {
    final picked = await pickChoice<double>(
      context,
      title: context.l10n.textSize,
      current: AppTextSize.instance.factor,
      choices: _textSizes,
    );
    if (picked == null) return;
    await AppTextSize.instance.set(picked.value);
  }

  /// The app's name and version, with its licenses a tap away (More has
  /// no row of its own for them).
  Future<void> _about(BuildContext context) async {
    final appName = appConfig.nameFor(Localizations.localeOf(context));
    final theme = Theme.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          const AppMark(size: 72),
          const SizedBox(height: 18),
          Text(appName, style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(context.l10n.aboutVersion(appConfig.version, appConfig.build), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 10),
          Text(context.l10n.aboutBasedOnZulip, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
        ]),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _licenses(context);
            },
            child: Text(context.l10n.openSourceLicenses),
          ),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(context.l10n.close)),
        ],
      ),
    );
  }

  /// Flutter's license page: the Dart packages and Flutter's own licenses,
  /// with those lib/licenses/extra_licenses.dart adds.
  void _licenses(BuildContext context) {
    showPageDialog(
      context,
      LicensePage(applicationName: appConfig.nameFor(Localizations.localeOf(context))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final self = store.self;
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: TabAppBar(title: context.l10n.tabMore),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        if (self != null)
          _Card(children: [
            InkWell(
              onTap: () => showProfile(context, self),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  UserAvatar(user: self, size: 60),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(self.fullName, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(store.account.email, style: theme.textTheme.bodySmall),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        if (appConfig.generic) const OrganizationsCard(),
        _Card(children: [
          ListenableBuilder(
            listenable: store.scheduled,
            builder: (context, _) => _Row(
              icon: Icons.schedule_send_rounded,
              iconColor: const Color(0xFFF59E0B),
              title: context.l10n.scheduledMessages,
              subtitle: store.scheduled.all.isEmpty
                  ? context.l10n.scheduledMessagesNone
                  : context.l10n.scheduledCount(store.scheduled.all.length),
              onTap: () => showPageDialog(context, const ScheduledMessagesPage()),
            ),
          ),
        ]),
        _Card(label: context.l10n.sectionSettings, children: [
          _Row(
            icon: Icons.person_rounded,
            iconColor: const Color(0xFF3B82F6),
            title: context.l10n.personalSettings,
            subtitle: context.l10n.personalSettingsSubtitle,
            onTap: () => showPageDialog(context, const PersonalSettingsPage()),
          ),
          if (store.settings.isAdmin)
            _Row(
              icon: Icons.manage_accounts_rounded,
              iconColor: const Color(0xFF0EA5E9),
              title: context.l10n.memberSettings,
              subtitle: context.l10n.memberSettingsSubtitle,
              onTap: () => showPageDialog(context, const UsersPage()),
            ),
          if (!store.settings.isGuest)
            _Row(
              icon: Icons.tag_rounded,
              iconColor: const Color(0xFF6366F1),
              title: context.l10n.channelAdmin,
              subtitle: context.l10n.channelAdminSubtitle,
              onTap: () => showPageDialog(context, const ChannelAdminPage()),
            ),
          if (!store.settings.isGuest)
            _Row(
              icon: Icons.groups_rounded,
              iconColor: const Color(0xFF8B5CF6),
              title: context.l10n.groupSettings,
              subtitle: context.l10n.groupSettingsSubtitle,
              onTap: () => showPageDialog(context, const GroupsPage()),
            ),
          _Row(
            icon: Icons.apartment_rounded,
            iconColor: const Color(0xFF10B981),
            title: context.l10n.organizationSettings,
            subtitle: roleName(context, store.settings.role),
            onTap: () => showPageDialog(context, const OrganizationSettingsPage()),
          ),
          // The organization's colour, the user's own, kept on this device.
          Builder(builder: (context) {
            final session = SessionScope.of(context);
            final color = Color(session.account?.color ?? appConfig.color);
            return _Row(
              icon: Icons.palette_rounded,
              iconColor: color,
              title: context.l10n.orgColor,
              subtitle: context.l10n.orgColorOwnSubtitle,
              trailing: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              onTap: () => pickOrgColor(context, session, current: color),
            );
          }),
        ]),
        if (DesktopWindow.supported)
          ListenableBuilder(
            listenable: DesktopWindow.instance,
            builder: (context, _) {
              final desktop = DesktopWindow.instance;
              final platform = Theme.of(context).platform;
              final mac = platform == TargetPlatform.macOS;
              final windows = platform == TargetPlatform.windows;
              return _Card(label: context.l10n.sectionDesktop, children: [
                _SwitchRow(
                  icon: Icons.notifications_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  title: context.l10n.desktopNotifications,
                  subtitle: context.l10n.desktopNotificationsSubtitle,
                  value: desktop.notifications,
                  onChanged: desktop.setNotifications,
                ),
                if (desktop.notifications)
                  _SwitchRow(
                    icon: Icons.visibility_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    title: context.l10n.notifyWhileActive,
                    subtitle: context.l10n.notifyWhileActiveSubtitle,
                    value: desktop.notifyWhileActive,
                    onChanged: desktop.setNotifyWhileActive,
                  ),
                _SwitchRow(
                  icon: Icons.move_to_inbox_rounded,
                  iconColor: const Color(0xFF3B82F6),
                  title: mac ? context.l10n.closeToMenuBar : context.l10n.closeToTray,
                  subtitle: mac ? context.l10n.closeToMenuBarSubtitle : context.l10n.closeToTraySubtitle,
                  value: desktop.closeToTray,
                  onChanged: desktop.setCloseToTray,
                ),
                _SwitchRow(
                  icon: Icons.power_settings_new_rounded,
                  iconColor: const Color(0xFF10B981),
                  title: windows ? context.l10n.startWithWindows : context.l10n.startAtLogin,
                  subtitle: windows
                      ? context.l10n.startWithWindowsSubtitle
                      : mac
                      ? context.l10n.startAtLoginSubtitleMac
                      : context.l10n.startAtLoginSubtitle,
                  value: desktop.startup,
                  onChanged: desktop.setStartup,
                ),
                if (windows || mac)
                  _Row(
                    icon: Icons.tune_rounded,
                    iconColor: const Color(0xFF64748B),
                    title: mac ? context.l10n.macNotificationSettings : context.l10n.windowsNotificationSettings,
                    onTap: () => launchUrl(Uri.parse(
                      mac
                          ? 'x-apple.systempreferences:com.apple.preference.notifications'
                          : 'ms-settings:notifications',
                    )),
                  ),
              ]);
            },
          ),
        _Card(label: context.l10n.sectionApp, children: [
          _Row(
            icon: Icons.language_rounded,
            iconColor: const Color(0xFF0EA5E9),
            title: context.l10n.language,
            subtitle: switch (AppLanguage.instance.locale?.languageCode) {
              'ko' => '한국어',
              'en' => 'English',
              _ => context.l10n.languageSystem,
            },
            onTap: () => _pickLanguage(context),
          ),
          ListenableBuilder(
            listenable: AppTextSize.instance,
            builder: (context, _) => _Row(
              icon: Icons.format_size_rounded,
              iconColor: const Color(0xFF8B5CF6),
              title: context.l10n.textSize,
              subtitle: _textSizes
                  .firstWhere((c) => c.value == AppTextSize.instance.factor, orElse: () => _textSizes.first)
                  .label(context),
              onTap: () => _pickTextSize(context),
            ),
          ),
          _Row(
            icon: Icons.info_rounded,
            iconColor: const Color(0xFF64748B),
            title: context.l10n.about,
            onTap: () => _about(context),
          ),
        ]),
        _Card(children: [
          _Row(
            icon: Icons.logout_rounded,
            iconColor: colors.badge,
            title: context.l10n.logout,
            titleColor: colors.badge,
            chevron: false,
            onTap: () => _confirmLogout(context),
          ),
        ]),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children, this.label});

  final List<Widget> children;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (label != null) SectionLabel(label!, padding: const EdgeInsets.fromLTRB(6, 14, 6, 8)),
      if (label == null) const SizedBox(height: 12),
      Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(indent: 64, color: colors.divider),
            children[i],
          ],
        ]),
      ),
    ]);
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.chevron = true,
    this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final bool chevron;

  /// In place of the chevron (a switch).
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: ShapeDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: theme.textTheme.titleMedium!
                      .copyWith(fontWeight: FontWeight.w500, color: titleColor)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitle!, style: theme.textTheme.bodySmall),
                ),
            ]),
          ),
          if (trailing != null)
            trailing!
          else if (chevron)
            Icon(Icons.chevron_right_rounded, color: colors.textTertiary),
        ]),
      ),
    );
  }
}

/// A [_Row] with a switch; a tap anywhere on it flips the switch.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => _Row(
        icon: icon,
        iconColor: iconColor,
        title: title,
        subtitle: subtitle,
        trailing: Switch.adaptive(value: value, onChanged: onChanged),
        onTap: () => onChanged(!value),
      );
}
