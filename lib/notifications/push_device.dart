import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../api/zulip_api.dart';
import '../auth/account.dart';
import 'notifications.dart';
import 'push_crypto.dart';
import '../auth/secret_store.dart';

/// A key the Zulip server encrypts this device's notifications with.
class PushKey {
  const PushKey({required this.id, required this.key, required this.created, this.superseded});

  final int id;

  /// The tag byte, then the 32-byte secretbox key.
  final Uint8List key;

  /// Seconds since the epoch.
  final int created;
  final int? superseded;

  PushKey supersede(int now) => PushKey(id: id, key: key, created: created, superseded: now);

  Map<String, Object?> toJson() =>
      {'id': id, 'key': base64Encode(key), 'created': created, 'superseded': superseded};

  factory PushKey.fromJson(Map<String, dynamic> json) => PushKey(
        id: json['id'] as int,
        key: base64Decode(json['key'] as String),
        created: json['created'] as int,
        superseded: json['superseded'] as int?,
      );
}

/// This install's Zulip device ID and push keys, in secure storage, one set
/// per account: each organization's server knows this phone as a device of
/// its own and encrypts with keys of its own.
///
/// The background isolate that receives notifications reads the keys too,
/// to tell which account a notification is for.
abstract final class PushStorage {
  static const _storage = SecretStore();
  static const _deviceIdKey = 'pushDeviceId';
  static const _keysKey = 'pushKeys';
  static const _sentKey = 'pushSent';

  /// Before there were several accounts' registrations, the one account in
  /// use kept its own without a name; it becomes that account's.
  static Future<void> _migrate() async {
    final deviceId = await _storage.read(key: _deviceIdKey);
    final keys = await _storage.read(key: _keysKey);
    if (deviceId == null && keys == null) return;
    final account = await AccountStorage.read();
    if (account != null) {
      if (deviceId != null) await _storage.write(key: '$_deviceIdKey:${account.key}', value: deviceId);
      if (keys != null) await _storage.write(key: '$_keysKey:${account.key}', value: keys);
    }
    await _storage.delete(key: _deviceIdKey);
    await _storage.delete(key: _keysKey);
  }

  static Future<int?> readDeviceId(Account account) async {
    await _migrate();
    return int.tryParse(await _storage.read(key: '$_deviceIdKey:${account.key}') ?? '');
  }

  static Future<void> writeDeviceId(Account account, int deviceId) =>
      _storage.write(key: '$_deviceIdKey:${account.key}', value: '$deviceId');

  static Future<List<PushKey>> readKeys(Account account) async {
    await _migrate();
    final value = await _storage.read(key: '$_keysKey:${account.key}');
    if (value == null) return [];
    try {
      return [
        for (final k in jsonDecode(value) as List) PushKey.fromJson(k as Map<String, dynamic>),
      ];
    } on Object {
      return [];
    }
  }

  static Future<void> writeKeys(Account account, List<PushKey> keys) => _storage.write(
      key: '$_keysKey:${account.key}', value: jsonEncode([for (final k in keys) k.toJson()]));

  /// What the server last took from us, for accounts not in use, whose
  /// device state we don't fetch: the token's ID, the key's ID and when.
  static Future<({String tokenId, int keyId, int at})?> readSent(Account account) async {
    try {
      final json = jsonDecode(await _storage.read(key: '$_sentKey:${account.key}') ?? 'null');
      if (json is! Map<String, dynamic>) return null;
      return (tokenId: json['tokenId'] as String, keyId: json['keyId'] as int, at: json['at'] as int);
    } on Object {
      return null;
    }
  }

  static Future<void> writeSent(Account account, {required String tokenId, required int keyId, required int at}) =>
      _storage.write(key: '$_sentKey:${account.key}', value: jsonEncode({'tokenId': tokenId, 'keyId': keyId, 'at': at}));

  /// The kept account a notification encrypted with key [keyId] is for,
  /// and the key.
  static Future<(Account, PushKey)?> findKey(int keyId) async {
    await _migrate();
    for (final account in await AccountStorage.readAll()) {
      final key = (await readKeys(account)).where((k) => k.id == keyId).firstOrNull;
      if (key != null) return (account, key);
    }
    return null;
  }

  static Future<void> clear(Account account) async {
    await _storage.delete(key: '$_deviceIdKey:${account.key}');
    await _storage.delete(key: '$_keysKey:${account.key}');
    await _storage.delete(key: '$_sentKey:${account.key}');
  }
}

/// Tells each organization's Zulip server where to send this device's
/// notifications: https://zulip.com/api/register-push-device, end-to-end
/// encrypted, through Zulip's bouncer.  Every kept
/// account registers, not only the one in use, so that notifications come
/// from all of them.
///
/// Only Android for now: on iOS, showing an encrypted notification needs a
/// notification service extension.
abstract final class PushRegistrar {
  /// A new push key every this often; the server is told the new one.
  static const keyRotation = Duration(days: 30);

  /// Keys stay this long after a newer one is acknowledged, for
  /// notifications already on their way.
  static const keyRetention = Duration(days: 30);

  /// The token is sent again this often, as FCM recommends.
  static const tokenRefresh = Duration(days: 30);

  static bool get _supported => !kIsWeb && Platform.isAndroid && Notifications.available;

  static StreamSubscription<String>? _tokenRefresh;

  /// Registers the account in use, given the `devices` of its register
  /// response (null if the server does not support E2EE notifications),
  /// and then every other kept account.  Errors are only logged: the app
  /// works without notifications.
  static Future<void> registerAll(Account active, ZulipApi api, Map<String, dynamic>? devices) async {
    if (!_supported) return;
    try {
      await Notifications.requestPermission();
      // An FCM registration token, which the bouncer sends to with the HTTP v1
      // API.  (firebase_messaging's newer register() gives an installation
      // ID for "direct send" instead, which is off by default.)
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      // ignore: deprecated_member_use
      _tokenRefresh ??= FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
        // Each server has a record of this device; send the new token
        // regardless of what it last took.
        for (final account in await AccountStorage.readAll()) {
          await _registerWith(account, token, force: true);
        }
      });
      if (devices != null) await _guarded(account: active, () => _register(active, api, token, devices: devices));
      for (final account in await AccountStorage.readAll()) {
        if (account.key != active.key) await _registerWith(account, token);
      }
    } on Object catch (e) {
      debugPrint('push: registration failed: $e');
    }
  }

  /// Registers an account not in use, with a client of its own.
  static Future<void> _registerWith(Account account, String token, {bool force = false}) async {
    final api = ZulipApi(realmUrl: Uri.parse(account.realmUrl), email: account.email, apiKey: account.apiKey);
    try {
      await _guarded(account: account, () => _register(account, api, token, force: force));
    } finally {
      api.close();
    }
  }

  static Future<void> _guarded(Future<void> Function() register, {required Account account}) async {
    try {
      await register();
    } on Object catch (e) {
      debugPrint('push: registering ${Uri.parse(account.realmUrl).host} failed: $e');
    }
  }

  /// With [devices], the server's record of this account's devices; without,
  /// we go by what it last took from us.
  static Future<void> _register(Account account, ZulipApi api, String token,
      {Map<String, dynamic>? devices, bool force = false, bool retried = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    // This install's device record on the server.
    var deviceId = await PushStorage.readDeviceId(account);
    var fresh = false;
    if (deviceId == null || (devices != null && !force && !devices.containsKey('$deviceId'))) {
      final json = await api.post('register_client_device', const {});
      deviceId = json['device_id'] as int;
      await PushStorage.writeDeviceId(account, deviceId);
      fresh = true;
    }
    final server = fresh ? null : devices?['$deviceId'] as Map<String, dynamic>?;
    final sent = fresh ? null : await PushStorage.readSent(account);

    // Keys: make a new one if the newest is old; retire keys the server has
    // stopped using.
    var keys = await PushStorage.readKeys(account);
    keys.sort((a, b) => a.created.compareTo(b.created));
    if (keys.isEmpty || now - keys.last.created >= keyRotation.inSeconds) {
      keys.add(PushKey(id: PushCrypto.newPushKeyId(), key: PushCrypto.newPushKey(), created: now));
    }
    final acked = devices != null ? (server?['push_key_id'] as int?) : sent?.keyId;
    final ackedKey = keys.where((k) => k.id == acked).firstOrNull;
    keys = [
      for (final k in keys)
        if (ackedKey != null && k.created < ackedKey.created && k.superseded == null)
          k.supersede(now)
        else
          k,
    ]..removeWhere((k) => k.superseded != null && now - k.superseded! >= keyRetention.inSeconds);
    await PushStorage.writeKeys(account, keys);
    final latest = keys.last;

    final tokenId = PushCrypto.tokenId(token);
    final bool sendKey;
    final bool sendToken;
    if (devices != null && !fresh) {
      sendKey = force || server?['push_key_id'] != latest.id;
      final lastUpdated = server?['push_token_last_updated_timestamp'] as int?;
      sendToken = force ||
          server == null ||
          server['push_registration_error_code'] != null ||
          (server['pending_push_token_id'] ?? server['push_token_id']) != tokenId ||
          lastUpdated == null ||
          now - lastUpdated >= tokenRefresh.inSeconds;
    } else {
      sendKey = force || sent?.keyId != latest.id;
      sendToken = force || sent == null || sent.tokenId != tokenId || now - sent.at >= tokenRefresh.inSeconds;
    }
    if (!sendKey && !sendToken) return;

    final registration = jsonEncode({
      'token_kind': 'fcm',
      'token': token,
      'timestamp': now,
    });
    try {
      await api.post('mobile_push/register', {
        'device_id': deviceId,
        // The server takes the token alone only once it has a key, and the
        // key alone only once it has a token; sending both always works.
        'push_key_id': latest.id,
        'push_key': base64Encode(latest.key),
        'token_kind': 'fcm',
        'token_id': tokenId,
        'bouncer_public_key': base64Encode(PushCrypto.bouncerPublicKey),
        'encrypted_push_registration': PushCrypto.sealToBouncer(registration),
      });
    } on ZulipApiException catch (e) {
      // Without the server's device list, the device may be one it has
      // since forgotten: start again with a new one, once.
      if (devices != null || fresh || retried || e.httpStatus != 400) rethrow;
      await PushStorage.clear(account);
      return _register(account, api, token, force: true, retried: true);
    }
    await PushStorage.writeSent(account, tokenId: tokenId, keyId: latest.id, at: now);
    debugPrint('push: registered ${Uri.parse(account.realmUrl).host} device $deviceId (key ${latest.id})');
  }

  /// On logout of [account]: tells its server to forget this device, and
  /// drops its keys.  With no account left, the Firebase token goes too,
  /// so the next login gets a fresh one.
  static Future<void> forget(Account account, ZulipApi? api, {required bool last}) async {
    if (!_supported) return;
    try {
      final deviceId = await PushStorage.readDeviceId(account);
      if (api != null && deviceId != null) {
        await api.post('remove_client_device', {'device_id': deviceId})
            .timeout(const Duration(seconds: 5));
      }
    } on Object catch (e) {
      debugPrint('push: removing the device failed: $e');
    }
    await PushStorage.clear(account);
    if (!last) return;
    try {
      await _tokenRefresh?.cancel();
      _tokenRefresh = null;
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken().timeout(const Duration(seconds: 5));
    } on Object {
      // A new token comes anyway when one is next asked for.
    }
  }
}
