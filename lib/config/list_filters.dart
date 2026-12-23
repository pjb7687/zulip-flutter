import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// Whom the People tab lists: everyone active, the members (admins,
/// moderators and members), the guests, one user group, or the deactivated
/// accounts.
class PeopleFilter {
  const PeopleFilter._(this.name, [this.groupId]);

  static const everyone = PeopleFilter._('everyone');
  static const members = PeopleFilter._('members');
  static const guests = PeopleFilter._('guests');
  static const deactivated = PeopleFilter._('deactivated');
  factory PeopleFilter.group(int id) => PeopleFilter._('group:$id', id);

  /// How it is kept: `everyone`, `members`, `guests`, `deactivated` or
  /// `group:<id>`.
  final String name;

  /// For a user group, its ID in the organization.
  final int? groupId;

  static PeopleFilter parse(String? name) {
    for (final f in const [members, guests, deactivated]) {
      if (f.name == name) return f;
    }
    if (name != null && name.startsWith('group:')) {
      if (int.tryParse(name.substring(6)) case final id?) return PeopleFilter.group(id);
    }
    return everyone;
  }

  @override
  bool operator ==(Object other) => other is PeopleFilter && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// Which channels the Channels tab lists: all (at first); those with a
/// message in the last three months (and any pinned or unread); or those with
/// unread messages.
enum ChannelFilter { all, recent, unread }

/// What the People and Chats tabs list, picked in each tab's "..." menu and
/// kept on the device.
class ListFilters extends ChangeNotifier {
  ListFilters._();

  static final instance = ListFilters._();

  /// The People tab's filter for each account ([Account.key]): user groups
  /// belong to one organization.
  final Map<String, String> _people = {};

  PeopleFilter people(String accountKey) => PeopleFilter.parse(_people[accountKey]);

  /// Whether the Chats tab lists chats whose other people are all
  /// deactivated; hidden at first.
  bool get deactivatedChats => _deactivatedChats;
  bool _deactivatedChats = false;

  ChannelFilter get channels => _channels;
  ChannelFilter _channels = ChannelFilter.all;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/list_filters.json');

  Future<void> load() async {
    try {
      final json = jsonDecode(await (await _file()).readAsString()) as Map<String, dynamic>;
      _people
        ..clear()
        ..addAll({
          for (final MapEntry(:key, :value) in ((json['people'] as Map?) ?? const {}).entries)
            if (value is String) '$key': value,
        });
      _deactivatedChats = json['deactivatedChats'] == true;
      _channels = ChannelFilter.values.firstWhere((f) => f.name == json['channels'], orElse: () => ChannelFilter.all);
    } on Object {
      // The defaults, then.
    }
    notifyListeners();
  }

  Future<void> setPeople(String accountKey, PeopleFilter filter) {
    if (filter == PeopleFilter.everyone) {
      _people.remove(accountKey);
    } else {
      _people[accountKey] = filter.name;
    }
    return _save();
  }

  Future<void> setDeactivatedChats(bool show) {
    _deactivatedChats = show;
    return _save();
  }

  Future<void> setChannels(ChannelFilter filter) {
    _channels = filter;
    return _save();
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      await (await _file()).writeAsString(jsonEncode({
        'people': _people,
        'deactivatedChats': _deactivatedChats,
        'channels': _channels.name,
      }));
    } on Object {
      // It still applies until the app restarts.
    }
  }
}
