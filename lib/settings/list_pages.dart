import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../store/store.dart';
import '../ui/theme.dart';
import 'profile_pages.dart';
import 'settings_data.dart';
import 'widgets.dart';

// Bots.

const botTypes = [
  Choice(1, '일반 봇', 'Generic bot', detailKo: 'API로 무엇이든 할 수 있습니다', detailEn: 'Can do anything through the API'),
  Choice(2, '수신 웹훅', 'Incoming webhook', detailKo: '메시지 보내기만 할 수 있습니다', detailEn: 'Can only send messages'),
  Choice(3, '발신 웹훅', 'Outgoing webhook', detailKo: '멘션되면 외부 URL을 호출합니다', detailEn: 'Calls a URL when mentioned'),
  Choice(4, '내장 봇', 'Embedded bot', detailKo: '서버에서 돌아가는 봇', detailEn: 'Runs on the server'),
];

String botTypeName(BuildContext context, int? type) =>
    botTypes.where((c) => c.value == type).firstOrNull?.label(context) ?? '';

/// Our own bots, or with [all] every bot in the organization (for
/// administrators).
class BotsPage extends StatelessWidget {
  const BotsPage({super.key, this.all = false});

  final bool all;

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final canCreate = data.can('can_create_bots_group') || data.can('can_create_write_only_bots_group');
    return SettingsPage(
      title: all ? context.t('모든 봇', 'All bots') : context.t('내 봇', 'Your bots'),
      notice: all && !data.isAdmin
          ? context.t('조직의 봇을 볼 수 있습니다. 바꾸려면 관리자 권한이 필요합니다.', 'You can view the organization\'s bots. Changing them needs an administrator.')
          : null,
      builder: (context, data) {
        // The bots' names and owners are in the user list; `realm_bots`
        // only adds their defaults and services (and for administrators
        // covers every bot, not just their own).
        final bots = [
          for (final u in data.users.values)
            if (u['is_bot'] == true && u['bot_type'] != null && (all || u['bot_owner_id'] == data.selfUserId)) u,
        ]..sort((a, b) => ((a['full_name'] as String?) ?? '').compareTo((b['full_name'] as String?) ?? ''));
        final active = [for (final b in bots) if (b['is_active'] != false) b];
        final inactive = [for (final b in bots) if (b['is_active'] == false) b];
        Widget tile(Map<String, dynamic> b) => ItemTile(
              leading: avatarOf(b),
              title: (b['full_name'] as String?) ?? '',
              subtitle: [
                botTypeName(context, b['bot_type'] as int?),
                if (all) context.t('소유자: ${data.nameOf((b['bot_owner_id'] ?? b['owner_id'] ?? 0) as int)}', 'Owner: ${data.nameOf((b['bot_owner_id'] ?? b['owner_id'] ?? 0) as int)}'),
              ].where((s) => s.isNotEmpty).join(' · '),
              onTap: () => push(context, BotPage(botId: b['user_id'] as int)),
            );
        return [
          SettingsGroup(
            label: context.t('활성', 'Active'),
            children: active.isEmpty ? [EmptyNote(context.t('봇이 없습니다', 'No bots'))] : [for (final b in active) tile(b)],
          ),
          if (inactive.isNotEmpty)
            SettingsGroup(label: context.t('비활성', 'Deactivated'), children: [for (final b in inactive) tile(b)]),
          if (!all && canCreate && !data.isGuest)
            AddButton(context.t('새 봇 만들기', 'Add a new bot'), onPressed: () => push(context, const _NewBotPage())),
        ];
      },
    );
  }
}

class _NewBotPage extends StatefulWidget {
  const _NewBotPage();

  @override
  State<_NewBotPage> createState() => _NewBotPageState();
}

class _NewBotPageState extends State<_NewBotPage> {
  final _name = TextEditingController();
  final _short = TextEditingController();
  final _url = TextEditingController();
  int _type = 1;
  int _interface = 1;
  String? _service;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _short.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final store = StoreScope.of(context);
    setState(() => _saving = true);
    final ok = await runSave(context, () async {
      await store.api.post('bots', {
        'full_name': _name.text.trim(),
        'short_name': _short.text.trim(),
        'bot_type': _type,
        if (_type == 3) 'payload_url': SettingsData.json(_url.text.trim()),
        if (_type == 3) 'interface_type': _interface,
        if (_type == 4 && _service != null) 'service_name': _service,
        if (_type == 4) 'config_data': <String, String>{},
      });
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final full = data.can('can_create_bots_group');
    final embedded = [
      for (final b in (data.realm['embedded_bots'] as List?) ?? const []) (b as Map)['name'] as String,
    ];
    final types = [
      for (final c in botTypes)
        if (c.value == 2 || (full && (c.value != 4 || embedded.isNotEmpty))) c,
    ];
    if (!types.any((c) => c.value == _type)) _type = types.first.value;
    final colors = AppColors.of(context);
    final valid = _name.text.trim().isNotEmpty &&
        _short.text.trim().isNotEmpty &&
        (_type != 3 || _url.text.trim().isNotEmpty) &&
        (_type != 4 || _service != null);
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: AppBar(title: Text(context.t('새 봇', 'New bot')), backgroundColor: colors.groupedBackground),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom), children: [
        SettingsGroup(label: context.t('종류', 'Type'), children: [
          for (final c in types)
            SettingTile(
              title: c.label(context),
              subtitle: c.detail(context),
              onTap: () => setState(() => _type = c.value),
              chevron: false,
              trailing: Icon(
                _type == c.value ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: _type == c.value ? Theme.of(context).colorScheme.primary : colors.textTertiary,
              ),
            ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          onChanged: (_) => setState(() {}),
          maxLength: 100,
          decoration: InputDecoration(labelText: context.t('이름', 'Name')),
        ),
        TextField(
          controller: _short,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: context.t('봇 이메일 앞부분', 'Bot email'),
            suffixText: '-bot@${data.realm['bot_domain'] ?? ''}',
          ),
        ),
        if (_type == 3) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.url,
            decoration: InputDecoration(labelText: context.t('호출할 URL', 'Endpoint URL')),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _interface,
            decoration: InputDecoration(labelText: context.t('형식', 'Outgoing webhook message format')),
            // Zulip's own format, or Slack's.
            items: [
              DropdownMenuItem(value: 1, child: Text(context.t('기본', 'Standard'))),
              const DropdownMenuItem(value: 2, child: Text('Slack')),
            ],
            onChanged: (v) => setState(() => _interface = v!),
          ),
        ],
        if (_type == 4) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _service,
            decoration: InputDecoration(labelText: context.t('봇', 'Bot')),
            items: [for (final e in embedded) DropdownMenuItem(value: e, child: Text(e))],
            onChanged: (v) => setState(() => _service = v),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: valid && !_saving ? _create : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(context.t('만들기', 'Create bot')),
        ),
      ]),
    );
  }
}

/// One bot: its name, owner, defaults, API key, and whether it's active.
class BotPage extends StatelessWidget {
  const BotPage({super.key, required this.botId});

  final int botId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('봇', 'Bot'),
      builder: (context, data) {
        final user = data.users[botId];
        final owned = data.bots.where((b) => b['user_id'] == botId).firstOrNull;
        final bot = {...?user, ...?owned};
        if (bot.isEmpty) return const [];
        final ownerId = (bot['bot_owner_id'] ?? bot['owner_id']) as int?;
        final mine = ownerId == data.selfUserId;
        final editable = mine || data.isAdmin;
        final active = bot['is_active'] != false;
        final type = bot['bot_type'] as int?;
        final services = (owned?['services'] as List?) ?? const [];
        final service = services.isEmpty ? null : services.first as Map;
        Future<void> patch(Map<String, Object?> params) =>
            runSave(context, () => store.api.patch('bots/$botId', params));
        return [
          const SizedBox(height: 12),
          Center(
            child: GestureDetector(
              onTap: editable ? () => uploadPickedImage(context, 'bots/$botId', method: 'PATCH') : null,
              child: avatarOf(bot, size: 80),
            ),
          ),
          const SizedBox(height: 8),
          Center(child: Text((bot['email'] as String?) ?? '', style: Theme.of(context).textTheme.bodySmall)),
          SettingsGroup(children: [
            SettingTile(
              title: context.t('이름', 'Name'),
              value: bot['full_name'] as String?,
              enabled: editable,
              onTap: editable
                  ? () async {
                      final v = await promptValue(context, title: context.t('이름', 'Name'), initial: (bot['full_name'] as String?) ?? '', maxLength: 100);
                      if (v != null && v.trim().isNotEmpty && context.mounted) await patch({'full_name': v.trim()});
                    }
                  : null,
            ),
            SettingTile(title: context.t('종류', 'Type'), value: botTypeName(context, type)),
            SettingTile(
              title: context.t('소유자', 'Owner'),
              value: ownerId == null ? '' : data.nameOf(ownerId),
              enabled: editable,
              onTap: editable
                  ? () async {
                      final picked = await pickUsers(context, title: context.t('새 소유자', 'New owner'), single: true);
                      if (picked != null && picked.isNotEmpty && context.mounted) await patch({'bot_owner_id': picked.first});
                    }
                  : null,
            ),
            if (data.isAdmin)
              SettingTile(
                title: context.t('역할', 'Role'),
                value: roleName(context, (bot['role'] as int?) ?? Role.member),
                onTap: () async {
                  final picked = await pickChoice<int>(context, title: context.t('역할', 'Role'), current: bot['role'], choices: _roles(data));
                  if (picked != null && context.mounted) await patch({'role': picked.value});
                },
              ),
          ]),
          if (type == 3 && service != null)
            SettingsGroup(label: context.t('발신 웹훅', 'Outgoing webhook'), children: [
              SettingTile(
                title: context.t('호출할 URL', 'Endpoint URL'),
                subtitle: service['base_url'] as String?,
                onTap: editable
                    ? () async {
                        final v = await promptValue(context, title: context.t('호출할 URL', 'Endpoint URL'), initial: (service['base_url'] as String?) ?? '');
                        if (v != null && v.trim().isNotEmpty && context.mounted) {
                          await patch({'service_payload_url': SettingsData.json(v.trim()), 'service_interface': service['interface'] ?? 1});
                        }
                      }
                    : null,
              ),
            ]),
          if (type == 1 && owned != null)
            SettingsGroup(label: context.t('기본값', 'Defaults'), children: [
              SettingTile(
                title: context.t('기본 보낼 채널', 'Default channel for messages'),
                value: (owned['default_sending_stream'] as String?) ?? context.t('없음', 'None'),
                onTap: editable ? () => _pickStream(context, 'default_sending_stream', patch) : null,
              ),
              SettingTile(
                title: context.t('기본 이벤트 채널', 'Default channel for events'),
                value: (owned['default_events_register_stream'] as String?) ?? context.t('없음', 'None'),
                onTap: editable ? () => _pickStream(context, 'default_events_register_stream', patch) : null,
              ),
              SettingTile(
                title: context.t('모든 공개 채널 이벤트 받기', 'Receive events from all public channels'),
                trailing: Switch.adaptive(
                  value: owned['default_all_public_streams'] == true,
                  onChanged: editable ? (v) => patch({'default_all_public_streams': v}) : null,
                ),
              ),
            ]),
          if (mine || data.isAdmin)
            SettingsGroup(label: context.t('API 키', 'API key'), children: [
              SettingTile(
                title: context.t('API 키 복사', 'Copy API key'),
                onTap: () => _copyKey(context, bot, zuliprc: false),
              ),
              SettingTile(
                title: context.t('API 설정 파일 복사', 'Copy API config file'),
                onTap: () => _copyKey(context, bot, zuliprc: true),
              ),
              SettingTile(
                title: context.t('새 API 키 만들기', 'Generate a new API key'),
                destructive: true,
                onTap: () async {
                  if (!await confirmDanger(context, context.t('새 API 키를 만드시겠습니까?', 'Generate a new API key?'),
                      context.t('지금 키는 바로 쓸 수 없게 됩니다.', 'The current key stops working.'), context.t('만들기', 'Generate'))) {
                    return;
                  }
                  if (context.mounted) await runSave(context, () => store.api.post('bots/$botId/api_key/regenerate', const {}));
                },
              ),
            ]),
          if (editable)
            SettingsGroup(children: [
              if (active)
                SettingTile(
                  title: context.t('봇 비활성화', 'Deactivate bot'),
                  destructive: true,
                  onTap: () async {
                    if (!await confirmDanger(context, context.t('봇을 비활성화하시겠습니까?', 'Deactivate this bot?'),
                        context.t('언제든 다시 활성화할 수 있습니다.', 'You can reactivate it later.'), context.t('비활성화', 'Deactivate'))) {
                      return;
                    }
                    if (context.mounted) await runSave(context, () => store.api.delete('bots/$botId', const {}));
                  },
                )
              else
                SettingTile(
                  title: context.t('봇 다시 활성화', 'Reactivate bot'),
                  onTap: () => runSave(context, () => store.api.post('users/$botId/reactivate', const {})),
                ),
            ]),
        ];
      },
    );
  }

  static List<Choice<int>> _roles(SettingsData data) => [
        if (data.isOwner) const Choice(Role.owner, '소유자', 'Owner'),
        const Choice(Role.admin, '관리자', 'Administrator'),
        const Choice(Role.moderator, '운영자', 'Moderator'),
        const Choice(Role.member, '멤버', 'Member'),
        const Choice(Role.guest, '게스트', 'Guest'),
      ];

  Future<void> _pickStream(BuildContext context, String key, Future<void> Function(Map<String, Object?>) patch) async {
    final channels = await loadChannels(context);
    if (!context.mounted) return;
    final picked = await pickChoice<String>(context, title: context.t('채널', 'Channel'), current: null, choices: [
      const Choice('', '없음', 'None'),
      for (final c in channels) Choice(c.name, '#${c.name}', '#${c.name}'),
    ]);
    if (picked != null && context.mounted) await patch({key: picked.value.isEmpty ? null : picked.value});
  }

  Future<void> _copyKey(BuildContext context, Map<String, dynamic> bot, {required bool zuliprc}) async {
    final store = StoreScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.t('복사했습니다', 'Copied');
    await runSave(context, () async {
      final json = await store.api.get('bots/$botId/api_key');
      final key = json['api_key'] as String;
      await Clipboard.setData(ClipboardData(
          text: zuliprc ? '[api]\nemail=${bot['email']}\nkey=$key\nsite=${store.account.realmUrl}\n' : key));
      messenger.showSnackBar(SnackBar(content: Text(copied)));
    });
  }
}

// Alert words.

class AlertWordsPage extends StatelessWidget {
  const AlertWordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    return SettingsPage(
      title: context.t('알림 단어', 'Alert words'),
      builder: (context, data) => [
        NoticeBanner(
          context.t('이 단어가 들어간 메시지는 멘션처럼 알려 드립니다. 대소문자는 구분하지 않습니다.',
              'Messages containing these words notify you like mentions. Case doesn\'t matter.'),
          icon: Icons.info_outline_rounded,
        ),
        SettingsGroup(children: [
          if (data.alertWords.isEmpty) EmptyNote(context.t('알림 단어가 없습니다', 'No alert words')),
          for (final w in [...data.alertWords]..sort())
            ItemTile(
              title: w,
              onDelete: () => runSave(context, () => api.delete('users/me/alert_words', {'alert_words': [w]})),
            ),
        ]),
        AddButton(context.t('알림 단어 추가', 'Add alert word'), onPressed: () async {
          final v = await promptValue(context, title: context.t('알림 단어', 'Alert word'), maxLength: 100);
          if (v == null || v.trim().isEmpty || !context.mounted) return;
          await runSave(context, () => api.post('users/me/alert_words', {'alert_words': [v.trim()]}));
        }),
      ],
    );
  }
}

// Uploaded files.

class UploadedFilesPage extends StatefulWidget {
  const UploadedFilesPage({super.key});

  @override
  State<UploadedFilesPage> createState() => _UploadedFilesPageState();
}

class _UploadedFilesPageState extends State<UploadedFilesPage> {
  Future<Map<String, dynamic>>? _files;
  int _version = -1;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('업로드한 파일', 'Uploaded files'),
      builder: (context, data) {
        if (_version != data.attachmentsVersion) {
          _version = data.attachmentsVersion;
          _files = store.api.get('attachments');
        }
        return [
          FutureBuilder(
            future: _files,
            builder: (context, snapshot) {
              if (snapshot.hasError) return EmptyNote(context.t('불러오지 못했습니다', 'Couldn\'t load'));
              final json = snapshot.data;
              if (json == null) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
              final q = _query.toLowerCase();
              final files = [
                for (final f in (json['attachments'] as List).cast<Map<String, dynamic>>())
                  if ((f['name'] as String).toLowerCase().contains(q)) f,
              ]..sort((a, b) => (b['create_time'] as num).compareTo(a['create_time'] as num));
              final used = json['upload_space_used'] as num?;
              final quota = data.realm['upload_quota_mib'] as num?;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (used != null)
                  NoticeBanner(
                    quota == null
                        ? context.t('사용 중: ${formatBytes(used)}', 'Using ${formatBytes(used)}')
                        : context.t('조직 전체 ${quota}MB 중 ${formatBytes(used)} 사용', 'Using ${formatBytes(used)} of the organization\'s ${quota}MB'),
                    icon: Icons.cloud_outlined,
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.t('파일 이름으로 찾기', 'Search by file name')),
                  ),
                ),
                SettingsGroup(children: [
                  if (files.isEmpty) EmptyNote(context.t('업로드한 파일이 없습니다', 'No uploaded files')),
                  for (final f in files)
                    ItemTile(
                      leading: Icon(Icons.insert_drive_file_outlined, color: AppColors.of(context).textSecondary),
                      title: f['name'] as String,
                      subtitle: [
                        formatDate(context, (f['create_time'] as num) ~/ 1000),
                        formatBytes(f['size'] as num),
                        context.t('메시지 ${(f['messages'] as List).length}개', '${(f['messages'] as List).length} message(s)'),
                      ].join(' · '),
                      onTap: () => launchUrl(store.resolveUrl('/user_uploads/${f['path_id']}'), mode: LaunchMode.externalApplication),
                      onDelete: () async {
                        if (!await confirmDanger(context, context.t('파일을 지우시겠습니까?', 'Delete this file?'),
                            context.t('이 파일을 링크한 메시지에서도 볼 수 없게 됩니다.', 'Messages linking to it will no longer show it.'),
                            context.t('삭제', 'Delete'))) {
                          return;
                        }
                        if (!context.mounted) return;
                        final ok = await runSave(context, () => store.api.delete('attachments/${f['id']}', const {}));
                        if (ok) setState(() => _version = -1);
                      },
                    ),
                ]),
              ]);
            },
          ),
        ];
      },
    );
  }
}

// Topics.

const topicPolicies = [
  Choice(3, '팔로우', 'Followed'),
  Choice(2, '뮤트 해제', 'Unmuted'),
  Choice(1, '뮤트', 'Muted'),
  Choice(0, '채널 기본값', 'Default for channel'),
];

class TopicsPage extends StatefulWidget {
  const TopicsPage({super.key});

  @override
  State<TopicsPage> createState() => _TopicsPageState();
}

class _TopicsPageState extends State<TopicsPage> {
  int? _filter;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('주제', 'Topics'),
      builder: (context, data) {
        final topics = [
          for (final t in data.userTopics)
            if (_filter == null || t['visibility_policy'] == _filter) t,
        ]..sort((a, b) => ((b['last_updated'] as int?) ?? 0).compareTo((a['last_updated'] as int?) ?? 0));
        return [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, children: [
              ChoiceChip(label: Text(context.t('전체', 'All')), selected: _filter == null, onSelected: (_) => setState(() => _filter = null)),
              for (final c in topicPolicies.take(3))
                ChoiceChip(label: Text(c.label(context)), selected: _filter == c.value, onSelected: (_) => setState(() => _filter = c.value)),
            ]),
          ),
          SettingsGroup(children: [
            if (topics.isEmpty) EmptyNote(context.t('따로 설정한 주제가 없습니다', 'No topics configured')),
            for (final t in topics)
              SettingTile(
                title: (t['topic_name'] as String).isEmpty ? context.t('주제 없음', 'general chat') : t['topic_name'] as String,
                subtitle: '#${store.subscriptions[t['stream_id']]?.name ?? t['stream_id']}',
                value: topicPolicies.where((c) => c.value == t['visibility_policy']).firstOrNull?.label(context),
                onTap: () async {
                  final picked = await pickChoice<int>(context,
                      title: t['topic_name'] as String, current: t['visibility_policy'], choices: topicPolicies);
                  if (picked == null || !context.mounted) return;
                  await runSave(
                      context,
                      () => store.api.post('user_topics', {
                            'stream_id': t['stream_id'],
                            'topic': t['topic_name'],
                            'visibility_policy': picked.value,
                          }));
                },
              ),
          ]),
        ];
      },
    );
  }
}

// Muted users.

class MutedUsersPage extends StatelessWidget {
  const MutedUsersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    return SettingsPage(
      title: context.t('뮤트한 사용자', 'Muted users'),
      builder: (context, data) => [
        NoticeBanner(
          context.t('뮤트한 사람의 메시지는 가려지고 알림도 오지 않습니다.', 'Messages from muted users are hidden and don\'t notify you.'),
          icon: Icons.info_outline_rounded,
        ),
        SettingsGroup(children: [
          if (data.mutedUsers.isEmpty) EmptyNote(context.t('뮤트한 사용자가 없습니다', 'No muted users')),
          for (final m in data.mutedUsers)
            ItemTile(
              leading: avatarOf(data.users[m['id']]),
              title: data.nameOf(m['id'] as int),
              subtitle: m['timestamp'] is int ? formatDate(context, m['timestamp'] as int) : null,
              trailing: TextButton(
                onPressed: () => runSave(context, () => api.delete('users/me/muted_users/${m['id']}', const {})),
                child: Text(context.t('뮤트 해제', 'Unmute')),
              ),
            ),
        ]),
        AddButton(context.t('사용자 뮤트', 'Mute a user'), onPressed: () async {
          final picked = await pickUsers(context, title: context.t('뮤트할 사람', 'Mute'), single: true);
          if (picked == null || picked.isEmpty || !context.mounted) return;
          await runSave(context, () => api.post('users/me/muted_users/${picked.first}', const {}));
        }),
      ],
    );
  }
}

/// Shows a snack bar after an action that took effect.
void done(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

/// For lists of things fetched from the server on demand: invitations,
/// exports.
class Fetched<T> extends StatelessWidget {
  const Fetched({super.key, required this.future, required this.builder});

  final Future<T>? future;
  final Widget Function(BuildContext context, T value) builder;

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return EmptyNote(context.t('불러오지 못했습니다: ${snapshot.error}', 'Couldn\'t load: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
          }
          return builder(context, snapshot.data as T);
        },
      );
}
