import 'dart:convert';

import 'secret_store.dart';

/// A logged-in Zulip account.
class Account {
  const Account({
    required this.realmUrl,
    required this.email,
    required this.apiKey,
    required this.userId,
    this.realmName,
    this.color,
  });

  final String realmUrl;
  final String email;
  final String apiKey;
  final int userId;

  /// The organization's name, for choosing between accounts.
  final String? realmName;

  /// The colour (ARGB) the user chose for the organization ([OrgColor]),
  /// for telling organizations apart.
  final int? color;

  /// Tells accounts apart: one per user per server.
  String get key => '$realmUrl#$userId';

  Account copyWith({String? apiKey, String? realmName, int? color}) => Account(
        realmUrl: realmUrl,
        email: email,
        apiKey: apiKey ?? this.apiKey,
        userId: userId,
        realmName: realmName ?? this.realmName,
        color: color ?? this.color,
      );

  Map<String, Object> toJson() => {
        'realmUrl': realmUrl,
        'email': email,
        'apiKey': apiKey,
        'userId': userId,
        'realmName': ?realmName,
        'color': ?color,
      };

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        realmUrl: json['realmUrl'] as String,
        email: json['email'] as String,
        apiKey: json['apiKey'] as String,
        userId: json['userId'] as int,
        realmName: json['realmName'] as String?,
        color: json['color'] as int?,
      );
}

/// Keeps the accounts, which one is in use, and small per-account choices,
/// in the platform's secure storage (Keychain, Android Keystore).
///
/// An app for one organization has one account; a generic app
/// ([AppConfig.generic]) may have one per organization.
class AccountStorage {
  static const _storage = SecretStore();
  static const _accountsKey = 'accounts';
  static const _activeKey = 'activeAccount';

  /// Where the one account was kept before there could be several.
  static const _legacyAccountKey = 'account';

  static Future<List<Account>> readAll() async {
    final value = await _storage.read(key: _accountsKey);
    if (value != null) {
      try {
        return [for (final a in jsonDecode(value) as List) Account.fromJson(a as Map<String, dynamic>)];
      } on Object {
        return [];
      }
    }
    final legacy = await _storage.read(key: _legacyAccountKey);
    if (legacy == null) return [];
    try {
      return [Account.fromJson(jsonDecode(legacy) as Map<String, dynamic>)];
    } on Object {
      return [];
    }
  }

  /// The account in use, if any.
  static Future<Account?> read() async {
    final all = await readAll();
    if (all.isEmpty) return null;
    final active = await _storage.read(key: _activeKey);
    return all.firstWhere((a) => a.key == active, orElse: () => all.first);
  }

  /// Keeps [account], in place of one for the same user, and makes it the
  /// account in use.
  static Future<void> write(Account account) async {
    final all = await readAll();
    final i = all.indexWhere((a) => a.key == account.key);
    if (i < 0) {
      all.add(account);
    } else {
      all[i] = account;
    }
    await _writeAll(all);
    await _storage.write(key: _activeKey, value: account.key);
  }

  static Future<void> setActive(Account account) => _storage.write(key: _activeKey, value: account.key);

  /// Forgets [account] and what was kept for it.  The last account takes
  /// everything with it, as [clear].
  static Future<void> remove(Account account) async {
    final rest = [for (final a in await readAll()) if (a.key != account.key) a];
    if (rest.isEmpty) return clear();
    await _writeAll(rest);
    await _storage.write(key: _activeKey, value: rest.first.key);
  }

  static Future<void> _writeAll(List<Account> accounts) async {
    await _storage.write(key: _accountsKey, value: jsonEncode([for (final a in accounts) a.toJson()]));
    await _storage.delete(key: _legacyAccountKey);
  }

  /// Forgets everything stored, for every account.
  static Future<void> clear() => _storage.deleteAll();
}
