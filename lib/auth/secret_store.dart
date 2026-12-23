import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.g.dart';

/// The platform's secure storage (Keychain, Android Keystore, Windows'
/// credentials, the Secret Service on Linux), as [FlutterSecureStorage].
///
/// A Linux desktop without a Secret Service (no GNOME Keyring nor KWallet)
/// cannot keep anything there; the app then keeps its secrets in a file
/// only the user can read, in the user's config folder, rather than not
/// start.
class SecretStore {
  const SecretStore();

  // On macOS the login keychain, which needs no signing team (the data
  // protection keychain does).
  static const _secure = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));
  static bool _inFile = false;
  static Map<String, String>? _file;

  Future<String?> read({required String key}) =>
      _run(() => _secure.read(key: key), () async => (await _load())[key]);

  Future<void> write({required String key, required String? value}) => _run(
    () => _secure.write(key: key, value: value),
    () async {
      final all = await _load();
      if (value == null) {
        all.remove(key);
      } else {
        all[key] = value;
      }
      await _save(all);
    },
  );

  Future<void> delete({required String key}) => _run(() => _secure.delete(key: key), () async {
    final all = await _load();
    if (all.remove(key) != null) await _save(all);
  });

  /// Everything the app keeps here.
  Future<void> deleteAll() => _run(_secure.deleteAll, () => _save({}));

  static Future<T> _run<T>(Future<T> Function() secure, Future<T> Function() file) async {
    if (!_inFile) {
      try {
        return await secure();
      } on PlatformException catch (e) {
        if (kIsWeb || !Platform.isLinux) rethrow;
        debugPrint('secret store: no Secret Service ($e); keeping secrets in a private file');
        _inFile = true;
      }
    }
    return file();
  }

  static File get _path {
    final home = Platform.environment['HOME'] ?? '.';
    final config = Platform.environment['XDG_CONFIG_HOME'] ?? '$home/.config';
    return File('$config/${appConfig.id}/secrets.json');
  }

  static Future<Map<String, String>> _load() async {
    if (_file case final file?) return file;
    try {
      final json = jsonDecode(await _path.readAsString()) as Map<String, dynamic>;
      return _file = {for (final MapEntry(:key, :value) in json.entries) if (value is String) key: value};
    } on Object {
      return _file = {};
    }
  }

  static Future<void> _save(Map<String, String> all) async {
    _file = all;
    final file = _path;
    await file.parent.create(recursive: true);
    await Process.run('chmod', ['700', file.parent.path]);
    // Made private before the secrets go in.
    if (!await file.exists()) await file.writeAsString('{}');
    await Process.run('chmod', ['600', file.path]);
    await file.writeAsString(jsonEncode(all), flush: true);
  }
}
