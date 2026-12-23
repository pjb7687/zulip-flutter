import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/models.dart';
import '../l10n/app_localizations.dart';
import '../store/store.dart';
import '../ui/adaptive.dart';
import '../ui/network_image.dart';
import '../ui/theme.dart';
import 'group_pages.dart';
import 'list_pages.dart';
import 'org_pages.dart';
import 'profile_pages.dart';
import 'settings_data.dart';
import 'widgets.dart';

// Allowed email domains.

class DomainsPage extends StatelessWidget {
  const DomainsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('허용된 도메인', 'Allowed domains'),
      notice: adminNotice(context, data, owner: true),
      builder: (context, data) => [
        SettingsGroup(
          footer: context.t('이 도메인의 이메일 주소로만 가입할 수 있습니다.', 'Only addresses at these domains can join.'),
          children: [
            if (data.domains.isEmpty) EmptyNote(context.t('도메인이 없습니다', 'No domains')),
            for (final d in data.domains)
              SettingTile(
                title: d['domain'] as String,
                subtitle: d['allow_subdomains'] == true ? context.t('하위 도메인 포함', 'Subdomains allowed') : null,
                trailing: data.isOwner
                    ? PopupMenuButton<String>(
                        onSelected: (v) => runSave(
                            context,
                            () => v == 'delete'
                                ? api.delete('realm/domains/${d['domain']}', const {})
                                : api.patch('realm/domains/${d['domain']}', {'allow_subdomains': d['allow_subdomains'] != true})),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'sub',
                            child: Text(d['allow_subdomains'] == true
                                ? context.t('하위 도메인 막기', 'Disallow subdomains')
                                : context.t('하위 도메인 허용', 'Allow subdomains')),
                          ),
                          PopupMenuItem(value: 'delete', child: Text(context.t('삭제', 'Delete'))),
                        ],
                      )
                    : null,
              ),
          ],
        ),
        if (data.isOwner)
          AddButton(context.t('도메인 추가', 'Add domain'), onPressed: () async {
            final v = await promptValue(context, title: context.t('도메인', 'Domain'), hint: 'pusan.ac.kr');
            if (v == null || v.trim().isEmpty || !context.mounted) return;
            await runSave(context, () => api.post('realm/domains', {'domain': v.trim(), 'allow_subdomains': false}));
          }),
      ],
    );
  }
}

// Custom emoji.

class CustomEmojiPage extends StatelessWidget {
  const CustomEmojiPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('커스텀 이모지', 'Custom emoji'),
      builder: (context, data) {
        final emoji = [
          for (final e in data.emoji.values)
            if (e is Map && e['deactivated'] != true) Map<String, dynamic>.from(e),
        ]..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
        final canAdd = data.can('can_add_custom_emoji_group');
        return [
          if (!canAdd)
            NoticeBanner(context.t('이모지를 추가할 권한이 없습니다.', 'You don\'t have permission to add custom emoji.')),
          SettingsGroup(children: [
            if (emoji.isEmpty) EmptyNote(context.t('커스텀 이모지가 없습니다', 'No custom emoji')),
            for (final e in emoji)
              ItemTile(
                leading: SizedBox(
                  width: 32,
                  height: 32,
                  child: networkImage(store.resolveUrl(e['source_url'] as String).toString(),
                      headers: store.headersFor(store.resolveUrl(e['source_url'] as String)), fit: BoxFit.contain),
                ),
                title: ':${e['name']}:',
                subtitle: e['author_id'] == null ? null : data.nameOf(e['author_id'] as int),
                onDelete: data.isAdmin || (e['author_id'] == data.selfUserId && canAdd)
                    ? () async {
                        if (!await confirmDanger(context, context.t('이모지를 지우시겠습니까?', 'Delete this emoji?'),
                            context.t('이미 쓴 메시지에서는 그대로 보입니다.', 'Messages already using it keep showing it.'), context.t('삭제', 'Delete'))) {
                          return;
                        }
                        if (context.mounted) await runSave(context, () => store.api.delete('realm/emoji/${e['name']}', const {}));
                      }
                    : null,
              ),
          ]),
          if (canAdd)
            AddButton(context.t('이모지 추가', 'Add emoji'), onPressed: () async {
              final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 256, maxHeight: 256);
              if (file == null || !context.mounted) return;
              final name = await promptValue(context,
                  title: context.t('이모지 이름', 'Emoji name'),
                  hint: 'party_parrot',
                  message: context.t('영문 소문자, 숫자, _ 만 쓸 수 있습니다', 'Lowercase letters, numbers and _ only'));
              if (name == null || name.trim().isEmpty || !context.mounted) return;
              await runSave(context, () async {
                await store.api.postFile('realm/emoji/${Uri.encodeComponent(name.trim())}', file.openRead(), await file.length(), file.name);
              });
            }),
        ];
      },
    );
  }
}

// Linkifiers.

class LinkifiersPage extends StatelessWidget {
  const LinkifiersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('자동 링크', 'Linkifiers'),
      notice: adminNotice(context, data),
      builder: (context, data) {
        final list = data.linkifiers;
        Future<void> reorder(int from, int to) {
          final ids = [for (final l in list) l['id'] as int];
          final id = ids.removeAt(from);
          ids.insert(to, id);
          return runSave(context, () => api.patch('realm/linkifiers', {'ordered_linkifier_ids': ids}));
        }

        return [
          NoticeBanner(
            context.t('메시지 속 패턴을 링크로 바꿉니다. 예: #123 → 이슈 123 링크', 'Turn patterns in messages into links, like #123 to issue 123.'),
            icon: Icons.info_outline_rounded,
          ),
          SettingsGroup(children: [
            if (list.isEmpty) EmptyNote(context.t('자동 링크가 없습니다', 'No linkifiers')),
            for (final (i, l) in list.indexed)
              SettingTile(
                title: l['pattern'] as String,
                subtitle: l['url_template'] as String,
                onTap: data.isAdmin ? () => _edit(context, l) : null,
                trailing: data.isAdmin
                    ? PopupMenuButton<String>(
                        onSelected: (v) async {
                          switch (v) {
                            case 'up':
                              await reorder(i, i - 1);
                            case 'down':
                              await reorder(i, i + 1);
                            case 'delete':
                              await runSave(context, () => api.delete('realm/filters/${l['id']}', const {}));
                          }
                        },
                        itemBuilder: (context) => [
                          if (i > 0) PopupMenuItem(value: 'up', child: Text(context.t('위로', 'Move up'))),
                          if (i < list.length - 1) PopupMenuItem(value: 'down', child: Text(context.t('아래로', 'Move down'))),
                          PopupMenuItem(value: 'delete', child: Text(context.t('삭제', 'Delete'))),
                        ],
                      )
                    : null,
              ),
          ]),
          if (data.isAdmin) AddButton(context.t('자동 링크 추가', 'Add linkifier'), onPressed: () => _edit(context, null)),
        ];
      },
    );
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic>? l) async {
    final api = StoreScope.of(context).api;
    final result = await showFormSheet(context, title: l == null ? context.t('자동 링크 추가', 'Add linkifier') : context.t('자동 링크 수정', 'Edit linkifier'), fields: [
      FormFieldSpec('pattern', context.t('패턴 (정규식)', 'Pattern'), initial: l?['pattern'] as String?, hint: r'#(?P<id>[0-9]+)', required: true),
      FormFieldSpec('url_template', context.t('URL 템플릿', 'URL template'), initial: l?['url_template'] as String?, hint: 'https://github.com/org/repo/issues/{id}', required: true),
      FormFieldSpec('example_input', context.t('예시 입력', 'Example input'), initial: l?['example_input'] as String?, hint: '#123'),
      FormFieldSpec('reverse_template', context.t('되돌릴 템플릿', 'Reverse template'), initial: l?['reverse_template'] as String?, hint: '#{id}'),
    ]);
    if (result == null || !context.mounted) return;
    final params = {for (final MapEntry(:key, :value) in result.entries) if (value.isNotEmpty || l != null) key: value};
    await runSave(context, () => l == null ? api.post('realm/filters', params) : api.patch('realm/filters/${l['id']}', params));
  }
}

/// A field in [showFormSheet].
class FormFieldSpec {
  const FormFieldSpec(this.key, this.label,
      {this.initial, this.hint, this.required = false, this.multiline = false, this.keyboardType});

  final String key;
  final String label;
  final String? initial;
  final String? hint;
  final bool required;
  final bool multiline;
  final TextInputType? keyboardType;
}

/// A sheet of text fields with a save button; the values by key, or null
/// if cancelled.
Future<Map<String, String>?> showFormSheet(BuildContext context,
    {required String title, required List<FormFieldSpec> fields, String? action}) {
  final controllers = {for (final f in fields) f.key: TextEditingController(text: f.initial ?? '')};
  return showSheet<Map<String, String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: StatefulBuilder(
          builder: (context, setState) {
            final valid = fields.every((f) => !f.required || controllers[f.key]!.text.trim().isNotEmpty);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                for (final f in fields)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextField(
                      controller: controllers[f.key],
                      onChanged: (_) => setState(() {}),
                      minLines: f.multiline ? 2 : 1,
                      maxLines: f.multiline ? 6 : 1,
                      keyboardType: f.keyboardType,
                      decoration: InputDecoration(labelText: f.label + (f.required ? ' *' : ''), hintText: f.hint),
                    ),
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: valid
                      ? () => Navigator.pop(context, {for (final e in controllers.entries) e.key: e.value.text.trim()})
                      : null,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: Text(action ?? context.t('저장', 'Save')),
                ),
              ]),
            );
          },
        ),
      ),
    ),
  ).whenComplete(() {
    for (final c in controllers.values) {
      c.dispose();
    }
  });
}

// Code playgrounds.

class PlaygroundsPage extends StatelessWidget {
  const PlaygroundsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('코드 실행 환경', 'Code playgrounds'),
      notice: adminNotice(context, data),
      builder: (context, data) => [
        NoticeBanner(
          context.t('코드 블록 옆에 외부 실행 환경으로 여는 버튼을 답니다.', 'Adds a button to open code blocks in an external playground.'),
          icon: Icons.info_outline_rounded,
        ),
        SettingsGroup(children: [
          if (data.playgrounds.isEmpty) EmptyNote(context.t('코드 실행 환경이 없습니다', 'No playgrounds')),
          for (final p in data.playgrounds)
            ItemTile(
              title: '${p['name']} (${p['pygments_language']})',
              subtitle: p['url_template'] as String?,
              onDelete: data.isAdmin ? () => runSave(context, () => api.delete('realm/playgrounds/${p['id']}', const {})) : null,
            ),
        ]),
        if (data.isAdmin)
          AddButton(context.t('코드 실행 환경 추가', 'Add playground'), onPressed: () async {
            final result = await showFormSheet(context, title: context.t('코드 실행 환경 추가', 'Add playground'), fields: [
              FormFieldSpec('pygments_language', context.t('언어', 'Language'), hint: 'Python', required: true),
              FormFieldSpec('name', context.t('이름', 'Name'), hint: 'Python playground', required: true),
              FormFieldSpec('url_template', context.t('URL 템플릿', 'URL template'), hint: 'https://example.com/?code={code}', required: true),
            ]);
            if (result == null || !context.mounted) return;
            await runSave(context, () => api.post('realm/playgrounds', result));
          }),
      ],
    );
  }
}

// Users.

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  int _tab = 0;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final canInvite = !data.isGuest && (data.can('can_invite_users_group') || data.can('create_multiuse_invite_group'));
    return SettingsPage(
      title: context.t('사용자', 'Users'),
      actions: [
        if (canInvite)
          IconButton(
            tooltip: context.t('초대하기', 'Invite users'),
            icon: const Icon(Icons.person_add_alt_rounded),
            onPressed: () => push(context, const InvitePage()),
          ),
      ],
      builder: (context, data) {
        final q = _query.toLowerCase();
        bool matches(Map<String, dynamic> u) =>
            (u['full_name'] as String).toLowerCase().contains(q) ||
            (emailOf(u) ?? '').toLowerCase().contains(q);
        final humans = [for (final u in data.users.values) if (u['is_bot'] != true && matches(u)) u]
          ..sort((a, b) => (a['full_name'] as String).compareTo(b['full_name'] as String));
        final shown = [for (final u in humans) if ((u['is_active'] != false) == (_tab == 0)) u];
        return [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(context.t('활성', 'Active'))),
                ButtonSegment(value: 1, label: Text(context.t('비활성', 'Deactivated'))),
                if (data.isAdmin || canInvite) ButtonSegment(value: 2, label: Text(context.t('초대', 'Invitations'))),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          if (_tab == 2)
            const _InvitesList()
          else ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: context.t('이름이나 이메일로 찾기', 'Search by name or email')),
              ),
            ),
            SettingsGroup(
              footer: context.t('${shown.length}명', '${shown.length} users'),
              children: [
                if (shown.isEmpty) EmptyNote(context.t('사용자가 없습니다', 'No users')),
                for (final u in shown)
                  SettingTile(
                    leading: avatarOf(u),
                    title: u['full_name'] as String,
                    subtitle: emailOf(u),
                    value: roleName(context, (u['role'] as int?) ?? Role.member),
                    onTap: () => showPageDialog(context, UserAdminPage(userId: u['user_id'] as int)),
                  ),
              ],
            ),
          ],
        ];
      },
    );
  }
}

const roleChoices = [
  Choice(Role.owner, '소유자', 'Owner'),
  Choice(Role.admin, '관리자', 'Administrator'),
  Choice(Role.moderator, '운영자', 'Moderator'),
  Choice(Role.member, '멤버', 'Member'),
  Choice(Role.guest, '게스트', 'Guest'),
];

/// A user as administrators see them: role, name, profile fields, and
/// deactivation.
class UserAdminPage extends StatelessWidget {
  const UserAdminPage({super.key, required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: AppLocalizations.of(context).memberSettingsOne,
      builder: (context, data) {
        final u = data.users[userId];
        if (u == null) return const [];
        final admin = data.isAdmin;
        final role = (u['role'] as int?) ?? Role.member;
        // Only owners may make or unmake owners.
        final canRole = admin && (data.isOwner || role != Role.owner) && userId != data.selfUserId;
        final active = u['is_active'] != false;
        final fields = [...data.profileFields]
          ..sort((a, b) => ((a['order'] as int?) ?? 0).compareTo((b['order'] as int?) ?? 0));
        return [
          const SizedBox(height: 12),
          Center(child: avatarOf(u, size: 80)),
          const SizedBox(height: 10),
          Center(child: Text(u['full_name'] as String, style: Theme.of(context).textTheme.titleLarge)),
          Center(child: Text(emailOf(u) ?? '', style: Theme.of(context).textTheme.bodySmall)),
          SettingsGroup(children: [
            SettingTile(
              title: context.t('이름', 'Name'),
              value: u['full_name'] as String,
              enabled: admin,
              onTap: admin
                  ? () async {
                      final v = await promptValue(context, title: context.t('이름', 'Name'), initial: u['full_name'] as String, maxLength: 100);
                      if (v == null || v.trim().isEmpty || !context.mounted) return;
                      await runSave(context, () => store.api.patch('users/$userId', {'full_name': v.trim()}));
                    }
                  : null,
            ),
            SettingTile(
              title: context.t('역할', 'Role'),
              value: roleName(context, role),
              enabled: canRole,
              onTap: canRole
                  ? () async {
                      final picked = await pickChoice<int>(context, title: context.t('역할', 'Role'), current: role, choices: [
                        for (final c in roleChoices)
                          if (c.value != Role.owner || data.isOwner) c,
                      ]);
                      if (picked == null || picked.value == role || !context.mounted) return;
                      await runSave(context, () => store.api.patch('users/$userId', {'role': picked.value}));
                    }
                  : null,
            ),
            if (u['date_joined'] case final String joined)
              SettingTile(
                title: context.t('가입일', 'Joined'),
                value: DateTime.tryParse(joined) == null ? joined : formatDate(context, DateTime.parse(joined).millisecondsSinceEpoch ~/ 1000),
              ),
            if (u['timezone'] case final String tz when tz.isNotEmpty) SettingTile(title: context.t('시간대', 'Time zone'), value: tz),
          ]),
          if (fields.isNotEmpty)
            SettingsGroup(label: context.t('프로필 정보', 'Profile'), children: [
              for (final f in fields) ProfileFieldTile(field: f, userId: userId),
            ]),
          if (admin && active && u['is_bot'] != true) ...[
            _UserChannels(userId: userId, name: u['full_name'] as String),
            _UserGroups(userId: userId),
          ],
          if (admin && userId != data.selfUserId)
            SettingsGroup(children: [
              if (active)
                SettingTile(
                  title: context.t('사용자 비활성화', 'Deactivate user'),
                  destructive: true,
                  onTap: () async {
                    if (!await confirmDanger(
                        context,
                        context.t('${u['full_name']}님을 비활성화하시겠습니까?', 'Deactivate ${u['full_name']}?'),
                        context.t('바로 로그아웃되고 로그인할 수 없게 됩니다. 언제든 다시 활성화할 수 있습니다.',
                            'They\'ll be logged out immediately and can\'t log in. You can reactivate them later.'),
                        context.t('비활성화', 'Deactivate'))) {
                      return;
                    }
                    if (context.mounted) await runSave(context, () => store.api.delete('users/$userId', const {}));
                  },
                )
              else
                SettingTile(
                  title: context.t('다시 활성화', 'Reactivate user'),
                  onTap: () => runSave(context, () => store.api.post('users/$userId/reactivate', const {})),
                ),
            ]),
        ];
      },
    );
  }
}

/// The channels a user is in, for an administrator to take them out of
/// or put them in.
class _UserChannels extends StatefulWidget {
  const _UserChannels({required this.userId, required this.name});

  final int userId;
  final String name;

  @override
  State<_UserChannels> createState() => _UserChannelsState();
}

class _UserChannelsState extends State<_UserChannels> {
  Future<(List<Map<String, dynamic>>, Set<int>)>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _load();
  }

  /// Every channel (administrators see them all), and the user's.
  Future<(List<Map<String, dynamic>>, Set<int>)> _load() async {
    final api = StoreScope.of(context).api;
    final results = await Future.wait([
      api.get('streams', {'include_all': true}),
      api.get('users/${widget.userId}/channels'),
    ]);
    final channels = (results[0]['streams'] as List).cast<Map<String, dynamic>>()
      ..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    return (channels, ((results[1]['subscribed_channel_ids'] as List?) ?? const []).cast<int>().toSet());
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _remove(Map<String, dynamic> channel) async {
    final store = StoreScope.of(context);
    final name = channel['name'] as String;
    if (!await confirmDanger(
        context,
        context.t('#$name에서 내보내시겠습니까?', 'Remove from #$name?'),
        context.t('${widget.name}님이 이 채널을 더 이상 보지 못합니다. 다시 추가할 수 있습니다.',
            '${widget.name} will no longer see this channel. You can add them again.'),
        context.t('내보내기', 'Remove'))) {
      return;
    }
    if (!mounted) return;
    final ok = await runSave(context, () => store.api.delete('users/me/subscriptions', {
          'subscriptions': [name],
          'principals': [widget.userId],
        }));
    if (ok && mounted) _reload();
  }

  Future<void> _add(List<Map<String, dynamic>> others) async {
    final store = StoreScope.of(context);
    final picked = await pickChoice<String>(context, title: context.t('채널에 추가', 'Add to a channel'), current: null, choices: [
      for (final c in others) Choice(c['name'] as String, '#${c['name']}', '#${c['name']}'),
    ]);
    if (picked == null || !mounted) return;
    final ok = await runSave(context, () => store.api.addToChannel(picked.value, [widget.userId]));
    if (ok && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Fetched<(List<Map<String, dynamic>>, Set<int>)>(
        future: _future,
        builder: (context, value) {
          final (channels, mine) = value;
          final live = [for (final c in channels) if (c['is_archived'] != true) c];
          final inThem = [for (final c in live) if (mine.contains(c['stream_id'])) c];
          final others = [for (final c in live) if (!mine.contains(c['stream_id'])) c];
          return SettingsGroup(
            label: context.t('채널', 'Channels'),
            footer: context.t('${inThem.length}개 채널', '${inThem.length} channels'),
            children: [
              for (final c in inThem)
                SettingTile(
                  title: '#${c['name']}',
                  chevron: false,
                  trailing: IconButton(
                    tooltip: context.t('채널에서 내보내기', 'Remove from channel'),
                    icon: Icon(Icons.remove_circle_outline_rounded, color: AppColors.of(context).badge),
                    onPressed: () => _remove(c),
                  ),
                ),
              if (others.isNotEmpty)
                SettingTile(
                  leading: Icon(Icons.add_rounded, color: Theme.of(context).colorScheme.primary),
                  title: context.t('채널에 추가', 'Add to a channel'),
                  onTap: () => _add(others),
                ),
            ],
          );
        },
      );
}

/// The organization's user groups, with a switch for whether the user is
/// in each.
class _UserGroups extends StatelessWidget {
  const _UserGroups({required this.userId});

  final int userId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = store.settings;
    final groups = ownGroups(data);
    return SettingsGroup(label: context.t('그룹', 'Groups'), children: [
      for (final g in groups)
        SettingTile(
          title: g['name'] as String,
          subtitle: (g['description'] as String?)?.isNotEmpty == true ? g['description'] as String : null,
          chevron: false,
          onTap: () => push(context, GroupPage(groupId: g['id'] as int)),
          trailing: Switch(
            value: ((g['members'] as List?) ?? const []).contains(userId),
            onChanged: (member) => runSave(
                context,
                () => store.api.post('user_groups/${g['id']}/members', {
                      member ? 'add' : 'delete': [userId],
                    })),
          ),
        ),
      SettingTile(
        leading: Icon(Icons.groups_rounded, color: Theme.of(context).colorScheme.primary),
        title: context.t('그룹 관리', 'Manage groups'),
        onTap: () => push(context, const GroupsPage()),
      ),
    ]);
  }
}

class _InvitesList extends StatefulWidget {
  const _InvitesList();

  @override
  State<_InvitesList> createState() => _InvitesListState();
}

class _InvitesListState extends State<_InvitesList> {
  Future<Map<String, dynamic>>? _future;
  int _version = -1;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = store.settings;
    if (_version != data.invitesVersion) {
      _version = data.invitesVersion;
      _future = store.api.get('invites');
    }
    return Fetched<Map<String, dynamic>>(
      future: _future,
      builder: (context, json) {
        final invites = (json['invites'] as List).cast<Map<String, dynamic>>();
        return SettingsGroup(children: [
          if (invites.isEmpty) EmptyNote(context.t('보낸 초대가 없습니다', 'No invitations')),
          for (final i in invites)
            SettingTile(
              leading: Icon(i['is_multiuse'] == true ? Icons.link_rounded : Icons.mail_outline_rounded,
                  color: AppColors.of(context).textSecondary),
              title: i['is_multiuse'] == true ? context.t('초대 링크', 'Invitation link') : (i['email'] as String? ?? ''),
              subtitle: [
                roleName(context, (i['invited_as'] as int?) ?? Role.member),
                context.t('${data.nameOf(i['invited_by_user_id'] as int)} 님이 보냄', 'By ${data.nameOf(i['invited_by_user_id'] as int)}'),
                if (i['expiry_date'] is int)
                  context.t('${formatDate(context, i['expiry_date'] as int)} 만료', 'Expires ${formatDate(context, i['expiry_date'] as int)}')
                else
                  context.t('만료 없음', 'Never expires'),
              ].join(' · '),
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  final multi = i['is_multiuse'] == true;
                  final ok = await runSave(context, () async {
                    switch (v) {
                      case 'copy':
                        await Clipboard.setData(ClipboardData(text: i['link_url'] as String));
                      case 'resend':
                        await store.api.post('invites/${i['id']}/resend', const {});
                      case 'revoke':
                        await store.api.delete(multi ? 'invites/multiuse/${i['id']}' : 'invites/${i['id']}', const {});
                    }
                  });
                  if (ok && mounted) setState(() => _version = -1);
                },
                itemBuilder: (context) => [
                  if (i['link_url'] != null) PopupMenuItem(value: 'copy', child: Text(context.t('링크 복사', 'Copy link'))),
                  if (i['is_multiuse'] != true) PopupMenuItem(value: 'resend', child: Text(context.t('다시 보내기', 'Resend'))),
                  PopupMenuItem(value: 'revoke', child: Text(context.t('취소', 'Revoke'))),
                ],
              ),
            ),
        ]);
      },
    );
  }
}

/// Invites people by email, or makes a link anyone can join with.
class InvitePage extends StatefulWidget {
  const InvitePage({super.key});

  @override
  State<InvitePage> createState() => _InvitePageState();
}

class _InvitePageState extends State<InvitePage> {
  final _emails = TextEditingController();
  bool _link = false;
  int _role = Role.member;
  int? _expires = 10 * 24 * 60;
  bool _defaults = true;
  final Set<int> _channels = {};
  List<Channel>? _allChannels;
  bool _saving = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final channels = await loadChannels(context);
        if (mounted) setState(() => _allChannels = channels..sort((a, b) => a.name.compareTo(b.name)));
      } on Object {
        if (mounted) setState(() => _allChannels = []);
      }
    });
  }

  @override
  void dispose() {
    _emails.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final store = StoreScope.of(context);
    setState(() => _saving = true);
    final params = <String, Object?>{
      'invite_as': _role,
      'invite_expires_in_minutes': _expires ?? 'null',
      'stream_ids': _channels.toList(),
      'include_realm_default_subscriptions': _defaults,
    };
    await runSave(context, () async {
      if (_link) {
        final json = await store.api.post('invites/multiuse', params);
        final link = json['invite_link'] as String;
        await Clipboard.setData(ClipboardData(text: link));
        if (mounted) setState(() => _result = link);
      } else {
        await store.api.post('invites', {...params, 'invitee_emails': _emails.text.trim()});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('초대를 보냈습니다', 'Invitations sent'))));
          Navigator.pop(context);
        }
      }
    });
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final colors = AppColors.of(context);
    final canEmail = data.can('can_invite_users_group');
    final canLink = data.can('create_multiuse_invite_group');
    if (!canEmail) _link = true;
    if (!canLink) _link = false;
    final roles = [
      for (final c in roleChoices)
        if (c.value != Role.owner || data.isOwner)
          if (c.value != Role.admin || data.isAdmin)
            if (c.value != Role.moderator || data.isAdmin) c,
    ];
    final expiries = <Choice<int?>>[
      const Choice(60, '1시간', '1 hour'),
      const Choice(24 * 60, '1일', '1 day'),
      const Choice(3 * 24 * 60, '3일', '3 days'),
      const Choice(10 * 24 * 60, '10일', '10 days'),
      const Choice(30 * 24 * 60, '30일', '30 days'),
      const Choice(null, '만료 없음', 'Never expires'),
    ];
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: AppBar(title: Text(context.t('초대하기', 'Invite users')), backgroundColor: colors.groupedBackground),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom), children: [
        if (canEmail && canLink)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(context.t('이메일로', 'By email'))),
                ButtonSegment(value: true, label: Text(context.t('링크로', 'By link'))),
              ],
              selected: {_link},
              onSelectionChanged: (s) => setState(() => _link = s.first),
            ),
          ),
        if (!_link)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: TextField(
              controller: _emails,
              onChanged: (_) => setState(() {}),
              minLines: 2,
              maxLines: 6,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: context.t('이메일 주소', 'Email addresses'),
                hintText: context.t('쉼표나 줄바꿈으로 여러 명', 'Separate with commas or new lines'),
              ),
            ),
          ),
        SettingsGroup(children: [
          SettingTile(
            title: context.t('역할', 'Role'),
            value: roleName(context, _role),
            onTap: () async {
              final picked = await pickChoice<int>(context, title: context.t('역할', 'Role'), current: _role, choices: roles);
              if (picked != null) setState(() => _role = picked.value);
            },
          ),
          SettingTile(
            title: context.t('만료', 'Expires'),
            value: expiries.where((c) => c.value == _expires).firstOrNull?.label(context),
            onTap: () async {
              final picked = await pickChoice<int?>(context, title: context.t('만료', 'Expires'), current: _expires, choices: expiries);
              if (picked != null) setState(() => _expires = picked.value);
            },
          ),
          SettingTile(
            title: context.t('기본 채널에 가입시키기', 'Subscribe to default channels'),
            trailing: Switch.adaptive(value: _defaults, onChanged: (v) => setState(() => _defaults = v)),
          ),
        ]),
        SettingsGroup(label: context.t('가입시킬 채널', 'Channels'), children: [
          if (_allChannels == null) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
          for (final c in _allChannels ?? const <Channel>[])
            CheckboxListTile(
              value: _channels.contains(c.streamId),
              title: Text('#${c.name}'),
              onChanged: (v) => setState(() => v! ? _channels.add(c.streamId) : _channels.remove(c.streamId)),
            ),
        ]),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: NoticeBanner(context.t('링크를 복사했습니다\n$_result', 'Link copied\n$_result'), icon: Icons.check_circle_outline_rounded),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _saving || (!_link && _emails.text.trim().isEmpty) ? null : _send,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(_link ? context.t('링크 만들기', 'Create link') : context.t('초대 보내기', 'Send invitations')),
        ),
      ]),
    );
  }
}

// Custom profile fields.

const fieldTypes = [
  Choice(1, '짧은 글', 'Short text'),
  Choice(2, '긴 글', 'Long text'),
  Choice(3, '목록에서 고르기', 'List of options'),
  Choice(4, '날짜', 'Date picker'),
  Choice(5, '링크', 'Link'),
  Choice(6, '사람', 'Users'),
  Choice(7, '외부 계정', 'External account'),
  Choice(8, '대명사', 'Pronouns'),
];

class ProfileFieldsPage extends StatelessWidget {
  const ProfileFieldsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('프로필 항목', 'Custom profile fields'),
      notice: adminNotice(context, data),
      builder: (context, data) {
        final fields = [...data.profileFields]
          ..sort((a, b) => ((a['order'] as int?) ?? 0).compareTo((b['order'] as int?) ?? 0));
        Future<void> move(int from, int to) {
          final ids = [for (final f in fields) f['id'] as int];
          ids.insert(to, ids.removeAt(from));
          return runSave(context, () => api.patch('realm/profile_fields', {'order': ids}));
        }

        return [
          SettingsGroup(children: [
            if (fields.isEmpty) EmptyNote(context.t('프로필 항목이 없습니다', 'No custom profile fields')),
            for (final (i, f) in fields.indexed)
              SettingTile(
                title: (f['name'] as String) + (f['required'] == true ? ' *' : ''),
                subtitle: [
                  fieldTypes.where((c) => c.value == f['type']).firstOrNull?.label(context) ?? '',
                  if (f['display_in_profile_summary'] == true) context.t('요약에 표시', 'In summary'),
                  if (f['editable_by_user'] == false) context.t('관리자만 수정', 'Admins edit'),
                ].join(' · '),
                onTap: data.isAdmin ? () => push(context, _ProfileFieldEditor(field: f)) : null,
                trailing: data.isAdmin
                    ? PopupMenuButton<String>(
                        onSelected: (v) async {
                          switch (v) {
                            case 'up':
                              await move(i, i - 1);
                            case 'down':
                              await move(i, i + 1);
                            case 'delete':
                              if (await confirmDanger(context, context.t('항목을 지우시겠습니까?', 'Delete this field?'),
                                      context.t('모든 사용자의 이 항목 값도 지워집니다.', 'Everyone\'s values for it are deleted too.'), context.t('삭제', 'Delete')) &&
                                  context.mounted) {
                                await runSave(context, () => api.delete('realm/profile_fields/${f['id']}', const {}));
                              }
                          }
                        },
                        itemBuilder: (context) => [
                          if (i > 0) PopupMenuItem(value: 'up', child: Text(context.t('위로', 'Move up'))),
                          if (i < fields.length - 1) PopupMenuItem(value: 'down', child: Text(context.t('아래로', 'Move down'))),
                          PopupMenuItem(value: 'delete', child: Text(context.t('삭제', 'Delete'))),
                        ],
                      )
                    : null,
              ),
          ]),
          if (data.isAdmin)
            AddButton(context.t('항목 추가', 'Add a new profile field'), onPressed: () => push(context, const _ProfileFieldEditor())),
        ];
      },
    );
  }
}

class _ProfileFieldEditor extends StatefulWidget {
  const _ProfileFieldEditor({this.field});

  final Map<String, dynamic>? field;

  @override
  State<_ProfileFieldEditor> createState() => _ProfileFieldEditorState();
}

class _ProfileFieldEditorState extends State<_ProfileFieldEditor> {
  late final _name = TextEditingController(text: widget.field?['name'] as String?);
  late final _hint = TextEditingController(text: widget.field?['hint'] as String?);
  late int _type = (widget.field?['type'] as int?) ?? 1;
  late bool _summary = widget.field?['display_in_profile_summary'] == true;
  late bool _required = widget.field?['required'] == true;
  late bool _editable = widget.field?['editable_by_user'] != false;
  final List<TextEditingController> _options = [];
  final _urlPattern = TextEditingController();
  String _subtype = 'github';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final raw = widget.field?['field_data'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        if (_type == 3) {
          final entries = map.entries.toList()
            ..sort((a, b) => int.parse('${(a.value as Map)['order']}').compareTo(int.parse('${(b.value as Map)['order']}')));
          for (final e in entries) {
            _options.add(TextEditingController(text: (e.value as Map)['text'] as String));
          }
        } else if (_type == 7) {
          _subtype = (map['subtype'] as String?) ?? 'github';
          _urlPattern.text = (map['url_pattern'] as String?) ?? '';
        }
      } on FormatException {
        // Start blank.
      }
    }
    if (_options.isEmpty) _options.add(TextEditingController());
  }

  @override
  void dispose() {
    _name.dispose();
    _hint.dispose();
    _urlPattern.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  Object? get _fieldData => switch (_type) {
        3 => {
            for (final (i, c) in _options.where((c) => c.text.trim().isNotEmpty).indexed)
              '$i': {'text': c.text.trim(), 'order': '${i + 1}'},
          },
        7 => {'subtype': _subtype, if (_subtype == 'custom') 'url_pattern': _urlPattern.text.trim()},
        _ => null,
      };

  Future<void> _save() async {
    final api = StoreScope.of(context).api;
    setState(() => _saving = true);
    final params = <String, Object?>{
      'name': _name.text.trim(),
      'hint': _hint.text.trim(),
      if (_fieldData != null) 'field_data': _fieldData,
      'display_in_profile_summary': _summary,
      'required': _required,
      'editable_by_user': _editable,
    };
    final ok = await runSave(context, () async {
      if (widget.field == null) {
        await api.post('realm/profile_fields', {...params, 'field_type': _type});
      } else {
        await api.patch('realm/profile_fields/${widget.field!['id']}', params);
      }
    });
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isNew = widget.field == null;
    return Scaffold(
      backgroundColor: colors.groupedBackground,
      appBar: AppBar(
        title: Text(isNew ? context.t('새 프로필 항목', 'New profile field') : context.t('프로필 항목 수정', 'Edit profile field')),
        backgroundColor: colors.groupedBackground,
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom), children: [
        SettingsGroup(children: [
          SettingTile(
            title: context.t('종류', 'Type'),
            value: fieldTypes.where((c) => c.value == _type).firstOrNull?.label(context),
            enabled: isNew,
            onTap: isNew
                ? () async {
                    final picked = await pickChoice<int>(context, title: context.t('종류', 'Type'), current: _type, choices: fieldTypes);
                    if (picked != null) setState(() => _type = picked.value);
                  }
                : null,
          ),
        ]),
        if (_type == 7) ...[
          SettingsGroup(children: [
            SettingTile(
              title: context.t('계정 종류', 'Account type'),
              value: _subtype == 'custom' ? context.t('직접 정하기', 'Custom') : 'GitHub',
              onTap: () async {
                final picked = await pickChoice<String>(context, title: context.t('계정 종류', 'Account type'), current: _subtype, choices: const [
                  Choice('github', 'GitHub', 'GitHub'),
                  Choice('twitter', 'X (Twitter)', 'X (Twitter)'),
                  Choice('custom', '직접 정하기', 'Custom'),
                ]);
                if (picked != null) setState(() => _subtype = picked.value);
              },
            ),
          ]),
          if (_subtype == 'custom')
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                controller: _urlPattern,
                decoration: const InputDecoration(labelText: 'URL pattern', hintText: 'https://example.com/%(username)s'),
              ),
            ),
        ],
        const SizedBox(height: 12),
        if (_type != 7 || isNew)
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            maxLength: 40,
            decoration: InputDecoration(labelText: context.t('이름', 'Label')),
          ),
        TextField(
          controller: _hint,
          maxLength: 80,
          decoration: InputDecoration(labelText: context.t('설명 (선택)', 'Hint (optional)')),
        ),
        if (_type == 3) ...[
          SectionLabelText(context.t('선택지', 'Options')),
          for (final (i, c) in _options.indexed)
            Row(children: [
              Expanded(child: TextField(controller: c, decoration: InputDecoration(hintText: context.t('선택지 ${i + 1}', 'Option ${i + 1}')))),
              IconButton(
                onPressed: _options.length > 1
                    ? () => setState(() {
                          final removed = _options.removeAt(i);
                          WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
                        })
                    : null,
                icon: const Icon(Icons.remove_circle_outline_rounded),
              ),
            ]),
          TextButton.icon(
            onPressed: () => setState(() => _options.add(TextEditingController())),
            icon: const Icon(Icons.add_rounded),
            label: Text(context.t('선택지 추가', 'Add option')),
          ),
        ],
        SettingsGroup(children: [
          SettingTile(
            title: context.t('사용자 카드 요약에 표시', 'Display in profile summary'),
            trailing: Switch.adaptive(value: _summary, onChanged: (v) => setState(() => _summary = v)),
          ),
          SettingTile(
            title: context.t('필수 항목', 'Required field'),
            trailing: Switch.adaptive(value: _required, onChanged: (v) => setState(() => _required = v)),
          ),
          SettingTile(
            title: context.t('사용자가 직접 수정 가능', 'Users can edit this field for their own account'),
            trailing: Switch.adaptive(value: _editable, onChanged: (v) => setState(() => _editable = v)),
          ),
        ]),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _saving || (_name.text.trim().isEmpty && _type != 7) ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(context.t('저장', 'Save')),
        ),
      ]),
    );
  }
}

class SectionLabelText extends StatelessWidget {
  const SectionLabelText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.of(context).textSecondary)),
      );
}

// Channel folders.

class ChannelFoldersPage extends StatelessWidget {
  const ChannelFoldersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final api = StoreScope.of(context).api;
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('채널 폴더', 'Channel folders'),
      notice: adminNotice(context, data),
      builder: (context, data) {
        final active = [for (final f in data.folders) if (f['is_archived'] != true) f];
        final archived = [for (final f in data.folders) if (f['is_archived'] == true) f];
        Future<void> move(int from, int to) {
          final ids = [for (final f in active) f['id'] as int];
          ids.insert(to, ids.removeAt(from));
          return runSave(context, () => api.patch('channel_folders', {'order': [...ids, for (final f in archived) f['id'] as int]}));
        }

        Future<void> edit(Map<String, dynamic>? f) async {
          final result = await showFormSheet(context, title: f == null ? context.t('새 폴더', 'New folder') : context.t('폴더 수정', 'Edit folder'), fields: [
            FormFieldSpec('name', context.t('이름', 'Name'), initial: f?['name'] as String?, required: true),
            FormFieldSpec('description', context.t('설명', 'Description'), initial: f?['description'] as String?, multiline: true),
          ]);
          if (result == null || !context.mounted) return;
          await runSave(context, () => f == null ? api.post('channel_folders/create', result) : api.patch('channel_folders/${f['id']}', result));
        }

        Widget tile(Map<String, dynamic> f, int i, {required bool isArchived}) => SettingTile(
              title: f['name'] as String,
              subtitle: (f['description'] as String?)?.isNotEmpty == true ? f['description'] as String : null,
              onTap: data.isAdmin ? () => edit(f) : null,
              trailing: data.isAdmin
                  ? PopupMenuButton<String>(
                      onSelected: (v) async {
                        switch (v) {
                          case 'up':
                            await move(i, i - 1);
                          case 'down':
                            await move(i, i + 1);
                          case 'archive':
                            await runSave(context, () => api.patch('channel_folders/${f['id']}', {'is_archived': !isArchived}));
                        }
                      },
                      itemBuilder: (context) => [
                        if (!isArchived && i > 0) PopupMenuItem(value: 'up', child: Text(context.t('위로', 'Move up'))),
                        if (!isArchived && i < active.length - 1) PopupMenuItem(value: 'down', child: Text(context.t('아래로', 'Move down'))),
                        PopupMenuItem(
                          value: 'archive',
                          child: Text(isArchived ? context.t('보관 해제', 'Unarchive') : context.t('보관', 'Archive')),
                        ),
                      ],
                    )
                  : null,
            );

        return [
          SettingsGroup(children: [
            if (active.isEmpty) EmptyNote(context.t('채널 폴더가 없습니다', 'No channel folders')),
            for (final (i, f) in active.indexed) tile(f, i, isArchived: false),
          ]),
          if (archived.isNotEmpty)
            SettingsGroup(label: context.t('보관됨', 'Archived'), children: [
              for (final (i, f) in archived.indexed) tile(f, i, isArchived: true),
            ]),
          if (data.isAdmin) AddButton(context.t('폴더 만들기', 'Create folder'), onPressed: () => edit(null)),
        ];
      },
    );
  }
}

// Default channels.

class DefaultChannelsPage extends StatelessWidget {
  const DefaultChannelsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = settingsOf(context);
    return SettingsPage(
      title: context.t('기본 채널', 'Default channels'),
      notice: adminNotice(context, data),
      builder: (context, data) => [
        NoticeBanner(
          context.t('새로 가입한 사람은 이 채널들에 자동으로 들어갑니다.', 'New users are subscribed to these channels.'),
          icon: Icons.info_outline_rounded,
        ),
        FutureBuilder(
          future: _channelCache[data] ??= loadChannels(context),
          builder: (context, snapshot) {
            final names = {for (final c in snapshot.data ?? const <Channel>[]) c.streamId: c.name};
            return SettingsGroup(children: [
              if (data.defaultChannels.isEmpty) EmptyNote(context.t('기본 채널이 없습니다', 'No default channels')),
              for (final id in data.defaultChannels)
                ItemTile(
                  title: '#${names[id] ?? store.subscriptions[id]?.name ?? id}',
                  onDelete: data.isAdmin ? () => runSave(context, () => store.api.delete('default_streams', {'stream_id': id})) : null,
                ),
            ]);
          },
        ),
        if (data.isAdmin)
          AddButton(context.t('기본 채널 추가', 'Add channel'), onPressed: () async {
            final channels = await loadChannels(context);
            if (!context.mounted) return;
            final picked = await pickChoice<int>(context, title: context.t('채널', 'Channel'), current: null, choices: [
              for (final c in channels..sort((a, b) => a.name.compareTo(b.name)))
                if (!data.defaultChannels.contains(c.streamId)) Choice(c.streamId, '#${c.name}', '#${c.name}'),
            ]);
            if (picked == null || !context.mounted) return;
            await runSave(context, () => store.api.post('default_streams', {'stream_id': picked.value}));
          }),
      ],
    );
  }
}

/// The organization's channels, fetched once per session for names.
final _channelCache = Expando<Future<List<Channel>>>();

// Data exports.

class DataExportsPage extends StatefulWidget {
  const DataExportsPage({super.key});

  @override
  State<DataExportsPage> createState() => _DataExportsPageState();
}

class _DataExportsPageState extends State<DataExportsPage> {
  Future<(Map<String, dynamic>, Map<String, dynamic>)>? _future;
  int _version = -1;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('데이터 내보내기', 'Data exports'),
      builder: (context, data) {
        if (_version != data.exportsVersion) {
          _version = data.exportsVersion;
          Future<(Map<String, dynamic>, Map<String, dynamic>)> load() async =>
              (await store.api.get('export/realm'), await store.api.get('export/realm/consents'));
          _future = load();
        }
        return [
          NoticeBanner(
            context.t('조직의 데이터를 파일로 내보냅니다. 끝나면 여기서 내려받을 수 있습니다.',
                'Export your organization\'s data. Download it here when it\'s ready.'),
            icon: Icons.info_outline_rounded,
          ),
          Fetched<(Map<String, dynamic>, Map<String, dynamic>)>(
            future: _future,
            builder: (context, value) {
              final exports = (value.$1['exports'] as List).cast<Map<String, dynamic>>()
                ..sort((a, b) => (b['export_time'] as num).compareTo(a['export_time'] as num));
              final consents = (value.$2['export_consents'] as List).cast<Map<String, dynamic>>();
              final consented = consents.where((c) => c['consented'] == true).length;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SettingsGroup(label: context.t('내보낸 파일', 'Exports'), children: [
                  if (exports.isEmpty) EmptyNote(context.t('내보낸 적이 없습니다', 'No exports yet')),
                  for (final e in exports)
                    ItemTile(
                      title: formatDate(context, (e['export_time'] as num).toInt()),
                      subtitle: [
                        _exportType(context, e['export_type'] as int?),
                        data.nameOf(e['acting_user_id'] as int),
                        if (e['pending'] == true) context.t('진행 중', 'In progress'),
                        if (e['failed_timestamp'] != null) context.t('실패', 'Failed'),
                        if (e['deleted_timestamp'] != null) context.t('삭제됨', 'Deleted'),
                      ].join(' · '),
                      onTap: e['export_url'] is String
                          ? () => launchUrl(Uri.parse(e['export_url'] as String), mode: LaunchMode.externalApplication)
                          : null,
                      onDelete: e['deleted_timestamp'] == null && e['pending'] != true
                          ? () => runSave(context, () => store.api.delete('export/realm/${e['id']}', const {}))
                          : null,
                    ),
                ]),
                SettingsGroup(
                  label: context.t('비공개 데이터 내보내기 동의', 'Consent to export private data'),
                  children: [
                    SettingTile(
                      title: context.t('동의한 사용자', 'Users who consented'),
                      value: '$consented / ${consents.length}',
                    ),
                  ],
                ),
              ]);
            },
          ),
          AddButton(context.t('새로 내보내기', 'Start export'), onPressed: () async {
            final picked = await pickChoice<int>(context, title: context.t('내보낼 데이터', 'Export type'), current: null, choices: const [
              Choice(1, '공개 데이터', 'Public data', detailKo: '공개 채널의 메시지와 사용자 정보', detailEn: 'Public channels and user profiles'),
              Choice(2, '공개 데이터와 동의한 사람의 비공개 데이터', 'Public and private data (with consent)',
                  detailKo: '동의한 사용자의 DM과 비공개 채널 포함', detailEn: 'Includes private data of users who consented'),
            ]);
            if (picked == null || !context.mounted) return;
            final ok = await runSave(context, () => store.api.post('export/realm', {'export_type': picked.value}));
            if (ok && context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(context.t('내보내기를 시작했습니다. 끝나면 알려 드립니다.', 'Export started. We\'ll notify you when it\'s done.'))));
              setState(() => _version = -1);
            }
          }),
        ];
      },
    );
  }

  static String _exportType(BuildContext context, int? type) => switch (type) {
        2 => context.t('동의한 비공개 데이터 포함', 'With consented private data'),
        3 => context.t('전체 데이터', 'All data'),
        _ => context.t('공개 데이터', 'Public data'),
      };
}

/// The organization's bots, for administrators.
class OrgBotsPage extends StatelessWidget {
  const OrgBotsPage({super.key});

  @override
  Widget build(BuildContext context) => const BotsPage(all: true);
}
