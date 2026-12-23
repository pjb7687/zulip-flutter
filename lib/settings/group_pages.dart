import 'package:material_ui/material_ui.dart';

import '../store/store.dart';
import '../ui/adaptive.dart';
import '../ui/theme.dart';
import 'org_lists.dart' show UserAdminPage;
import 'profile_pages.dart' show pickUsers;
import 'settings_data.dart';
import 'widgets.dart';

/// The organization's own user groups (not the built-in ones by role).
List<Map<String, dynamic>> ownGroups(SettingsData data, {bool deactivated = false}) => [
      for (final g in data.groups)
        if (g['is_system_group'] != true && (g['deactivated'] == true) == deactivated) g,
    ]..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));

/// Whether we may change [group]: as the server decides, administrators,
/// whoever may manage all groups, and the group's own managers.
bool canManageGroup(SettingsData data, Map<String, dynamic> group) =>
    data.isAdmin ||
    data.can('can_manage_all_groups') ||
    data.isInGroupSetting(group['can_manage_group'], data.selfUserId);

/// The user groups, to open, make and retire.
class GroupsPage extends StatefulWidget {
  const GroupsPage({super.key});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  bool _deactivated = false;

  Future<void> _create(BuildContext context) async {
    final store = StoreScope.of(context);
    final name = await promptValue(context, title: context.t('새 그룹 이름', 'New group name'), maxLength: 100);
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    Map<String, dynamic>? created;
    final ok = await runSave(context, () async {
      created = await store.api.post('user_groups/create', {
        'name': name.trim(),
        'description': '',
        'members': <int>[],
      });
    });
    if (!ok || !context.mounted) return;
    if (created?['group_id'] case final int id) await push(context, GroupPage(groupId: id));
  }

  @override
  Widget build(BuildContext context) {
    final data = settingsOf(context);
    final canCreate = !data.isGuest && (data.isAdmin || data.can('can_create_groups'));
    return SettingsPage(
      title: context.t('그룹', 'Groups'),
      actions: [
        if (canCreate)
          IconButton(
            tooltip: context.t('새 그룹', 'New group'),
            icon: const Icon(Icons.group_add_rounded),
            onPressed: () => _create(context),
          ),
      ],
      builder: (context, data) {
        final groups = ownGroups(data, deactivated: _deactivated);
        return [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(context.t('사용 중', 'Active'))),
                ButtonSegment(value: true, label: Text(context.t('비활성', 'Deactivated'))),
              ],
              selected: {_deactivated},
              onSelectionChanged: (s) => setState(() => _deactivated = s.first),
            ),
          ),
          SettingsGroup(
            footer: context.t('${groups.length}개 그룹', '${groups.length} groups'),
            children: [
              if (groups.isEmpty) EmptyNote(context.t('그룹이 없습니다', 'No groups')),
              for (final g in groups)
                SettingTile(
                  leading: Icon(Icons.groups_rounded, color: AppColors.of(context).textSecondary),
                  title: g['name'] as String,
                  subtitle: (g['description'] as String?)?.isNotEmpty == true ? g['description'] as String : null,
                  value: context.t('${(g['members'] as List?)?.length ?? 0}명', '${(g['members'] as List?)?.length ?? 0}'),
                  onTap: () => push(context, GroupPage(groupId: g['id'] as int)),
                ),
            ],
          ),
        ];
      },
    );
  }
}

/// One user group: its name and description, its members, and retiring it.
class GroupPage extends StatelessWidget {
  const GroupPage({super.key, required this.groupId});

  final int groupId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SettingsPage(
      title: context.t('그룹', 'Group'),
      builder: (context, data) {
        final g = data.groupById(groupId);
        if (g == null) return [EmptyNote(context.t('그룹이 없습니다', 'No such group'))];
        final manage = canManageGroup(data, g);
        final deactivated = g['deactivated'] == true;
        final members = [
          for (final id in ((g['members'] as List?) ?? const []).cast<int>())
            ?data.users[id],
        ]..sort((a, b) => '${a['full_name']}'.compareTo('${b['full_name']}'));
        final name = g['name'] as String;
        final description = (g['description'] as String?) ?? '';

        Future<void> patch(Map<String, Object?> change) =>
            runSave(context, () => store.api.patch('user_groups/$groupId', change));

        return [
          SettingsGroup(children: [
            SettingTile(
              title: context.t('이름', 'Name'),
              value: name,
              enabled: manage,
              onTap: manage
                  ? () async {
                      final v = await promptValue(context, title: context.t('이름', 'Name'), initial: name, maxLength: 100);
                      if (v == null || v.trim().isEmpty || v.trim() == name || !context.mounted) return;
                      await patch({'name': v.trim()});
                    }
                  : null,
            ),
            SettingTile(
              title: context.t('설명', 'Description'),
              value: description.isEmpty ? context.t('없음', 'None') : description,
              enabled: manage,
              onTap: manage
                  ? () async {
                      final v = await promptValue(context,
                          title: context.t('설명', 'Description'), initial: description, multiline: true, maxLength: 1024);
                      if (v == null || v.trim() == description || !context.mounted) return;
                      await patch({'description': v.trim()});
                    }
                  : null,
            ),
          ]),
          SettingsGroup(
            label: context.t('구성원', 'Members'),
            footer: context.t('${members.length}명', '${members.length} members'),
            children: [
              if (manage && !deactivated)
                SettingTile(
                  leading: Icon(Icons.person_add_alt_rounded, color: Theme.of(context).colorScheme.primary),
                  title: context.t('구성원 추가 또는 빼기', 'Add or remove members'),
                  onTap: () async {
                    final current = {for (final u in members) u['user_id'] as int};
                    final picked = await pickUsers(context, title: name, initial: current);
                    if (picked == null || !context.mounted) return;
                    final add = picked.difference(current).toList();
                    final remove = current.difference(picked).toList();
                    if (add.isEmpty && remove.isEmpty) return;
                    await runSave(context, () => store.api.post('user_groups/$groupId/members', {
                          if (add.isNotEmpty) 'add': add,
                          if (remove.isNotEmpty) 'delete': remove,
                        }));
                  },
                ),
              if (members.isEmpty) EmptyNote(context.t('구성원이 없습니다', 'No members')),
              for (final u in members)
                SettingTile(
                  leading: avatarOf(u),
                  title: u['full_name'] as String,
                  subtitle: emailOf(u),
                  chevron: false,
                  onTap: data.isAdmin ? () => showPageDialog(context, UserAdminPage(userId: u['user_id'] as int)) : null,
                  trailing: manage && !deactivated
                      ? IconButton(
                          tooltip: context.t('그룹에서 빼기', 'Remove from group'),
                          icon: Icon(Icons.remove_circle_outline_rounded, color: AppColors.of(context).badge),
                          onPressed: () => runSave(context, () => store.api.post('user_groups/$groupId/members', {
                                'delete': [u['user_id'] as int],
                              })),
                        )
                      : null,
                ),
            ],
          ),
          if (manage && deactivated)
            SettingsGroup(children: [
              SettingTile(
                title: context.t('다시 활성화', 'Reactivate group'),
                onTap: () => patch({'deactivated': false}),
              ),
            ]),
          if (manage && !deactivated)
            SettingsGroup(children: [
              SettingTile(
                title: context.t('그룹 비활성화', 'Deactivate group'),
                destructive: true,
                onTap: () async {
                  if (!await confirmDanger(
                      context,
                      context.t('$name 그룹을 비활성화하시겠습니까?', 'Deactivate $name?'),
                      context.t('그룹이 목록에서 빠지고 멘션할 수 없게 됩니다. 그룹 목록의 비활성 탭에서 볼 수 있습니다.',
                          'It leaves the list and can no longer be mentioned. It stays under Deactivated.'),
                      context.t('비활성화', 'Deactivate'))) {
                    return;
                  }
                  if (!context.mounted) return;
                  final ok = await runSave(context, () => store.api.post('user_groups/$groupId/deactivate', const {}));
                  if (ok && context.mounted) Navigator.pop(context);
                },
              ),
            ]),
        ];
      },
    );
  }
}
