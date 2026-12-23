import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../config/notification_sound.dart';
import '../notifications/notifications.dart';
import '../store/store.dart';
import '../ui/theme.dart';
import 'settings_data.dart';
import 'widgets.dart';

/// Languages Zulip is translated into, by their own names.
const languages = [
  Choice('ko', '한국어', '한국어'),
  Choice('en', 'English', 'English'),
  Choice('ja', '日本語', '日本語'),
  Choice('zh-hans', '简体中文', '简体中文'),
  Choice('zh-tw', '繁體中文', '繁體中文'),
  Choice('vi', 'Tiếng Việt', 'Tiếng Việt'),
  Choice('id', 'Bahasa Indonesia', 'Bahasa Indonesia'),
  Choice('de', 'Deutsch', 'Deutsch'),
  Choice('es', 'Español', 'Español'),
  Choice('fr', 'Français', 'Français'),
  Choice('it', 'Italiano', 'Italiano'),
  Choice('nl', 'Nederlands', 'Nederlands'),
  Choice('pl', 'Polski', 'Polski'),
  Choice('pt', 'Português', 'Português'),
  Choice('ru', 'Русский', 'Русский'),
  Choice('tr', 'Türkçe', 'Türkçe'),
  Choice('uk', 'Українська', 'Українська'),
];

const _timezones = [
  'Asia/Seoul', 'Asia/Tokyo', 'Asia/Shanghai', 'Asia/Hong_Kong', 'Asia/Taipei', 'Asia/Singapore',
  'Asia/Ho_Chi_Minh', 'Asia/Bangkok', 'Asia/Jakarta', 'Asia/Manila', 'Asia/Kolkata', 'Asia/Dubai',
  'Australia/Sydney', 'Australia/Perth', 'Pacific/Auckland', 'Pacific/Honolulu',
  'Europe/London', 'Europe/Paris', 'Europe/Berlin', 'Europe/Madrid', 'Europe/Rome', 'Europe/Amsterdam',
  'Europe/Stockholm', 'Europe/Warsaw', 'Europe/Istanbul', 'Europe/Moscow', 'Africa/Cairo', 'Africa/Johannesburg',
  'America/New_York', 'America/Chicago', 'America/Denver', 'America/Los_Angeles', 'America/Anchorage',
  'America/Toronto', 'America/Vancouver', 'America/Mexico_City', 'America/Sao_Paulo', 'America/Buenos_Aires',
  'UTC',
];

/// Display and behavior preferences, for the user or, with
/// [SettingTarget.defaults], what new users start with.
class PreferencesPage extends StatelessWidget {
  const PreferencesPage({super.key, this.target = SettingTarget.user});

  final SettingTarget target;

  @override
  Widget build(BuildContext context) {
    final t = target;
    final defaults = t == SettingTarget.defaults;
    return SettingsPage(
      title: defaults ? context.t('새 사용자 기본 환경설정', 'Default preferences') : context.t('환경설정', 'Preferences'),
      notice: defaults && !settingsOf(context).isAdmin
          ? context.t('조직 관리자만 바꿀 수 있습니다. 지금 값을 볼 수 있습니다.', 'Only administrators can change these. You can view them.')
          : defaults
              ? context.t('새로 가입하는 사용자에게 적용됩니다. 이미 있는 사용자의 설정은 바뀌지 않습니다.',
                  'These apply to new users. Existing users keep their own settings.')
              : null,
      noticeIcon: defaults && settingsOf(context).isAdmin ? Icons.info_outline_rounded : Icons.lock_outline_rounded,
      builder: (context, data) {
        final emojisets = [
          for (final e in (data.mapFor(t)['emojiset_choices'] as List?) ?? const [])
            Choice((e as Map)['key'] as String, _emojisetKo(e['key'] as String, e['text'] as String), e['text'] as String),
        ];
        return [
          SettingsGroup(label: context.t('일반', 'General'), children: [
            ChoiceSetting(t, 'default_language', context.t('언어', 'Language'), languages,
                subtitle: defaults
                    ? null
                    : context.t('웹, 데스크톱, 알림 메일의 언어입니다. 앱 언어는 더보기에서 고릅니다.',
                        'For the web, desktop and emails. Pick the app\'s language in More.')),
            ChoiceSetting(t, 'twenty_four_hour_time', context.t('시간 형식', 'Time format'), const [
              Choice(true, '24시간 (17:00)', '24-hour clock (17:00)'),
              Choice(false, '12시간 (오후 5:00)', '12-hour clock (5:00 PM)'),
            ]),
            if (!defaults) const _TimezoneSetting(),
            if (!defaults)
              BoolSetting(t, 'web_suggest_update_timezone', context.t('컴퓨터 시간대로 바꾸자고 알려주기', 'Offer to update to my computer\'s time zone')),
          ]),
          SettingsGroup(label: context.t('테마', 'Theme'), children: [
            ChoiceSetting(t, 'color_scheme', context.t('색상 테마', 'Color scheme'), const [
              Choice(1, '자동 (시스템 설정 따르기)', 'Automatic (follows system settings)'),
              Choice(3, '밝게', 'Light'),
              Choice(2, '어둡게', 'Dark'),
            ], subtitle: defaults ? null : context.t('이 앱에도 적용됩니다', 'Applies to this app too')),
            BoolSetting(t, 'high_contrast_mode', context.t('고대비 모드', 'High contrast mode')),
            NumberSetting(t, 'web_font_size_px', context.t('메시지 글자 크기', 'Message-area font size'), unit: 'px', min: 12, max: 20),
            NumberSetting(t, 'web_line_height_percent', context.t('메시지 줄 간격', 'Message-area line height'), unit: '%', min: 122, max: 158),
            BoolSetting(t, 'fluid_layout_width', context.t('넓은 화면에서 전체 너비 사용', 'Use full width on wide screens')),
          ]),
          SettingsGroup(label: context.t('이모지', 'Emoji'), children: [
            if (emojisets.isNotEmpty) ChoiceSetting(t, 'emojiset', context.t('이모지 스타일', 'Emoji theme'), emojisets),
            BoolSetting(t, 'translate_emoticons', context.t('이모티콘을 이모지로 바꾸기', 'Convert emoticons to emoji'),
                subtitle: context.t(':) 를 😃 로', ':) becomes 😃')),
            BoolSetting(t, 'display_emoji_reaction_users', context.t('반응에 누른 사람 이름 표시', 'Display names of reacting users when few users have reacted')),
          ]),
          SettingsGroup(label: context.t('탐색', 'Navigation'), children: [
            ChoiceSetting(t, 'web_home_view', context.t('홈 화면', 'Home view'), const [
              Choice('inbox', '받은 편지함', 'Inbox'),
              Choice('recent', '최근 대화', 'Recent conversations'),
              Choice('all_messages', '모든 메시지', 'Combined feed'),
            ]),
            ChoiceSetting(t, 'web_channel_default_view', context.t('채널을 누르면 열리는 곳', 'Channel links in the left sidebar go to'), const [
              Choice(1, '채널의 맨 위 주제', 'Top topic in the channel'),
              Choice(4, '채널의 맨 위 안 읽은 주제', 'Top unread topic in the channel'),
              Choice(3, '주제 목록', 'List of topics'),
              Choice(2, '채널 피드', 'Channel feed'),
            ]),
            BoolSetting(t, 'web_escape_navigates_to_home_view', context.t('Esc 키로 홈 화면 가기', 'Escape key navigates to home view')),
            BoolSetting(t, 'web_navigate_to_sent_message', context.t('메시지를 보낸 대화로 이동', 'Automatically go to conversation where you sent a message')),
          ]),
          SettingsGroup(label: context.t('왼쪽 사이드바', 'Left sidebar'), children: [
            ChoiceSetting(t, 'demote_inactive_streams', context.t('비활성 채널 숨기기', 'Hide inactive channels'), const [
              Choice(1, '자동', 'Automatic'),
              Choice(2, '항상', 'Always'),
              Choice(3, '안 함', 'Never'),
            ]),
            ChoiceSetting(t, 'web_stream_unreads_count_display_policy', context.t('채널 안 읽은 수 표시', 'Show unread counts for'), const [
              Choice(1, '모든 채널', 'All channels'),
              Choice(2, '뮤트하지 않은 채널과 주제', 'Unmuted channels and topics'),
              Choice(3, '표시 안 함', 'No channels'),
            ]),
            BoolSetting(t, 'web_left_sidebar_unreads_count_summary', context.t('홈에 안 읽은 수 합계 표시', 'Show unread count total on home view')),
            BoolSetting(t, 'web_left_sidebar_show_channel_folders', context.t('사이드바에서 채널을 폴더로 묶기', 'Group channels by folder in the left sidebar')),
            BoolSetting(t, 'web_inbox_show_channel_folders', context.t('받은 편지함에서 채널을 폴더로 묶기', 'Group channels by folder in the inbox')),
            BoolSetting(t, 'starred_message_counts', context.t('별표 메시지 수 표시', 'Show counts for starred messages')),
          ]),
          SettingsGroup(label: context.t('사용자 목록', 'User list'), children: [
            ChoiceSetting(t, 'user_list_style', context.t('사용자 목록 모양', 'User list style'), const [
              Choice(1, '간단히', 'Compact'),
              Choice(2, '상태 메시지 표시', 'Show status text'),
              Choice(3, '프로필 사진 표시', 'Show avatar'),
            ]),
            BoolSetting(t, 'left_side_userlist', context.t('사용자 목록을 왼쪽에 표시', 'Show user list on left sidebar in narrow windows')),
          ]),
          SettingsGroup(label: context.t('메시지', 'Messages'), children: [
            ChoiceSetting(t, 'web_mark_read_on_scroll_policy', context.t('스크롤하면 읽음으로 표시', 'Automatically mark messages as read'), const [
              Choice(1, '항상', 'Always'),
              Choice(2, '대화 화면에서만', 'Only in conversation views'),
              Choice(3, '안 함', 'Never'),
            ]),
            ChoiceSetting(t, 'resolved_topic_notice_auto_read_policy', context.t('해결된 주제 알림을 읽음으로 표시', 'Automatically mark resolved topic notices as read'), const [
              Choice('always', '항상', 'Always'),
              Choice('except_followed', '팔로우하는 주제만 빼고', 'Except in topics I\'m following'),
              Choice('never', '안 함', 'Never'),
            ]),
            ChoiceSetting(t, 'web_animate_image_previews', context.t('움직이는 이미지 재생', 'Play animated images'), const [
              Choice('always', '항상', 'Always'),
              Choice('on_hover', '마우스를 올렸을 때', 'On hover'),
              Choice('never', '이미지 뷰어에서만', 'Only in image viewer'),
            ]),
            BoolSetting(t, 'receives_typing_notifications', context.t('다른 사람 입력 중 표시', 'Show when other users are typing')),
            BoolSetting(t, 'enter_sends', context.t('Enter 키로 보내기', 'Enter sends message')),
            BoolSetting(t, 'enable_drafts_synchronization', context.t('임시 저장 글 동기화', 'Save drafts to the server')),
          ]),
          SettingsGroup(label: context.t('AI', 'AI'), children: [
            BoolSetting(t, 'hide_ai_features', context.t('AI 기능 숨기기', 'Hide AI features')),
          ]),
        ];
      },
    );
  }

  static String _emojisetKo(String key, String text) => switch (key) {
        'google' => '구글',
        'twitter' => '트위터',
        'text' => '일반 텍스트',
        _ => text,
      };
}

class _TimezoneSetting extends StatelessWidget implements MaybeHidden {
  const _TimezoneSetting();

  @override
  bool shownIn(SettingsData data) => data.user.containsKey('timezone');

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final current = (data.user['timezone'] as String?) ?? '';
    final title = context.t('시간대', 'Time zone');
    return SettingTile(
      title: title,
      value: current.isEmpty ? context.t('설정 안 됨', 'Not set') : current,
      onTap: () async {
        final picked = await pickChoice<String>(context, title: title, current: current, choices: [
          if (current.isNotEmpty && !_timezones.contains(current)) Choice(current, current, current),
          for (final z in _timezones) Choice(z, z, z),
          const Choice('custom', '직접 입력…', 'Other…'),
        ]);
        if (picked == null || !context.mounted) return;
        var zone = picked.value;
        if (zone == 'custom') {
          final v = await promptValue(context, title: title, initial: current, hint: 'Asia/Seoul');
          if (v == null || v.trim().isEmpty) return;
          zone = v.trim();
        }
        if (zone == current || !context.mounted) return;
        await runSave(context, () => data.save(SettingTarget.user, {'timezone': zone}));
      },
    );
  }
}

/// Notification settings, for the user or as new users' defaults.
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, this.target = SettingTarget.user});

  final SettingTarget target;

  @override
  Widget build(BuildContext context) {
    final t = target;
    final defaults = t == SettingTarget.defaults;
    final store = StoreScope.of(context);
    return SettingsPage(
      title: defaults ? context.t('새 사용자 기본 알림', 'Default notifications') : context.t('알림', 'Notifications'),
      notice: defaults && !settingsOf(context).isAdmin
          ? context.t('조직 관리자만 바꿀 수 있습니다. 지금 값을 볼 수 있습니다.', 'Only administrators can change these. You can view them.')
          : null,
      builder: (context, data) {
        final desktop = context.t('데스크톱 알림', 'Desktop notifications');
        final audible = context.t('소리', 'Audible');
        final mobile = context.t('모바일 푸시 알림', 'Mobile notifications');
        final email = context.t('이메일 알림', 'Email notifications');
        final wildcard = context.t('@all 멘션 알림', '@all mentions');
        final subs = store.subscriptions.values.toList()..sort((a, b) => a.name.compareTo(b.name));
        return [
          if (!defaults)
            SettingsGroup(label: context.t('이 기기', 'This device'), children: [
              ListenableBuilder(
                listenable: AppNotificationSound.instance,
                builder: (context, _) {
                  final sound = AppNotificationSound.instance.sound;
                  return SettingTile(
                    title: context.t('알림 소리', 'Notification sound'),
                    value: context.t(sound.ko, sound.en),
                    onTap: () => push(context, const _NotificationSoundPage()),
                  );
                },
              ),
            ]),
          SettingsGroup(label: context.t('채널', 'Channels'), children: [
            BoolSetting(t, 'enable_stream_desktop_notifications', desktop),
            BoolSetting(t, 'enable_stream_audible_notifications', audible),
            BoolSetting(t, 'enable_stream_push_notifications', mobile),
            BoolSetting(t, 'enable_stream_email_notifications', email),
            BoolSetting(t, 'wildcard_mentions_notify', wildcard),
          ]),
          SettingsGroup(label: context.t('DM, 멘션, 알림 단어', 'DMs, mentions, and alerts'), children: [
            BoolSetting(t, 'enable_desktop_notifications', desktop),
            BoolSetting(t, 'enable_sounds', audible),
            BoolSetting(t, 'enable_offline_push_notifications', mobile),
            BoolSetting(t, 'enable_offline_email_notifications', email),
          ]),
          SettingsGroup(label: context.t('팔로우하는 주제', 'Followed topics'), children: [
            BoolSetting(t, 'enable_followed_topic_desktop_notifications', desktop),
            BoolSetting(t, 'enable_followed_topic_audible_notifications', audible),
            BoolSetting(t, 'enable_followed_topic_push_notifications', mobile),
            BoolSetting(t, 'enable_followed_topic_email_notifications', email),
            BoolSetting(t, 'enable_followed_topic_wildcard_mentions_notify', wildcard),
          ]),
          if (!defaults && subs.isNotEmpty)
            SettingsGroup(
              label: context.t('채널별 알림', 'Per-channel notifications'),
              footer: context.t('채널마다 위의 기본값과 다르게 정할 수 있습니다.', 'Override the defaults above for a channel.'),
              children: [
                for (final s in subs)
                  SettingTile(
                    title: '#${s.name}',
                    value: s.notifications.values.any((v) => v != null) ? context.t('직접 설정', 'Custom') : context.t('기본값', 'Default'),
                    onTap: () => push(context, _ChannelNotificationsPage(streamId: s.streamId)),
                  ),
              ],
            ),
          SettingsGroup(label: context.t('주제 알림', 'Topic notifications'), children: [
            ChoiceSetting(t, 'automatically_follow_topics_policy', context.t('참여한 주제 자동 팔로우', 'Automatically follow topics'), _autoPolicy),
            BoolSetting(t, 'automatically_follow_topics_where_mentioned', context.t('나를 멘션한 주제 자동 팔로우', 'Automatically follow topics where I\'m mentioned')),
            ChoiceSetting(t, 'automatically_unmute_topics_in_muted_streams_policy', context.t('뮤트한 채널에서 주제 자동 뮤트 해제', 'Automatically unmute topics in muted channels'), _autoPolicy),
          ]),
          SettingsGroup(label: context.t('데스크톱', 'Desktop'), children: [
            ChoiceSetting(t, 'desktop_icon_count_display', context.t('안 읽은 수 배지', 'Unread count badge'), const [
              Choice(1, '안 읽은 모든 메시지', 'All unread messages'),
              Choice(2, 'DM, 멘션, 팔로우하는 주제', 'DMs, mentions, and followed topics'),
              Choice(3, 'DM과 멘션', 'DMs and mentions'),
              Choice(4, '표시 안 함', 'None'),
            ]),
            BoolSetting(t, 'pm_content_in_desktop_notifications', context.t('데스크톱 알림에 DM 내용 포함', 'Include content of direct messages in desktop notifications')),
          ]),
          SettingsGroup(label: context.t('모바일', 'Mobile'), children: [
            BoolSetting(t, 'enable_online_push_notifications', context.t('접속 중에도 모바일 알림 보내기', 'Send mobile notifications even if I\'m online')),
          ]),
          SettingsGroup(label: context.t('이메일', 'Email'), children: [
            ChoiceSetting(t, 'email_notifications_batching_period_seconds', context.t('알림 메일 모아 보내기', 'Delay before sending message notification emails'), const [
              Choice(120, '2분', '2 minutes'),
              Choice(300, '5분', '5 minutes'),
              Choice(600, '10분', '10 minutes'),
              Choice(1800, '30분', '30 minutes'),
              Choice(3600, '1시간', '1 hour'),
              Choice(21600, '6시간', '6 hours'),
              Choice(86400, '1일', '1 day'),
              Choice(604800, '1주', '1 week'),
            ]),
            ChoiceSetting(t, 'realm_name_in_email_notifications_policy', context.t('메일 제목에 조직 이름 넣기', 'Include organization name in subject of message notification emails'), const [
              Choice(1, '자동', 'Automatic'),
              Choice(2, '항상', 'Always'),
              Choice(3, '안 함', 'Never'),
            ]),
            BoolSetting(t, 'message_content_in_email_notifications', context.t('알림 메일에 메시지 내용 포함', 'Include message content in message notification emails')),
            if (data.realm['digest_emails_enabled'] == true)
              BoolSetting(t, 'enable_digest_emails', context.t('자리를 비웠을 때 요약 메일 보내기', 'Send digest emails when I\'m away')),
            BoolSetting(t, 'enable_login_emails', context.t('새 로그인 알림 메일 보내기', 'Send email notifications for new logins to my account')),
            BoolSetting(t, 'enable_marketing_emails', context.t('소식지 받기 (1년에 몇 번)', 'Send me the low-traffic newsletter (a few emails a year)')),
          ]),
        ];
      },
    );
  }

  static const _autoPolicy = [
    Choice(1, '내가 참여한 주제', 'Topics I participate in'),
    Choice(2, '내가 메시지를 보낸 주제', 'Topics I send a message to'),
    Choice(3, '내가 시작한 주제', 'Topics I start'),
    Choice(4, '안 함', 'Never'),
  ];
}

class _ChannelNotificationsPage extends StatelessWidget {
  const _ChannelNotificationsPage({required this.streamId});

  final int streamId;

  static const _global = {
    'desktop_notifications': 'enable_stream_desktop_notifications',
    'audible_notifications': 'enable_stream_audible_notifications',
    'push_notifications': 'enable_stream_push_notifications',
    'email_notifications': 'enable_stream_email_notifications',
    'wildcard_mentions_notify': 'wildcard_mentions_notify',
  };

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final sub = store.subscriptions[streamId];
        return SettingsPage(
          title: '#${sub?.name ?? ''}',
          builder: (context, data) {
            if (sub == null) return const [];
            Future<void> set(Map<String, bool> values) => runSave(
                context,
                () => store.api.post('users/me/subscriptions/properties', {
                      'subscription_data': [
                        for (final MapEntry(:key, :value) in values.entries)
                          {'stream_id': streamId, 'property': key, 'value': value},
                      ],
                    }));
            String label(String key) => switch (key) {
                  'desktop_notifications' => context.t('데스크톱 알림', 'Desktop notifications'),
                  'audible_notifications' => context.t('소리', 'Audible'),
                  'push_notifications' => context.t('모바일 푸시 알림', 'Mobile notifications'),
                  'email_notifications' => context.t('이메일 알림', 'Email notifications'),
                  _ => context.t('@all 멘션 알림', '@all mentions'),
                };
            return [
              SettingsGroup(
                footer: context.t('따로 정하지 않은 항목은 알림 설정의 채널 기본값을 따릅니다.',
                    'Anything not set here follows your channel defaults.'),
                children: [
                  for (final key in Subscription.notificationKeys)
                    SettingTile(
                      title: label(key),
                      subtitle: sub.notifications[key] == null ? context.t('기본값', 'Default') : null,
                      trailing: Switch.adaptive(
                        value: sub.notifications[key] ?? (data.user[_global[key]] == true),
                        onChanged: (v) => set({key: v}),
                      ),
                    ),
                ],
              ),
              SettingsGroup(children: [
                SettingTile(
                  title: context.t('기본값으로 되돌리기', 'Reset to defaults'),
                  onTap: () => set({for (final k in Subscription.notificationKeys) k: data.user[_global[k]] == true}),
                ),
              ]),
            ];
          },
        );
      },
    );
  }
}

/// The notice under org-wide defaults pages, and the like.
class FootNote extends StatelessWidget {
  const FootNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
        child: Text(text, style: TextStyle(fontSize: 12.5, color: AppColors.of(context).textTertiary)),
      );
}

/// This device's notification sound, from the app's own: a tap picks
/// one and plays it, so each can be heard before settling on one.
class _NotificationSoundPage extends StatelessWidget {
  const _NotificationSoundPage();

  @override
  Widget build(BuildContext context) => SettingsPage(
        title: context.t('알림 소리', 'Notification sound'),
        builder: (context, data) => [
          ListenableBuilder(
            listenable: AppNotificationSound.instance,
            builder: (context, _) {
              final current = AppNotificationSound.instance.sound;
              final primary = Theme.of(context).colorScheme.primary;
              return SettingsGroup(
                footer: context.t('소리를 누르면 이 기기의 알림 소리로 정해지고 한 번 재생됩니다.',
                    'Tap a sound to use it on this device; it plays once.'),
                children: [
                  for (final sound in NotificationSound.values)
                    SettingTile(
                      title: context.t(sound.ko, sound.en),
                      trailing: sound == current ? Icon(Icons.check_rounded, color: primary, size: 22) : null,
                      chevron: false,
                      onTap: () => _pickSound(sound),
                    ),
                ],
              );
            },
          ),
        ],
      );
}

Future<void> _pickSound(NotificationSound sound) async {
  unawaited(previewNotificationSound(sound));
  if (sound == AppNotificationSound.instance.sound) return;
  await AppNotificationSound.instance.set(sound);
  await Notifications.soundChanged();
}
