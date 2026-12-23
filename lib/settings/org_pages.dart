import 'package:material_ui/material_ui.dart';

import '../store/session.dart';
import '../store/store.dart';
import '../ui/network_image.dart';
import '../ui/theme.dart';
import 'org_lists.dart';
import 'prefs_pages.dart';
import 'profile_pages.dart';
import 'settings_data.dart';
import 'widgets.dart';

const _r = SettingTarget.realm;

String? adminNotice(BuildContext context, SettingsData data, {bool owner = false}) {
  if (owner ? data.isOwner : data.isAdmin) return null;
  return owner
      ? context.t('조직 소유자만 바꿀 수 있습니다. 지금 설정을 볼 수 있습니다.', 'Only organization owners can change these. You can view them.')
      : context.t('조직 관리자만 바꿀 수 있습니다. 지금 설정을 볼 수 있습니다.', 'Only organization administrators can change these. You can view them.');
}

// Organization profile.

class OrgProfilePage extends StatelessWidget {
  const OrgProfilePage({super.key});

  static const orgTypes = [
    Choice(0, '지정 안 함', 'Unspecified'),
    Choice(10, '기업', 'Business'),
    Choice(20, '오픈소스 프로젝트', 'Open-source project'),
    Choice(30, '교육 (비영리)', 'Education (non-profit)'),
    Choice(35, '교육 (영리)', 'Education (for-profit)'),
    Choice(40, '연구', 'Research'),
    Choice(50, '행사, 학회', 'Event or conference'),
    Choice(60, '비영리 단체', 'Non-profit (registered)'),
    Choice(70, '정부', 'Government'),
    Choice(80, '정치 단체', 'Political group'),
    Choice(90, '커뮤니티', 'Community'),
    Choice(100, '개인', 'Personal'),
    Choice(1000, '기타', 'Other'),
  ];

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('조직 프로필', 'Organization profile'),
      notice: adminNotice(context, data),
      builder: (context, data) {
        final admin = data.isAdmin;
        Widget image(String? url, {double size = 72, double? width}) {
          if (url == null || url.isEmpty) {
            return Container(
              width: width ?? size,
              height: size,
              decoration: ShapeDecoration(
                color: AppColors.of(context).fill,
                shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Icon(Icons.image_outlined, color: AppColors.of(context).textTertiary),
            );
          }
          final resolved = store.resolveUrl(url);
          return ClipRSuperellipse(
            borderRadius: BorderRadius.circular(16),
            child: networkImage(resolved.toString(),
                headers: store.headersFor(resolved), width: width ?? size, height: size, fit: BoxFit.contain),
          );
        }

        Future<void> imageActions(String route, {Map<String, String> fields = const {}, required bool custom}) async {
          if (!admin) return showLocked(context);
          final picked = await pickChoice<String>(context, title: context.t('이미지', 'Image'), current: null, choices: [
            const Choice('upload', '새 이미지 올리기', 'Upload a new image'),
            if (custom) const Choice('delete', '기본값으로 되돌리기', 'Reset to default'),
          ]);
          if (picked == null || !context.mounted) return;
          if (picked.value == 'upload') {
            await uploadPickedImage(context, route, fields: fields);
          } else {
            await runSave(context, () => store.api.delete(route, fields));
          }
        }

        return [
          SettingsGroup(label: context.t('기본 정보', 'Profile'), children: [
            TextSetting(_r, 'name', context.t('조직 이름', 'Organization name'), maxLength: 40),
            ChoiceSetting(_r, 'org_type', context.t('조직 종류', 'Organization type'), orgTypes),
            TextSetting(_r, 'description', context.t('조직 설명', 'Organization description'), multiline: true, maxLength: 1000,
                emptyLabel: context.t('설명이 없습니다', 'No description')),
            BoolSetting(_r, 'want_advertise_in_communities_directory', context.t('커뮤니티 목록에 조직 알리기', 'Advertise organization in the communities directory')),
          ]),
          SettingsGroup(label: context.t('프로필 사진', 'Organization profile picture'), children: [
            SettingTile(
              title: context.t('아이콘', 'Icon'),
              subtitle: context.t('정사각형 이미지가 좋습니다', 'A square image works best'),
              trailing: image(data.realm['icon_url'] as String?, size: 48),
              enabled: admin,
              onTap: () => imageActions('realm/icon', custom: data.realm['icon_source'] == 'U'),
            ),
          ]),
          SettingsGroup(
            label: context.t('조직 로고', 'Organization logo'),
            footer: context.t('앱 왼쪽 위에 보이는 가로로 긴 로고입니다. 800×80 픽셀 이상을 권장합니다.',
                'A wide logo for the upper left corner of the app (at least 800×80 pixels recommended).'),
            children: [
              SettingTile(
                title: context.t('밝은 테마 로고', 'Light theme logo'),
                trailing: image(data.realm['logo_url'] as String?, size: 36, width: 120),
                enabled: admin,
                onTap: () => imageActions('realm/logo', fields: {'night': 'false'}, custom: data.realm['logo_source'] == 'U'),
              ),
              SettingTile(
                title: context.t('어두운 테마 로고', 'Dark theme logo'),
                trailing: image(data.realm['night_logo_url'] as String?, size: 36, width: 120),
                enabled: admin,
                onTap: () => imageActions('realm/logo', fields: {'night': 'true'}, custom: data.realm['night_logo_source'] == 'U'),
              ),
            ],
          ),
          if (data.isOwner)
            SettingsGroup(children: [
              SettingTile(
                title: context.t('조직 비활성화', 'Deactivate organization'),
                destructive: true,
                onTap: () => _deactivate(context, data),
              ),
            ]),
        ];
      },
    );
  }

  Future<void> _deactivate(BuildContext context, SettingsData data) async {
    final store = StoreScope.of(context);
    final session = SessionScope.of(context);
    final name = (data.realm['name'] as String?) ?? '';
    final typed = await promptValue(context,
        title: context.t('조직을 비활성화하시겠습니까?', 'Deactivate this organization?'),
        message: context.t('모든 사용자가 로그아웃되고 아무도 로그인할 수 없게 됩니다. 확인하려면 조직 이름 "$name"을 입력하십시오.',
            'Everyone will be logged out and nobody can log in. Type the organization name "$name" to confirm.'));
    if (typed == null || typed.trim() != name || !context.mounted) return;
    final ok = await runSave(context, () => store.api.post('realm/deactivate', const {}));
    if (ok) await session.logOut();
  }
}

// Organization settings.

class OrgSettingsPage extends StatelessWidget {
  const OrgSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('조직 설정', 'Organization settings'),
      notice: adminNotice(context, data),
      builder: (context, data) {
        final providers = [
          for (final p in ((data.realm['available_video_chat_providers'] as Map?) ?? const {}).values)
            Choice((p as Map)['id'] as int, _providerKo(p['name'] as String), p['name'] as String),
        ];
        final gifOptions = [
          for (final o in ((data.server['gif_rating_policy_options'] ?? data.realm['gif_rating_policy_options']) as Map? ?? const {}).values)
            Choice((o as Map)['id'] as int, _gifKo(o['id'] as int, o['name'] as String), o['name'] as String),
        ];
        final welcome = (data.realm['welcome_message_custom_text'] as String?) ?? '';
        return [
          if (data.has(_r, 'can_manage_billing_group'))
            SettingsGroup(label: context.t('결제', 'Billing'), children: [
              if (data.realm['enable_two_tier_billing'] == true)
                GroupSetting('workplace_users_group', context.t('업무 사용자', 'Workplace users')),
              GroupSetting('can_manage_billing_group', context.t('요금제와 결제를 관리할 수 있는 사람', 'Who can manage plans and billing')),
            ]),
          SettingsGroup(label: context.t('자동 메시지와 이메일', 'Automated messages and emails'), children: [
            ChoiceSetting(_r, 'default_language', context.t('자동 메시지와 초대 메일 언어', 'Language for automated messages and invitation emails'), languages),
            ChannelSetting('moderation_request_channel_id', context.t('신고 메시지를 보낼 채널', 'Moderation requests channel')),
            ChannelSetting('new_stream_announcements_stream_id', context.t('새 채널 알림 채널', 'New channel announcements')),
            ChannelSetting('signup_announcements_stream_id', context.t('새 사용자 알림 채널', 'New user announcements')),
            ChannelSetting('zulip_update_announcements_stream_id', context.t('서버 업데이트 알림 채널', 'Server update announcements')),
            BoolSetting(_r, 'send_channel_events_messages', context.t('채널 변경을 알림 봇이 알리기', 'Send automated notice for channel events')),
            if (data.server['settings_send_digest_emails'] != false) ...[
              BoolSetting(_r, 'digest_emails_enabled', context.t('자리를 비운 사용자에게 주간 요약 메일 보내기', 'Send weekly digest emails to inactive users')),
              if (data.realm['digest_emails_enabled'] == true)
                ChoiceSetting(_r, 'digest_weekday', context.t('요약 메일 보내는 요일', 'Day of the week to send digests'), const [
                  Choice(0, '월요일', 'Monday'),
                  Choice(1, '화요일', 'Tuesday'),
                  Choice(2, '수요일', 'Wednesday'),
                  Choice(3, '목요일', 'Thursday'),
                  Choice(4, '금요일', 'Friday'),
                  Choice(5, '토요일', 'Saturday'),
                  Choice(6, '일요일', 'Sunday'),
                ]),
            ],
          ]),
          SettingsGroup(label: context.t('가입 안내', 'Onboarding'), children: [
            ChoiceSetting(_r, 'default_avatar_source', context.t('기본 프로필 사진', 'Default avatar for new users'), const [
              Choice('G', 'Gravatar', 'Hosted by Gravatar'),
              Choice('J', '자동 생성 (Jdenticon)', 'Generated using Jdenticon'),
            ]),
            TextSetting(_r, 'welcome_message_custom_text', context.t('환영 봇 메시지', 'Custom Welcome Bot message'),
                multiline: true, maxLength: 8000, emptyLabel: context.t('보내지 않음', 'None')),
            if (welcome.isNotEmpty && data.isAdmin)
              SettingTile(
                title: context.t('나에게 테스트 메시지 보내기', 'Send me a test message'),
                onTap: () async {
                  final ok = await runSave(context,
                      () => store.api.post('realm/test_welcome_bot_custom_message', {'welcome_message_custom_text': welcome}));
                  if (ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('보냈습니다', 'Sent'))));
                  }
                },
              ),
            BoolSetting(_r, 'send_welcome_emails', context.t('새 사용자에게 환영 메일 보내기', 'Send welcome emails to new users')),
          ]),
          SettingsGroup(label: context.t('알림 보안', 'Notifications security'), children: [
            BoolSetting(_r, 'message_content_allowed_in_email_notifications', context.t('알림 메일에 메시지 내용 허용', 'Allow message content in message notification emails')),
            BoolSetting(_r, 'require_e2ee_push_notifications', context.t('모바일 알림을 종단간 암호화된 것만 허용', 'Require end-to-end encryption for push notification content')),
          ]),
          SettingsGroup(label: context.t('작성', 'Compose settings'), children: [
            if (providers.isNotEmpty) ChoiceSetting(_r, 'video_chat_provider', context.t('화상 통화 서비스', 'Call provider'), providers),
            if (data.realm['video_chat_provider'] == 1) const _JitsiSetting(),
            if (gifOptions.isNotEmpty) ChoiceSetting(_r, 'gif_rating_policy', context.t('GIF 등급', 'GIF rating'), gifOptions),
            ChoiceSetting(_r, 'topics_policy', context.t('주제 없음', 'Topics policy'), const [
              Choice('allow_empty_topic', '"주제 없음" 허용', 'Allow "general chat" topic'),
              Choice('disable_empty_topic', '"주제 없음" 허용 안 함', 'No "general chat" topic'),
            ]),
          ]),
          SettingsGroup(label: context.t('메시지 피드', 'Message feed settings'), children: [
            TextSetting(_r, 'default_code_block_language', context.t('기본 코드 블록 언어', 'Default language for code blocks'),
                hint: 'python', emptyLabel: context.t('없음', 'None')),
            BoolSetting(_r, 'enable_read_receipts', context.t('읽음 확인 켜기', 'Enable read receipts')),
            ChoiceSetting(_r, 'media_preview_size', context.t('이미지 미리보기 크기', 'Size of media previews'), const [
              Choice(100, '작게', 'Small'),
              Choice(150, '보통', 'Medium'),
              Choice(200, '크게', 'Large'),
            ]),
            BoolSetting(_r, 'inline_image_preview', context.t('링크된 이미지 미리보기', 'Show previews of uploaded and linked images and videos')),
            BoolSetting(_r, 'inline_url_embed_preview', context.t('링크된 웹사이트 미리보기', 'Show previews of linked websites')),
          ]),
          SettingsGroup(label: context.t('메시지 보존 기간', 'Message retention period'), children: [
            const _RetentionSetting(),
          ]),
        ];
      },
    );
  }

  static String _providerKo(String name) => switch (name) {
        'None' => '없음',
        _ => name,
      };

  static String _gifKo(int id, String name) => switch (id) {
        0 => '사용 안 함',
        1 => 'G 등급 (전체 관람가)',
        2 => 'PG 등급 (보호자 지도)',
        3 => 'PG-13 등급 (13세 미만 보호자 지도)',
        4 => 'R 등급 (제한)',
        _ => name,
      };
}

class _JitsiSetting extends StatelessWidget implements MaybeHidden {
  const _JitsiSetting();

  @override
  bool shownIn(SettingsData data) => data.has(_r, 'jitsi_server_url');

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final current = data.realm['jitsi_server_url'] as String?;
    final title = context.t('Jitsi 서버 주소', 'Jitsi server URL');
    return SettingTile(
      title: title,
      value: current ?? context.t('서버 기본값', 'Server default'),
      enabled: data.isAdmin,
      onTap: () async {
        if (!data.isAdmin) return showLocked(context);
        final picked = await pickChoice<String?>(context, title: title, current: current == null ? null : 'custom', choices: [
          Choice(null, '서버 기본값 (${data.server['server_jitsi_server_url'] ?? '없음'})', 'Server default (${data.server['server_jitsi_server_url'] ?? 'none'})'),
          const Choice('custom', '직접 입력…', 'Custom URL…'),
        ]);
        if (picked == null || !context.mounted) return;
        if (picked.value == null) {
          await runSave(context, () => data.save(_r, {'jitsi_server_url': SettingsData.json('default')}, local: {'jitsi_server_url': null}));
          return;
        }
        final v = await promptValue(context, title: title, initial: current ?? 'https://', keyboardType: TextInputType.url);
        if (v == null || v.trim().isEmpty || !context.mounted) return;
        await runSave(context, () => data.save(_r, {'jitsi_server_url': SettingsData.json(v.trim())}, local: {'jitsi_server_url': v.trim()}));
      },
    );
  }
}

class _RetentionSetting extends StatelessWidget implements MaybeHidden {
  const _RetentionSetting();

  @override
  bool shownIn(SettingsData data) => data.has(_r, 'message_retention_days');

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final current = data.realm['message_retention_days'] as int?;
    final title = context.t('메시지 보존 기간', 'Message retention period');
    final editable = data.isOwner && data.server['zulip_plan_is_not_limited'] != false;
    return SettingTile(
      title: title,
      subtitle: context.t('지난 메시지를 자동으로 지웁니다', 'Automatically delete old messages'),
      value: current == null || current < 0 ? context.t('영구 보존', 'Retain forever') : context.t('$current일', '$current days'),
      enabled: editable,
      onTap: () async {
        if (!editable) return showLocked(context, owner: true);
        final picked = await pickChoice<int>(context, title: title, current: current == null || current < 0 ? -1 : 0, choices: const [
          Choice(-1, '영구 보존', 'Retain forever'),
          Choice(0, '기간 정하기 (일)…', 'Custom (days)…'),
        ]);
        if (picked == null || !context.mounted) return;
        if (picked.value == -1) {
          await runSave(context, () => data.save(_r, {'message_retention_days': SettingsData.json('unlimited')}, local: {'message_retention_days': -1}));
          return;
        }
        final v = await promptValue(context, title: title, initial: current != null && current > 0 ? '$current' : '', keyboardType: TextInputType.number,
            message: context.t('이 기간보다 오래된 메시지는 지워지고 되살릴 수 없습니다.', 'Messages older than this are deleted for good.'));
        final days = int.tryParse(v?.trim() ?? '');
        if (days == null || days <= 0 || !context.mounted) return;
        await runSave(context, () => data.save(_r, {'message_retention_days': days}));
      },
    );
  }
}

// Permissions.

class OrgPermissionsPage extends StatelessWidget {
  const OrgPermissionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('조직 권한', 'Organization permissions'),
      notice: adminNotice(context, data),
      builder: (context, data) => [
        SettingsGroup(label: context.t('조직 가입', 'Joining the organization'), children: [
          BoolSetting(_r, 'invite_required', context.t('가입하려면 초대가 필요', 'Invitation required for joining')),
          GroupSetting('can_invite_users_group', context.t('이메일로 초대할 수 있는 사람', 'Who can send email invitations to new users')),
          GroupSetting('create_multiuse_invite_group', context.t('초대 링크를 만들 수 있는 사람', 'Who can create reusable invitation links')),
          const _JoinRestrictionSetting(),
          if (data.realm['emails_restricted_to_domains'] == true)
            SettingTile(
              title: context.t('허용된 도메인', 'Allowed domains'),
              value: data.domains.map((d) => d['domain']).join(', '),
              onTap: () => push(context, const DomainsPage()),
            ),
          const _WaitingPeriodSetting(),
        ]),
        SettingsGroup(label: context.t('채널 권한', 'Channel permissions'), children: [
          GroupSetting('can_create_public_channel_group', context.t('공개 채널을 만들 수 있는 사람', 'Who can create public channels')),
          if (data.server['server_web_public_streams_enabled'] == true) ...[
            BoolSetting(_r, 'enable_spectator_access', context.t('웹 공개 채널 허용', 'Allow creating web-public channels (visible to anyone on the Internet)')),
            if (data.realm['enable_spectator_access'] == true)
              GroupSetting('can_create_web_public_channel_group', context.t('웹 공개 채널을 만들 수 있는 사람', 'Who can create web-public channels')),
          ],
          GroupSetting('can_create_private_channel_group', context.t('비공개 채널을 만들 수 있는 사람', 'Who can create private channels')),
          GroupSetting('can_add_subscribers_group', context.t('다른 사람을 채널에 추가할 수 있는 사람', 'Who can subscribe others to channels')),
          GroupSetting('can_mention_many_users_group', context.t('많은 사람에게 알리는 멘션(@all)을 쓸 수 있는 사람', 'Who can notify a large number of users with a wildcard mention')),
          GroupSetting('can_set_topics_policy_group', context.t('채널의 주제 정책을 정할 수 있는 사람', 'Who can configure per-channel topic settings')),
        ]),
        SettingsGroup(label: context.t('그룹 권한', 'Group permissions'), children: [
          GroupSetting('can_manage_all_groups', context.t('모든 사용자 그룹을 관리할 수 있는 사람', 'Who can administer all user groups')),
          GroupSetting('can_create_groups', context.t('사용자 그룹을 만들 수 있는 사람', 'Who can create user groups')),
        ]),
        SettingsGroup(label: context.t('DM 권한', 'Direct message permissions'), children: [
          GroupSetting('direct_message_permission_group', context.t('DM 대화를 허용할 수 있는 사람', 'Who can authorize a direct message conversation')),
          GroupSetting('direct_message_initiator_group', context.t('DM 대화를 시작할 수 있는 사람', 'Who can start a direct message conversation')),
        ]),
        SettingsGroup(label: context.t('메시지 수정', 'Message editing'), children: [
          BoolSetting(_r, 'allow_message_editing', context.t('메시지 수정 허용', 'Allow message editing')),
          ChoiceSetting(_r, 'message_edit_history_visibility_policy', context.t('수정 기록 보기', 'Allow viewing the history of a message?'), const [
            Choice('all', '수정과 이동 기록 보기', 'Show edits and moves'),
            Choice('moves', '이동 기록만', 'Move history only'),
            Choice('none', '보지 않기', 'Don\'t allow'),
          ]),
          if (data.realm['allow_message_editing'] == true)
            TimeLimitSetting('message_content_edit_limit_seconds', context.t('메시지 수정 시간 제한', 'Time limit for editing messages')),
        ]),
        SettingsGroup(label: context.t('메시지 이동', 'Moving messages'), children: [
          GroupSetting('can_move_messages_between_topics_group', context.t('모든 채널에서 주제를 바꿀 수 있는 사람', 'Who can edit topics in any channel')),
          TimeLimitSetting('move_messages_within_stream_limit_seconds', context.t('주제 변경 시간 제한', 'Time limit for editing topics'),
              subtitle: context.t('운영자와 관리자에게는 적용되지 않습니다', 'Does not apply to moderators and administrators')),
          GroupSetting('can_move_messages_between_channels_group', context.t('메시지를 다른 채널로 옮길 수 있는 사람', 'Who can move messages out of any channel')),
          TimeLimitSetting('move_messages_between_streams_limit_seconds', context.t('채널 간 이동 시간 제한', 'Time limit for moving messages between channels'),
              subtitle: context.t('운영자와 관리자에게는 적용되지 않습니다', 'Does not apply to moderators and administrators')),
          GroupSetting('can_resolve_topics_group', context.t('주제를 해결됨으로 표시할 수 있는 사람', 'Who can resolve topics')),
        ]),
        SettingsGroup(label: context.t('메시지 삭제', 'Message deletion'), children: [
          GroupSetting('can_delete_any_message_group', context.t('모든 메시지를 지울 수 있는 사람', 'Who can delete any message')),
          GroupSetting('can_delete_own_message_group', context.t('자기 메시지를 지울 수 있는 사람', 'Who can delete their own messages everywhere')),
          TimeLimitSetting('message_content_delete_limit_seconds', context.t('메시지 삭제 시간 제한', 'Time limit for deleting messages'),
              subtitle: context.t('모든 메시지를 지울 수 있는 사람에게는 적용되지 않습니다', 'Does not apply to users who can delete any message')),
          GroupSetting('can_set_delete_message_policy_group', context.t('관리하는 채널의 삭제 권한을 정할 수 있는 사람', 'Who can allow users to delete messages in channels they administer')),
        ]),
        SettingsGroup(label: context.t('사용자 정보', 'User identity'), children: [
          BoolSetting(_r, 'require_unique_names', context.t('이름 중복 금지', 'Require unique names')),
          BoolSetting(_r, 'name_changes_disabled', context.t('이름 변경 막기', 'Prevent users from changing their name')),
          BoolSetting(_r, 'email_changes_disabled', context.t('이메일 변경 막기', 'Prevent users from changing their email address')),
          BoolSetting(_r, 'avatar_changes_disabled', context.t('프로필 사진 변경 막기', 'Prevent users from changing their avatar')),
        ]),
        SettingsGroup(label: context.t('게스트', 'Guests'), children: [
          BoolSetting(_r, 'enable_guest_user_indicator', context.t('게스트 이름 옆에 "(게스트)" 표시', 'Display "(guest)" after names of guest users')),
          BoolSetting(_r, 'enable_guest_user_dm_warning', context.t('게스트에게 DM을 보낼 때 경고', 'Warn when composing a DM to a guest')),
          GroupSetting('can_access_all_users_group', context.t('조직의 모든 사용자를 볼 수 있는 사람', 'Who can view all other users in the organization')),
        ]),
        SettingsGroup(label: context.t('기타 권한', 'Other permissions'), children: [
          GroupSetting('can_summarize_topics_group', context.t('AI 요약을 쓸 수 있는 사람', 'Who can use AI summaries')),
          GroupSetting('can_create_write_only_bots_group', context.t('메시지만 보내는 봇을 만들 수 있는 사람', 'Who can create bots that only send messages')),
          GroupSetting('can_create_bots_group', context.t('모든 종류의 봇을 만들 수 있는 사람', 'Who can create any bot')),
          GroupSetting('can_add_custom_emoji_group', context.t('커스텀 이모지를 추가할 수 있는 사람', 'Who can add custom emoji')),
        ]),
      ],
    );
  }
}

class _JoinRestrictionSetting extends StatelessWidget implements MaybeHidden {
  const _JoinRestrictionSetting();

  @override
  bool shownIn(SettingsData data) => data.has(_r, 'emails_restricted_to_domains');

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final restricted = data.realm['emails_restricted_to_domains'] == true;
    final noDisposable = data.realm['disallow_disposable_email_addresses'] == true;
    final current = restricted ? 2 : (noDisposable ? 1 : 0);
    const choices = [
      Choice(0, '제한 없음', 'No restrictions'),
      Choice(1, '일회용 이메일 주소 막기', 'Don\'t allow disposable email addresses'),
      Choice(2, '정해진 도메인만 허용', 'Restrict to a list of domains'),
    ];
    final title = context.t('새 사용자 이메일 도메인 제한', 'Restrict email domains of new users');
    return SettingTile(
      title: title,
      value: choices[current].label(context),
      enabled: data.isOwner,
      onTap: () async {
        if (!data.isOwner) return showLocked(context, owner: true);
        final picked = await pickChoice<int>(context, title: title, current: current, choices: choices);
        if (picked == null || picked.value == current || !context.mounted) return;
        await runSave(
            context,
            () => data.save(_r, {
                  'emails_restricted_to_domains': picked.value == 2,
                  'disallow_disposable_email_addresses': picked.value == 1,
                }));
      },
    );
  }
}

class _WaitingPeriodSetting extends StatelessWidget implements MaybeHidden {
  const _WaitingPeriodSetting();

  @override
  bool shownIn(SettingsData data) => data.has(_r, 'waiting_period_threshold');

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final current = (data.realm['waiting_period_threshold'] as int?) ?? 0;
    final title = context.t('정회원이 되기까지 기다리는 기간', 'Waiting period before new members turn into full members');
    return SettingTile(
      title: title,
      value: current == 0 ? context.t('없음', 'None') : context.t('$current일', '$current days'),
      enabled: data.isOwner,
      onTap: () async {
        if (!data.isOwner) return showLocked(context, owner: true);
        final picked = await pickChoice<int>(context, title: title, current: [0, 3].contains(current) ? current : -1, choices: const [
          Choice(0, '없음', 'None'),
          Choice(3, '3일', '3 days'),
          Choice(-1, '직접 입력 (일)…', 'Custom (days)…'),
        ]);
        if (picked == null || !context.mounted) return;
        var days = picked.value;
        if (days == -1) {
          final v = await promptValue(context, title: title, initial: '$current', keyboardType: TextInputType.number);
          days = int.tryParse(v?.trim() ?? '') ?? -1;
          if (days < 0 || !context.mounted) return;
        }
        if (days == current) return;
        await runSave(context, () => data.save(_r, {'waiting_period_threshold': days}));
      },
    );
  }
}

// Authentication methods.

class AuthMethodsPage extends StatelessWidget {
  const AuthMethodsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('인증 방법', 'Authentication methods'),
      notice: adminNotice(context, data, owner: true),
      builder: (context, data) {
        final methods = Map<String, dynamic>.from((data.realm['authentication_methods'] as Map?) ?? const {});
        bool enabled(Object? m) => m is Map ? m['enabled'] == true : m == true;
        return [
          SettingsGroup(
            footer: context.t('적어도 하나는 켜 두어야 합니다.', 'At least one method must be enabled.'),
            children: [
              for (final MapEntry(:key, :value) in methods.entries)
                SettingTile(
                  title: _name(context, key),
                  subtitle: value is Map && value['available'] == false ? (value['unavailable_reason'] as String?) : null,
                  enabled: data.isOwner && !(value is Map && value['available'] == false),
                  trailing: Switch.adaptive(
                    value: enabled(value),
                    onChanged: data.isOwner && !(value is Map && value['available'] == false)
                        ? (v) {
                            final next = {for (final e in methods.entries) e.key: e.key == key ? v : enabled(e.value)};
                            final local = {
                              for (final e in methods.entries)
                                e.key: e.value is Map ? {...(e.value as Map), 'enabled': next[e.key]} : next[e.key],
                            };
                            runSave(context, () => data.save(_r, {'authentication_methods': next}, local: {'authentication_methods': local}));
                          }
                        : null,
                  ),
                ),
            ],
          ),
        ];
      },
    );
  }

  static String _name(BuildContext context, String key) => switch (key) {
        'Email' => context.t('이메일과 비밀번호', 'Email'),
        'Dev' => context.t('개발용', 'Dev'),
        _ => key,
      };
}

/// The organization's default settings for new users.
class UserDefaultsPage extends StatelessWidget {
  const UserDefaultsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('새 사용자 기본 설정', 'Default user settings'),
      notice: adminNotice(context, data),
      builder: (context, data) => [
        SettingsGroup(children: [
          NavTile(
            icon: Icons.tune_rounded,
            color: const Color(0xFF6366F1),
            title: context.t('환경설정', 'Preferences'),
            onTap: () => push(context, const PreferencesPage(target: SettingTarget.defaults)),
          ),
          NavTile(
            icon: Icons.notifications_rounded,
            color: const Color(0xFFEF4444),
            title: context.t('알림', 'Notifications'),
            onTap: () => push(context, const NotificationsPage(target: SettingTarget.defaults)),
          ),
        ]),
        SettingsGroup(label: context.t('개인정보', 'Privacy'), children: [
          BoolSetting(SettingTarget.defaults, 'send_private_typing_notifications', context.t('DM 입력 중 표시 보내기', 'Let recipients see when a user is typing direct messages')),
          BoolSetting(SettingTarget.defaults, 'send_stream_typing_notifications', context.t('채널 입력 중 표시 보내기', 'Let recipients see when a user is typing channel messages')),
          BoolSetting(SettingTarget.defaults, 'send_read_receipts', context.t('읽음 확인 허용', 'Allow other users to view read receipts')),
          BoolSetting(SettingTarget.defaults, 'presence_enabled', context.t('접속 상태 표시', 'Display availability to other users')),
          ChoiceSetting(SettingTarget.defaults, 'email_address_visibility', context.t('이메일을 볼 수 있는 사람', 'Who can see the email address'), _visibility),
          BoolSetting(SettingTarget.defaults, 'allow_private_data_export', context.t('데이터 내보내기에 비공개 데이터 포함 허용', 'Let administrators export private data')),
        ]),
      ],
    );
  }

  static const _visibility = [
    Choice(1, '관리자, 운영자, 멤버, 게스트', 'Admins, moderators, members and guests'),
    Choice(2, '관리자, 운영자, 멤버', 'Admins, moderators and members'),
    Choice(5, '관리자, 운영자', 'Admins and moderators'),
    Choice(3, '관리자만', 'Admins only'),
    Choice(4, '아무도 없음', 'Nobody'),
  ];
}
