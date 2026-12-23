import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../api/zulip_api.dart';

/// Where a setting lives on the server.
enum SettingTarget {
  /// The user's own settings: `PATCH /settings`.
  user,

  /// The organization's: `PATCH /realm`, for administrators.
  realm,

  /// What new users start with: `PATCH /realm/user_settings_defaults`.
  defaults,
}

/// Zulip's roles, as numbers in the API.
abstract final class Role {
  static const owner = 100;
  static const admin = 200;
  static const moderator = 300;
  static const member = 400;
  static const guest = 600;
}

/// Everything the settings screens show, from the register response, kept
/// up to date from the event queue like the rest of the store.
///
/// The data stays as the API's JSON: the screens read the keys they know,
/// and a key the server does not send hides its row.
class SettingsData extends ChangeNotifier {
  SettingsData(this.api, this.selfUserId);

  final ZulipApi api;
  final int selfUserId;

  /// `user_settings`.
  Map<String, dynamic> user = {};

  /// The organization's settings, keyed without their `realm_` prefix.
  Map<String, dynamic> realm = {};

  /// `realm_user_settings_defaults`.
  Map<String, dynamic> defaults = {};

  /// Server-wide values like `max_avatar_file_size_mib`.
  Map<String, dynamic> server = {};

  /// Every user, bot and deactivated user as the API describes them, for
  /// roles, profile fields and the like.
  final Map<int, Map<String, dynamic>> users = {};

  List<Map<String, dynamic>> groups = [];
  List<Map<String, dynamic>> bots = [];
  List<Map<String, dynamic>> profileFields = [];
  Map<String, dynamic> profileFieldTypes = {};
  List<Map<String, dynamic>> linkifiers = [];
  List<Map<String, dynamic>> playgrounds = [];
  List<Map<String, dynamic>> domains = [];
  List<Map<String, dynamic>> folders = [];
  List<Map<String, dynamic>> userTopics = [];
  List<String> alertWords = [];
  List<Map<String, dynamic>> mutedUsers = [];
  List<int> defaultChannels = [];

  /// Custom emoji, active or not, by ID.
  Map<String, dynamic> emoji = {};

  /// Status messages by user ID.
  final Map<int, Map<String, dynamic>> statuses = {};

  /// Bumps on an invitation change, so an open list fetches again.
  int invitesVersion = 0;

  /// Likewise for data exports and uploaded files.
  int exportsVersion = 0;
  int attachmentsVersion = 0;

  static List<Map<String, dynamic>> _maps(Object? list) =>
      [for (final e in (list as List?) ?? const []) Map<String, dynamic>.from(e as Map)];

  void applyInitial(Map<String, dynamic> json) {
    user = Map<String, dynamic>.from((json['user_settings'] as Map?) ?? const {});
    realm = {
      for (final MapEntry(:key, :value) in json.entries)
        if (key.startsWith('realm_')) key.substring(6): value,
    };
    defaults = Map<String, dynamic>.from((json['realm_user_settings_defaults'] as Map?) ?? const {});
    server = {
      for (final MapEntry(:key, :value) in json.entries)
        if (key.startsWith('server_') ||
            key.startsWith('max_') ||
            key.startsWith('settings_') ||
            key == 'zulip_plan_is_not_limited' ||
            key == 'gif_rating_policy_options' ||
            key == 'jitsi_server_url' ||
            key == 'zulip_version' ||
            key == 'zulip_feature_level')
          key: value,
    };
    users.clear();
    for (final key in ['realm_users', 'realm_non_active_users']) {
      for (final u in (json[key] as List?) ?? const []) {
        final map = Map<String, dynamic>.from(u as Map);
        map['is_active'] ??= key == 'realm_users';
        users[map['user_id'] as int] = map;
      }
    }
    groups = _maps(json['realm_user_groups']);
    bots = _maps(json['realm_bots']);
    profileFields = _maps(json['custom_profile_fields']);
    profileFieldTypes = Map<String, dynamic>.from((json['custom_profile_field_types'] as Map?) ?? const {});
    linkifiers = _maps(json['realm_linkifiers']);
    playgrounds = _maps(json['realm_playgrounds']);
    domains = _maps(json['realm_domains']);
    folders = _maps(json['channel_folders']);
    userTopics = _maps(json['user_topics']);
    alertWords = [...((json['alert_words'] as List?)?.cast<String>() ?? const <String>[])];
    mutedUsers = _maps(json['muted_users']);
    defaultChannels = [...((json['realm_default_streams'] as List?)?.cast<int>() ?? const <int>[])];
    emoji = Map<String, dynamic>.from((json['realm_emoji'] as Map?) ?? const {});
    statuses.clear();
    for (final MapEntry(:key, :value) in ((json['user_status'] as Map?) ?? const {}).entries) {
      final id = int.tryParse('$key');
      if (id != null) statuses[id] = Map<String, dynamic>.from(value as Map);
    }
  }

  // The user and their permissions.

  int get role => (users[selfUserId]?['role'] as int?) ?? Role.member;
  bool get isOwner => role <= Role.owner;
  bool get isAdmin => role <= Role.admin;
  bool get isModerator => role <= Role.moderator;
  bool get isGuest => role >= Role.guest;

  Map<String, dynamic>? groupById(int id) {
    for (final g in groups) {
      if (g['id'] == id) return g;
    }
    return null;
  }

  Map<String, dynamic>? systemGroup(String name) {
    for (final g in groups) {
      if (g['name'] == name && g['is_system_group'] == true) return g;
    }
    return null;
  }

  bool isInGroup(int groupId, int userId, [Set<int>? seen]) {
    seen ??= {};
    if (!seen.add(groupId)) return false;
    final group = groupById(groupId);
    if (group == null) return false;
    if (((group['members'] as List?) ?? const []).contains(userId)) return true;
    for (final sub in (group['direct_subgroup_ids'] as List?) ?? const []) {
      if (isInGroup(sub as int, userId, seen)) return true;
    }
    return false;
  }

  /// Whether [userId] is in a group-setting value: a group's ID, or a
  /// combination of users and groups.
  bool isInGroupSetting(Object? value, int userId) {
    if (value is int) return isInGroup(value, userId);
    if (value is Map) {
      if (((value['direct_members'] as List?) ?? const []).contains(userId)) return true;
      for (final g in (value['direct_subgroups'] as List?) ?? const []) {
        if (isInGroup(g as int, userId)) return true;
      }
    }
    return false;
  }

  /// Whether we are in the organization's group setting [key], like
  /// `can_add_custom_emoji_group`.
  bool can(String key) => isInGroupSetting(realm[key], selfUserId);

  /// Organization settings only owners may change, as the server enforces.
  static const ownerOnly = {
    'authentication_methods',
    'message_retention_days',
    'invite_required',
    'create_multiuse_invite_group',
    'can_create_groups',
    'can_invite_users_group',
    'can_manage_all_groups',
    'can_manage_billing_group',
    'emails_restricted_to_domains',
    'disallow_disposable_email_addresses',
    'waiting_period_threshold',
  };

  bool canEdit(SettingTarget target, String key) => switch (target) {
        SettingTarget.user => true,
        SettingTarget.realm => ownerOnly.contains(key) ? isOwner : isAdmin,
        SettingTarget.defaults => isAdmin,
      };

  Map<String, dynamic> mapFor(SettingTarget target) => switch (target) {
        SettingTarget.user => user,
        SettingTarget.realm => realm,
        SettingTarget.defaults => defaults,
      };

  Object? value(SettingTarget target, String key) => mapFor(target)[key];

  bool has(SettingTarget target, String key) => mapFor(target).containsKey(key);

  // Saving.

  /// Saves settings, showing the change at once and taking it back if the
  /// server refuses.  Group settings go as `{"new": value}`.
  ///
  /// [local] is what to show meanwhile, where it differs from what the
  /// API takes: `"unlimited"` for a time limit shows as null, for one.
  Future<void> save(SettingTarget target, Map<String, Object?> changes,
      {Map<String, Object?>? local}) async {
    final map = mapFor(target);
    final shown = local ?? changes;
    final old = {for (final k in shown.keys) k: map[k]};
    final had = {for (final k in shown.keys) k: map.containsKey(k)};
    shown.forEach((k, v) => map[k] = v);
    notifyListeners();
    try {
      await api.patch(switch (target) {
        SettingTarget.user => 'settings',
        SettingTarget.realm => 'realm',
        SettingTarget.defaults => 'realm/user_settings_defaults',
      }, {
        for (final MapEntry(:key, :value) in changes.entries)
          key: _isGroupSetting(target, key) ? {'new': value} : value,
      });
    } on Object {
      old.forEach((k, v) {
        if (had[k]!) {
          map[k] = v;
        } else {
          map.remove(k);
        }
      });
      notifyListeners();
      rethrow;
    }
  }

  static bool _isGroupSetting(SettingTarget target, String key) =>
      target == SettingTarget.realm &&
      (key.endsWith('_group') || key == 'can_create_groups' || key == 'can_manage_all_groups');

  // Events.

  void handleEvent(Map<String, dynamic> event) {
    switch (event['type']) {
      case 'user_settings':
        user[event['property'] as String] = event['value'];
        if (event['property'] == 'default_language' && event['language_name'] != null) {
          user['language_name'] = event['language_name'];
        }
      case 'realm':
        switch (event['op']) {
          case 'update':
            realm[event['property'] as String] = event['value'];
          case 'update_dict':
            final data = (event['data'] as Map?) ?? const {};
            for (final MapEntry(:key, :value) in data.entries) {
              if (key == 'max_file_upload_size_mib') {
                server['max_file_upload_size_mib'] = value;
              } else {
                realm['$key'] = value;
              }
            }
          default:
            return;
        }
      case 'realm_user_settings_defaults':
        defaults[event['property'] as String] = event['value'];
      case 'realm_user':
        _handleUserEvent(event);
      case 'realm_bot':
        final bot = Map<String, dynamic>.from(event['bot'] as Map);
        switch (event['op']) {
          case 'add':
            bots.removeWhere((b) => b['user_id'] == bot['user_id']);
            bots.add(bot);
          case 'update':
            for (final b in bots) {
              if (b['user_id'] == bot['user_id']) b.addAll(bot);
            }
          case 'delete' || 'remove':
            bots.removeWhere((b) => b['user_id'] == bot['user_id']);
        }
      case 'user_group':
        _handleGroupEvent(event);
      case 'custom_profile_fields':
        profileFields = _maps(event['fields']);
      case 'realm_linkifiers':
        linkifiers = _maps(event['realm_linkifiers']);
      case 'realm_playgrounds':
        playgrounds = _maps(event['realm_playgrounds']);
      case 'realm_domains':
        switch (event['op']) {
          case 'add':
            domains.add(Map<String, dynamic>.from(event['realm_domain'] as Map));
          case 'change':
            final d = event['realm_domain'] as Map;
            for (final x in domains) {
              if (x['domain'] == d['domain']) x['allow_subdomains'] = d['allow_subdomains'];
            }
          case 'remove':
            domains.removeWhere((x) => x['domain'] == event['domain']);
        }
      case 'channel_folder':
        switch (event['op']) {
          case 'add':
            folders.add(Map<String, dynamic>.from(event['channel_folder'] as Map));
          case 'update':
            for (final f in folders) {
              if (f['id'] == event['channel_folder_id']) f.addAll(Map<String, dynamic>.from(event['data'] as Map));
            }
          case 'reorder':
            final order = (event['order'] as List).cast<int>();
            for (final f in folders) {
              f['order'] = order.indexOf(f['id'] as int);
            }
        }
        folders.sort((a, b) => ((a['order'] as int?) ?? 0).compareTo((b['order'] as int?) ?? 0));
      case 'user_topic':
        userTopics.removeWhere((t) =>
            t['stream_id'] == event['stream_id'] &&
            (t['topic_name'] as String).toLowerCase() == (event['topic_name'] as String).toLowerCase());
        if (event['visibility_policy'] != 0) {
          userTopics.add({
            for (final k in ['stream_id', 'topic_name', 'visibility_policy', 'last_updated']) k: event[k],
          });
        }
      case 'alert_words':
        alertWords = [...(event['alert_words'] as List).cast<String>()];
      case 'muted_users':
        mutedUsers = _maps(event['muted_users']);
      case 'default_streams':
        defaultChannels = [
          for (final s in event['default_streams'] as List) s is Map ? s['stream_id'] as int : s as int,
        ];
      case 'realm_emoji':
        switch (event['op']) {
          case 'update':
            emoji = Map<String, dynamic>.from((event['realm_emoji'] as Map?) ?? const {});
          case 'add':
            final e = Map<String, dynamic>.from(event['emoji'] as Map);
            emoji['${e['id']}'] = e;
          case 'update_one':
            final e = emoji['${event['emoji_id']}'];
            if (e is Map) e.addAll(event['data'] as Map);
        }
      case 'user_status':
        _handleStatusEvent(event);
      case 'invites_changed':
        invitesVersion++;
      case 'realm_export' || 'realm_export_consent':
        exportsVersion++;
      case 'attachment':
        attachmentsVersion++;
      default:
        return;
    }
    notifyListeners();
  }

  void _handleUserEvent(Map<String, dynamic> event) {
    final person = Map<String, dynamic>.from((event['person'] as Map?) ?? const {});
    final id = person['user_id'];
    if (id is! int) return;
    switch (event['op']) {
      case 'add':
        users[id] = person..['is_active'] ??= true;
      case 'update':
        final u = users[id];
        if (u == null) return;
        if (person['custom_profile_field'] case final Map field) {
          final data = (u['profile_data'] as Map?) ?? {};
          u['profile_data'] = data;
          if (field['value'] == null) {
            data.remove('${field['id']}');
          } else {
            data['${field['id']}'] = {
              'value': field['value'],
              if (field['rendered_value'] != null) 'rendered_value': field['rendered_value'],
            };
          }
          person.remove('custom_profile_field');
        }
        if (person.remove('new_email') case final String email) u['email'] = email;
        u.addAll(person);
    }
  }

  void _handleGroupEvent(Map<String, dynamic> event) {
    final id = (event['group_id'] ?? (event['group'] as Map?)?['id']) as int?;
    switch (event['op']) {
      case 'add':
        groups.add(Map<String, dynamic>.from(event['group'] as Map));
        return;
      case 'remove':
        groups.removeWhere((g) => g['id'] == id);
        return;
    }
    final group = id == null ? null : groupById(id);
    if (group == null) return;
    List<int> ids(String key) => [...((group[key] as List?)?.cast<int>() ?? const <int>[])];
    switch (event['op']) {
      case 'update':
        group.addAll(Map<String, dynamic>.from(event['data'] as Map));
      case 'add_members':
        group['members'] = {...ids('members'), ...(event['user_ids'] as List).cast<int>()}.toList();
      case 'remove_members':
        group['members'] = ids('members')..removeWhere((event['user_ids'] as List).contains);
      case 'add_subgroups':
        group['direct_subgroup_ids'] = {
          ...ids('direct_subgroup_ids'),
          ...(event['direct_subgroup_ids'] as List).cast<int>(),
        }.toList();
      case 'remove_subgroups':
        group['direct_subgroup_ids'] = ids('direct_subgroup_ids')
          ..removeWhere((event['direct_subgroup_ids'] as List).contains);
    }
  }

  void _handleStatusEvent(Map<String, dynamic> event) {
    final id = event['user_id'] as int;
    final status = statuses[id] ?? {};
    if (event['away'] case final bool away) {
      if (away) {
        status['away'] = true;
      } else {
        status.remove('away');
      }
    }
    if (event['status_text'] case final String text) {
      if (text.isEmpty) {
        status.remove('status_text');
      } else {
        status['status_text'] = text;
      }
    }
    for (final key in ['emoji_name', 'emoji_code', 'reaction_type']) {
      if (event[key] case final String v) {
        if (v.isEmpty || (key == 'reaction_type' && (event['emoji_name'] ?? '') == '')) {
          status.remove(key);
        } else {
          status[key] = v;
        }
      }
    }
    if (status.isEmpty) {
      statuses.remove(id);
    } else {
      statuses[id] = status;
    }
  }

  // Helpers for the screens.

  /// A user's name, or a placeholder if we don't know them.
  String nameOf(int userId) => (users[userId]?['full_name'] as String?) ?? '#$userId';

  /// Every active human, for pickers.
  List<Map<String, dynamic>> get activeHumans => [
        for (final u in users.values)
          if (u['is_active'] == true && u['is_bot'] != true) u,
      ]..sort((a, b) => (a['full_name'] as String).compareTo(b['full_name'] as String));

  /// The JSON for a value the server takes as JSON in a form field.
  static String json(Object? value) => jsonEncode(value);
}
