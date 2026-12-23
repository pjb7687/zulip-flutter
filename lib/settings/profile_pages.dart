import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../store/session.dart';
import '../store/store.dart';
import '../ui/adaptive.dart';
import '../ui/common.dart';
import '../ui/emoji_picker.dart';
import '../ui/network_image.dart';
import '../ui/theme.dart';
import 'settings_data.dart';
import 'widgets.dart';

/// Uploads a picked image to [route]: our avatar, a bot's, the
/// organization's icon or logo.
Future<bool> uploadPickedImage(BuildContext context, String route,
    {Map<String, String> fields = const {}, String method = 'POST'}) async {
  final store = StoreScope.of(context);
  final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1024, maxHeight: 1024);
  if (file == null || !context.mounted) return false;
  return runSave(context, () async {
    await store.api.postFile(route, file.openRead(), await file.length(), file.name, fields: fields, method: method);
  });
}

// Profile.

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('프로필', 'Profile'),
      builder: (context, data) {
        final me = data.users[data.selfUserId] ?? const <String, dynamic>{};
        // As in Zulip's web app: administrators may always; others unless
        // the organization or the server turned it off.
        final canName = data.isAdmin ||
            (data.realm['name_changes_disabled'] != true && data.server['server_name_changes_disabled'] != true);
        final canAvatar = data.isAdmin ||
            (data.realm['avatar_changes_disabled'] != true && data.server['server_avatar_changes_disabled'] != true);
        final status = data.statuses[data.selfUserId] ?? const <String, dynamic>{};
        final fields = [...data.profileFields]
          ..sort((a, b) => ((a['order'] as int?) ?? 0).compareTo((b['order'] as int?) ?? 0));
        return [
          const SizedBox(height: 12),
          Center(
            child: Column(children: [
              GestureDetector(
                onTap: canAvatar ? () => _changeAvatar(context, me) : null,
                child: Stack(clipBehavior: Clip.none, children: [
                  avatarOf(me, size: 96),
                  if (canAvatar)
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.of(context).groupedBackground, width: 3),
                        ),
                        child: const Icon(Icons.photo_camera_rounded, size: 16, color: Colors.white),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              Text((me['full_name'] as String?) ?? '', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(roleName(context, data.role), style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          SettingsGroup(label: context.t('기본 정보', 'Basics'), children: [
            SettingTile(
              title: context.t('이름', 'Name'),
              value: (me['full_name'] as String?) ?? '',
              enabled: canName,
              onTap: () async {
                if (!canName) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(context.t('이 조직에서는 이름을 바꿀 수 없습니다', 'This organization doesn\'t allow changing names'))));
                  return;
                }
                final v = await promptValue(context,
                    title: context.t('이름', 'Name'), initial: (me['full_name'] as String?) ?? '', maxLength: 100);
                if (v == null || v.trim().isEmpty || v.trim() == me['full_name'] || !context.mounted) return;
                await runSave(context, () => store.api.patch('settings', {'full_name': v.trim()}));
              },
            ),
            SettingTile(
              title: context.t('이메일', 'Email'),
              value: (me['delivery_email'] ?? me['email'] ?? store.account.email) as String,
            ),
            if (me['date_joined'] case final String joined)
              SettingTile(
                title: context.t('가입일', 'Joined'),
                value: DateTime.tryParse(joined) == null
                    ? joined
                    : formatDate(context, DateTime.parse(joined).millisecondsSinceEpoch ~/ 1000),
              ),
          ]),
          SettingsGroup(label: context.t('상태', 'Status'), children: [
            SettingTile(
              title: (status['status_text'] as String?)?.isNotEmpty == true
                  ? status['status_text'] as String
                  : context.t('상태 메시지 설정', 'Set a status'),
              leading: StatusEmoji(status),
              subtitle: (status['status_text'] as String?)?.isNotEmpty == true
                  ? context.t('눌러서 바꾸기', 'Tap to change')
                  : null,
              onTap: () => editStatus(context),
            ),
          ]),
          if (fields.isNotEmpty)
            SettingsGroup(
              label: context.t('추가 정보', 'More about you'),
              children: [for (final f in fields) ProfileFieldTile(field: f, userId: data.selfUserId)],
            ),
        ];
      },
    );
  }

  Future<void> _changeAvatar(BuildContext context, Map<String, dynamic> me) async {
    final store = StoreScope.of(context);
    final custom = me['avatar_url'] != null && !(me['avatar_url'] as String).contains('gravatar');
    await showActionSheet(context, actions: [
      SheetAction(
        icon: Icons.photo_library_outlined,
        label: context.t('사진 고르기', 'Choose a photo'),
        onTap: () => uploadPickedImage(context, 'users/me/avatar'),
      ),
      if (custom)
        SheetAction(
          icon: Icons.delete_outline_rounded,
          label: context.t('사진 지우기', 'Remove photo'),
          destructive: true,
          onTap: () => runSave(context, () => store.api.delete('users/me/avatar', const {})),
        ),
    ]);
  }
}

/// Opens the sheet for our status and saves what is picked.
Future<void> editStatus(BuildContext context) async {
  final store = StoreScope.of(context);
  final status = store.settings.statuses[store.selfUserId] ?? const <String, dynamic>{};
  final result = await showSheet<Map<String, Object?>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _StatusSheet(initial: status),
  );
  if (result == null || !context.mounted) return;
  await runSave(context, () => store.api.post('users/me/status', result));
}

/// A status emoji: a Unicode one or the organization's custom one, or a
/// placeholder icon when there is none.
class StatusEmoji extends StatelessWidget {
  const StatusEmoji(this.status, {super.key, this.size = 22, this.placeholder = true});

  final Map<String, dynamic> status;
  final double size;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final code = status['emoji_code'] as String?;
    final type = status['reaction_type'] as String?;
    Widget child;
    if (code == null) {
      if (!placeholder) return const SizedBox.shrink();
      child = Icon(Icons.emoji_emotions_outlined, color: AppColors.of(context).textTertiary);
    } else if (type == 'unicode_emoji' || type == null) {
      child = Text(emojiCharacters(code) ?? ':${status['emoji_name']}:', style: TextStyle(fontSize: size, height: 1.1));
    } else {
      final store = StoreScope.of(context);
      final url = store.realmEmoji[code];
      child = url == null
          ? Text(':${status['emoji_name']}:')
          : networkImage(store.resolveUrl(url).toString(), headers: store.api.authHeaders, width: size + 2, height: size + 2);
    }
    return SizedBox(width: size + 10, height: size + 10, child: Center(child: child));
  }
}

class _StatusSheet extends StatefulWidget {
  const _StatusSheet({required this.initial});

  final Map<String, dynamic> initial;

  @override
  State<_StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends State<_StatusSheet> {
  late final _text = TextEditingController(text: (widget.initial['status_text'] as String?) ?? '');
  late Map<String, dynamic> _emoji = {
    for (final k in ['emoji_name', 'emoji_code', 'reaction_type'])
      if (widget.initial[k] != null) k: widget.initial[k],
  };

  static const _presets = [
    ('📅', '1f4c5', 'calendar', '회의 중', 'In a meeting'),
    ('🚌', '1f68c', 'bus', '이동 중', 'Commuting'),
    ('🤒', '1f912', 'sick', '병가', 'Out sick'),
    ('🌴', '1f334', 'palm_tree', '휴가 중', 'Vacationing'),
    ('🏠', '1f3e0', 'house', '재택 근무', 'Working remotely'),
    ('🧪', '1f9ea', 'test_tube', '실험 중', 'In the lab'),
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done(Map<String, Object?> result) => Navigator.pop(context, result);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(context.t('상태 메시지', 'Status'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            TextField(
              controller: _text,
              maxLength: 60,
              autofocus: true,
              decoration: InputDecoration(
                hintText: context.t('상태 메시지 입력', 'What\'s your status?'),
                prefixIcon: IconButton(
                  icon: StatusEmoji(_emoji),
                  onPressed: () async {
                    final e = await showEmojiPicker(context);
                    if (e != null) {
                      setState(() => _emoji = {'emoji_name': e.name, 'emoji_code': e.code, 'reaction_type': e.reactionType});
                    }
                  },
                ),
              ),
            ),
            for (final p in _presets)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Text(p.$1, style: const TextStyle(fontSize: 22)),
                title: Text(context.t(p.$4, p.$5)),
                onTap: () => setState(() {
                  _text.text = context.t(p.$4, p.$5);
                  _emoji = {'emoji_name': p.$3, 'emoji_code': p.$2, 'reaction_type': 'unicode_emoji'};
                }),
              ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _done({'status_text': '', 'emoji_name': '', 'emoji_code': '', 'reaction_type': 'unicode_emoji'}),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: colors.textSecondary),
                  child: Text(context.t('지우기', 'Clear')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => _done({
                    'status_text': _text.text.trim(),
                    'emoji_name': _emoji['emoji_name'] ?? '',
                    'emoji_code': _emoji['emoji_code'] ?? '',
                    'reaction_type': _emoji['reaction_type'] ?? 'unicode_emoji',
                  }),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(context.t('저장', 'Save')),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Custom profile field types, as Zulip numbers them.
abstract final class FieldType {
  static const shortText = 1;
  static const longText = 2;
  static const select = 3;
  static const date = 4;
  static const link = 5;
  static const user = 6;
  static const external = 7;
  static const pronouns = 8;
}

/// What [userId] has in a custom profile field, as stored.
String profileFieldValue(SettingsData data, Map<String, dynamic> field, int userId) {
  final raw = (data.users[userId]?['profile_data'] as Map?)?['${field['id']}'];
  return (raw is Map ? raw['value'] : null)?.toString() ?? '';
}

/// What [userId] has in a custom profile field, for people to read: the
/// option's text, or the names of the people it lists.
String profileFieldText(SettingsData data, Map<String, dynamic> field, int userId) {
  final value = profileFieldValue(data, field, userId);
  if (value.isEmpty) return value;
  try {
    switch (field['type']) {
      case FieldType.select:
        final raw = field['field_data'];
        final options = raw is String && raw.isNotEmpty ? jsonDecode(raw) as Map<String, dynamic> : const {};
        return (options[value] as Map?)?['text'] as String? ?? value;
      case FieldType.user:
        return (jsonDecode(value) as List).map((u) => data.nameOf(u as int)).join(', ');
    }
  } on FormatException {
    // As it is.
  }
  return value;
}

/// One custom profile field's value for a user, editable by them if the
/// field allows it, or by an administrator.
class ProfileFieldTile extends StatelessWidget {
  const ProfileFieldTile({super.key, required this.field, required this.userId});

  final Map<String, dynamic> field;
  final int userId;

  Map<String, dynamic> _options() {
    try {
      final raw = field['field_data'];
      return raw is String && raw.isNotEmpty ? jsonDecode(raw) as Map<String, dynamic> : const {};
    } on FormatException {
      return const {};
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final type = field['type'] as int;
    final id = field['id'] as int;
    final value = profileFieldValue(data, field, userId);
    final self = userId == data.selfUserId;
    final editable = data.isAdmin || (self && field['editable_by_user'] != false);
    final shown = profileFieldText(data, field, userId);
    final required = field['required'] == true;
    return SettingTile(
      title: (field['name'] as String) + (required ? ' *' : ''),
      subtitle: type == FieldType.longText ? (shown.isEmpty ? field['hint'] as String? : shown) : (field['hint'] as String?),
      value: type == FieldType.longText ? null : (shown.isEmpty ? context.t('없음', 'None') : shown),
      enabled: editable,
      onTap: editable ? () => _edit(context, data, type, id, value) : null,
    );
  }

  Future<void> _edit(BuildContext context, SettingsData data, int type, int id, String current) async {
    final api = StoreScope.of(context).api;
    final name = field['name'] as String;
    Object? next;
    switch (type) {
      case FieldType.select:
        final options = _options().entries.toList()
          ..sort((a, b) => int.parse('${(a.value as Map)['order']}').compareTo(int.parse('${(b.value as Map)['order']}')));
        final picked = await pickChoice<String>(context, title: name, current: current, choices: [
          const Choice('', '선택 안 함', 'None'),
          for (final o in options) Choice(o.key, (o.value as Map)['text'] as String, (o.value as Map)['text'] as String),
        ]);
        if (picked == null) return;
        next = picked.value;
      case FieldType.date:
        final initial = DateTime.tryParse(current) ?? DateTime.now();
        final d = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(1900), lastDate: DateTime(2100));
        if (d == null) return;
        next = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      case FieldType.user:
        List<int> ids;
        try {
          ids = current.isEmpty ? [] : (jsonDecode(current) as List).cast<int>();
        } on FormatException {
          ids = [];
        }
        if (!context.mounted) return;
        final picked = await pickUsers(context, title: name, initial: ids.toSet());
        if (picked == null) return;
        next = picked.toList();
      default:
        final v = await promptValue(context,
            title: name,
            initial: current,
            multiline: type == FieldType.longText,
            maxLength: type == FieldType.longText ? 500 : 50,
            keyboardType: type == FieldType.link ? TextInputType.url : null,
            message: field['hint'] as String?);
        if (v == null) return;
        next = v.trim();
    }
    if (!context.mounted) return;
    final empty = next == '' || (next is List && next.isEmpty);
    final self = userId == data.selfUserId;
    await runSave(context, () async {
      if (self) {
        if (empty) {
          await api.delete('users/me/profile_data', {'data': [id]});
        } else {
          await api.patch('users/me/profile_data', {
            'data': [
              {'id': id, 'value': next},
            ],
          });
        }
      } else {
        await api.patch('users/$userId', {
          'profile_data': [
            {'id': id, 'value': empty ? null : next},
          ],
        });
      }
    });
  }
}

/// Picks people from the organization; null if cancelled.
Future<Set<int>?> pickUsers(BuildContext context, {required String title, Set<int> initial = const {}, bool single = false}) =>
    Navigator.of(context).push<Set<int>>(MaterialPageRoute(
      builder: (_) => _UserPickerPage(title: title, initial: initial, single: single),
    ));

class _UserPickerPage extends StatefulWidget {
  const _UserPickerPage({required this.title, required this.initial, required this.single});

  final String title;
  final Set<int> initial;
  final bool single;

  @override
  State<_UserPickerPage> createState() => _UserPickerPageState();
}

class _UserPickerPageState extends State<_UserPickerPage> {
  late final Set<int> _picked = {...widget.initial};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final colors = AppColors.of(context);
    final q = _query.toLowerCase();
    final people = [
      for (final u in data.activeHumans)
        if ((u['full_name'] as String).toLowerCase().contains(q) || (emailOf(u) ?? '').toLowerCase().contains(q)) u,
    ];
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: colors.groupedBackground,
        actions: [
          if (!widget.single)
            TextButton(onPressed: () => Navigator.pop(context, _picked), child: Text(context.t('완료', 'Done'))),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.t('이름으로 찾기', 'Search by name')),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
            itemCount: people.length,
            itemBuilder: (context, i) {
              final u = people[i];
              final id = u['user_id'] as int;
              return ListTile(
                leading: avatarOf(u),
                title: Text(u['full_name'] as String),
                subtitle: emailOf(u) == null ? null : Text(emailOf(u)!),
                trailing: widget.single
                    ? null
                    : Checkbox(value: _picked.contains(id), onChanged: (_) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id))),
                onTap: widget.single
                    ? () => Navigator.pop(context, {id})
                    : () => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id)),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// Account and privacy.

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  static const visibility = [
    Choice(1, '관리자, 운영자, 멤버, 게스트', 'Admins, moderators, members and guests'),
    Choice(2, '관리자, 운영자, 멤버', 'Admins, moderators and members'),
    Choice(5, '관리자, 운영자', 'Admins and moderators'),
    Choice(3, '관리자만', 'Admins only'),
    Choice(4, '아무도 없음', 'Nobody'),
  ];

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    const u = SettingTarget.user;
    return SettingsPage(
      title: context.t('계정 및 개인정보', 'Account & privacy'),
      builder: (context, data) {
        final me = data.users[data.selfUserId] ?? const <String, dynamic>{};
        final canEmail = data.realm['email_changes_disabled'] != true || data.isAdmin;
        return [
          SettingsGroup(label: context.t('계정', 'Account'), children: [
            SettingTile(
              title: context.t('이메일', 'Email'),
              value: (me['delivery_email'] ?? store.account.email) as String,
              enabled: canEmail,
              onTap: () async {
                if (!canEmail) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(context.t('이 조직에서는 이메일을 바꿀 수 없습니다', 'This organization doesn\'t allow changing email'))));
                  return;
                }
                final v = await promptValue(context,
                    title: context.t('이메일 바꾸기', 'Change email'),
                    initial: (me['delivery_email'] ?? '') as String,
                    keyboardType: TextInputType.emailAddress,
                    message: context.t('새 주소로 확인 메일을 보냅니다. 메일의 링크를 누르면 바뀝니다.',
                        'We\'ll send a confirmation link to the new address.'));
                if (v == null || v.trim().isEmpty || !context.mounted) return;
                final ok = await runSave(context, () => store.api.patch('settings', {'email': v.trim()}));
                if (ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.t('확인 메일을 보냈습니다', 'Check your email to confirm'))));
                }
              },
            ),
            if (data.realm['password_auth_enabled'] == true)
              SettingTile(title: context.t('비밀번호 바꾸기', 'Change password'), onTap: () => _changePassword(context)),
            SettingTile(
              title: context.t('API 키', 'API key'),
              subtitle: context.t('봇과 도구가 내 계정으로 접속할 때 씁니다', 'For tools that use your account'),
              onTap: () => _apiKey(context),
            ),
          ]),
          SettingsGroup(label: context.t('개인정보', 'Privacy'), children: [
            BoolSetting(u, 'send_private_typing_notifications', context.t('DM 입력 중 표시 보내기', 'Let recipients see when I\'m typing direct messages')),
            BoolSetting(u, 'send_stream_typing_notifications', context.t('채널 입력 중 표시 보내기', 'Let recipients see when I\'m typing channel messages')),
            if (data.realm['enable_read_receipts'] == true)
              BoolSetting(u, 'send_read_receipts', context.t('읽음 확인 허용', 'Allow others to view read receipts')),
            BoolSetting(u, 'presence_enabled', context.t('접속 상태 표시', 'Display my availability to others'),
                subtitle: context.t('끄면 다른 사람에게 오프라인으로 보입니다', 'Off means you appear offline')),
            ChoiceSetting(u, 'email_address_visibility', context.t('내 이메일을 볼 수 있는 사람', 'Who can see my email address'), visibility),
            BoolSetting(u, 'allow_private_data_export', context.t('조직 데이터 내보내기에 내 비공개 데이터 포함 허용', 'Let administrators export my private data')),
          ]),
          SettingsGroup(children: [
            SettingTile(
              title: context.t('계정 비활성화', 'Deactivate account'),
              destructive: true,
              onTap: () => _deactivate(context),
            ),
          ]),
        ];
      },
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final api = StoreScope.of(context).api;
    final old = await promptValue(context, title: context.t('현재 비밀번호', 'Current password'), obscure: true);
    if (old == null || old.isEmpty || !context.mounted) return;
    final next = await promptValue(context, title: context.t('새 비밀번호', 'New password'), obscure: true);
    if (next == null || next.isEmpty || !context.mounted) return;
    final ok = await runSave(context, () => api.patch('settings', {'old_password': old, 'new_password': next}));
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('비밀번호를 바꿨습니다', 'Password changed'))));
    }
  }

  Future<void> _apiKey(BuildContext context) async {
    final store = StoreScope.of(context);
    final session = SessionScope.of(context);
    await showActionSheet(context, actions: [
      SheetAction(
        icon: Icons.copy_rounded,
        label: context.t('API 키 복사', 'Copy API key'),
        onTap: () {
          Clipboard.setData(ClipboardData(text: store.account.apiKey));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('복사했습니다', 'Copied'))));
        },
      ),
      SheetAction(
        icon: Icons.description_outlined,
        label: context.t('API 설정 파일 복사', 'Copy API config file'),
        onTap: () {
          Clipboard.setData(ClipboardData(
              text: '[api]\nemail=${store.account.email}\nkey=${store.account.apiKey}\nsite=${store.account.realmUrl}\n'));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('복사했습니다', 'Copied'))));
        },
      ),
      SheetAction(
        icon: Icons.autorenew_rounded,
        label: context.t('새 API 키 만들기', 'Generate a new API key'),
        subtitle: context.t('지금 키를 쓰는 도구는 모두 끊깁니다', 'Tools using the current key stop working'),
        destructive: true,
        onTap: () async {
          if (!await confirmDanger(context, context.t('새 API 키를 만드시겠습니까?', 'Generate a new API key?'),
              context.t('지금 키를 쓰는 도구는 모두 다시 설정해야 합니다.', 'Anything using the current key will need the new one.'),
              context.t('만들기', 'Generate'))) {
            return;
          }
          if (!context.mounted) return;
          await runSave(context, () async {
            final json = await store.api.post('users/me/api_key/regenerate', const {});
            final account = store.account;
            await session.logIn(account.copyWith(apiKey: json['api_key'] as String));
          });
        },
      ),
    ]);
  }

  Future<void> _deactivate(BuildContext context) async {
    final store = StoreScope.of(context);
    final session = SessionScope.of(context);
    if (!await confirmDanger(
        context,
        context.t('계정을 비활성화하시겠습니까?', 'Deactivate your account?'),
        context.t('바로 로그아웃되고, 관리자가 다시 활성화하기 전까지 로그인할 수 없습니다.',
            'You\'ll be logged out and can\'t log in again until an administrator reactivates you.'),
        context.t('비활성화', 'Deactivate'))) {
      return;
    }
    if (!context.mounted) return;
    final ok = await runSave(context, () => store.api.delete('users/me', const {}));
    if (ok) await session.logOut();
  }
}
