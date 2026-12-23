import 'package:material_ui/material_ui.dart';

import 'list_pages.dart';
import 'org_lists.dart';
import 'org_pages.dart';
import 'prefs_pages.dart';
import 'profile_pages.dart';
import 'widgets.dart';

/// The user's own settings, as in Zulip's "Personal settings".
class PersonalSettingsPage extends StatelessWidget {
  const PersonalSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(
        title: context.t('개인 설정', 'Personal settings'),
        builder: (context, data) => [
          SettingsGroup(children: [
            NavTile(
              icon: Icons.person_rounded,
              color: const Color(0xFF3B82F6),
              title: context.t('프로필', 'Profile'),
              subtitle: context.t('이름, 사진, 상태, 추가 정보', 'Name, photo, status, details'),
              onTap: () => push(context, const ProfilePage()),
            ),
            NavTile(
              icon: Icons.shield_rounded,
              color: const Color(0xFF10B981),
              title: context.t('계정 및 개인정보', 'Account & privacy'),
              subtitle: context.t('이메일, 비밀번호, API 키, 공개 범위', 'Email, password, API key, privacy'),
              onTap: () => push(context, const AccountPage()),
            ),
            NavTile(
              icon: Icons.tune_rounded,
              color: const Color(0xFF6366F1),
              title: context.t('환경설정', 'Preferences'),
              subtitle: context.t('언어, 테마, 시간, 표시 방법', 'Language, theme, time, display'),
              onTap: () => push(context, const PreferencesPage()),
            ),
            NavTile(
              icon: Icons.notifications_rounded,
              color: const Color(0xFFEF4444),
              title: context.t('알림', 'Notifications'),
              subtitle: context.t('채널, DM, 팔로우 주제, 이메일', 'Channels, DMs, followed topics, email'),
              onTap: () => push(context, const NotificationsPage()),
            ),
          ]),
          SettingsGroup(children: [
            if (!data.isGuest)
              NavTile(
                icon: Icons.smart_toy_rounded,
                color: const Color(0xFF8B5CF6),
                title: context.t('내 봇', 'Your bots'),
                onTap: () => push(context, const BotsPage()),
              ),
            NavTile(
              icon: Icons.campaign_rounded,
              color: const Color(0xFFF59E0B),
              title: context.t('알림 단어', 'Alert words'),
              onTap: () => push(context, const AlertWordsPage()),
            ),
            NavTile(
              icon: Icons.cloud_upload_rounded,
              color: const Color(0xFF14B8A6),
              title: context.t('업로드한 파일', 'Uploaded files'),
              onTap: () => push(context, const UploadedFilesPage()),
            ),
            NavTile(
              icon: Icons.tag_rounded,
              color: const Color(0xFF0EA5E9),
              title: context.t('주제', 'Topics'),
              subtitle: context.t('팔로우, 뮤트한 주제', 'Followed and muted topics'),
              onTap: () => push(context, const TopicsPage()),
            ),
            NavTile(
              icon: Icons.person_off_rounded,
              color: const Color(0xFF64748B),
              title: context.t('뮤트한 사용자', 'Muted users'),
              onTap: () => push(context, const MutedUsersPage()),
            ),
          ]),
        ],
      );
}

/// The organization's settings, as in Zulip's "Organization settings":
/// administrators change them, others see them with a lock or not at all,
/// as Zulip's web app does.
class OrganizationSettingsPage extends StatelessWidget {
  const OrganizationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(
        title: context.t('조직 관리', 'Manage organization'),
        builder: (context, data) {
          final admin = data.isAdmin;
          return [
            NoticeBanner(
              admin
                  ? context.t('${roleName(context, data.role)} 권한으로 조직 설정을 바꿀 수 있습니다.',
                      'As ${roleName(context, data.role).toLowerCase()}, you can change organization settings.')
                  : context.t('조직 설정은 관리자만 바꿀 수 있습니다. 자물쇠가 있는 항목은 볼 수만 있습니다.',
                      'Only administrators can change organization settings. Locked items are view-only.'),
              icon: admin ? Icons.verified_user_outlined : Icons.lock_outline_rounded,
            ),
            SettingsGroup(label: context.t('조직', 'Organization'), children: [
              NavTile(
                icon: Icons.apartment_rounded,
                color: const Color(0xFF3B82F6),
                title: context.t('조직 프로필', 'Organization profile'),
                locked: !admin,
                onTap: () => push(context, const OrgProfilePage()),
              ),
              NavTile(
                icon: Icons.settings_rounded,
                color: const Color(0xFF64748B),
                title: context.t('조직 설정', 'Organization settings'),
                locked: !admin,
                onTap: () => push(context, const OrgSettingsPage()),
              ),
              NavTile(
                icon: Icons.admin_panel_settings_rounded,
                color: const Color(0xFF10B981),
                title: context.t('조직 권한', 'Organization permissions'),
                locked: !admin,
                onTap: () => push(context, const OrgPermissionsPage()),
              ),
              NavTile(
                icon: Icons.key_rounded,
                color: const Color(0xFFF59E0B),
                title: context.t('인증 방법', 'Authentication methods'),
                locked: !data.isOwner,
                onTap: () => push(context, const AuthMethodsPage()),
              ),
              NavTile(
                icon: Icons.manage_accounts_rounded,
                color: const Color(0xFF6366F1),
                title: context.t('새 사용자 기본 설정', 'Default user settings'),
                locked: !admin,
                onTap: () => push(context, const UserDefaultsPage()),
              ),
            ]),
            SettingsGroup(label: context.t('사람과 봇', 'People and bots'), children: [
              if (!data.isGuest)
                NavTile(
                  icon: Icons.group_rounded,
                  color: const Color(0xFF0EA5E9),
                  title: context.t('사용자', 'Users'),
                  subtitle: context.t('역할, 채널, 그룹, 비활성화, 초대', 'Roles, channels, groups, deactivation, invitations'),
                  onTap: () => push(context, const UsersPage()),
                ),
              if (!data.isGuest)
                NavTile(
                  icon: Icons.smart_toy_rounded,
                  color: const Color(0xFF8B5CF6),
                  title: context.t('모든 봇', 'All bots'),
                  locked: !admin,
                  onTap: () => push(context, const OrgBotsPage()),
                ),
              if (admin)
                NavTile(
                  icon: Icons.badge_rounded,
                  color: const Color(0xFFEC4899),
                  title: context.t('프로필 항목', 'Custom profile fields'),
                  onTap: () => push(context, const ProfileFieldsPage()),
                ),
            ]),
            SettingsGroup(label: context.t('메시지와 채널', 'Messages and channels'), children: [
              NavTile(
                icon: Icons.emoji_emotions_rounded,
                color: const Color(0xFFF59E0B),
                title: context.t('커스텀 이모지', 'Custom emoji'),
                locked: !data.can('can_add_custom_emoji_group'),
                onTap: () => push(context, const CustomEmojiPage()),
              ),
              NavTile(
                icon: Icons.link_rounded,
                color: const Color(0xFF14B8A6),
                title: context.t('자동 링크', 'Linkifiers'),
                locked: !admin,
                onTap: () => push(context, const LinkifiersPage()),
              ),
              NavTile(
                icon: Icons.code_rounded,
                color: const Color(0xFF475569),
                title: context.t('코드 실행 환경', 'Code playgrounds'),
                locked: !admin,
                onTap: () => push(context, const PlaygroundsPage()),
              ),
              NavTile(
                icon: Icons.folder_rounded,
                color: const Color(0xFFEAB308),
                title: context.t('채널 폴더', 'Channel folders'),
                locked: !admin,
                onTap: () => push(context, const ChannelFoldersPage()),
              ),
              NavTile(
                icon: Icons.playlist_add_check_rounded,
                color: const Color(0xFF22C55E),
                title: context.t('기본 채널', 'Default channels'),
                locked: !admin,
                onTap: () => push(context, const DefaultChannelsPage()),
              ),
            ]),
            if (admin)
              SettingsGroup(label: context.t('데이터', 'Data'), children: [
                NavTile(
                  icon: Icons.download_rounded,
                  color: const Color(0xFF0F766E),
                  title: context.t('데이터 내보내기', 'Data exports'),
                  onTap: () => push(context, const DataExportsPage()),
                ),
              ]),
          ];
        },
      );
}
