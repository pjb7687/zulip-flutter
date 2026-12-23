import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:pinenacl/x25519.dart';

/// The cryptography of Zulip's end-to-end encrypted push notifications
/// (https://zulip.com/api/register-push-device), through Zulip's mobile
/// push notification service (the bouncer).
abstract final class PushCrypto {
  /// The public key of Zulip's bouncer, which apps seal their push tokens
  /// to, so that the Zulip server never sees them (as in zulip-flutter's
  /// lib/model/push_device.dart; generated 2026-02-24).
  static final bouncerPublicKey =
      base64Decode('mm4F/3WLqECY637NulC5j/ZeHkmpwmtlfIxwt8MfREM=');

  /// How Zulip names a push token without revealing it: the first 8 bytes
  /// of its SHA-256, in base64.
  static String tokenId(String token) =>
      base64Encode(sha256.convert(utf8.encode(token)).bytes.sublist(0, 8));

  /// A libsodium sealed box of [plaintext] for the bouncer, in base64.
  static String sealToBouncer(String plaintext) => seal(bouncerPublicKey, plaintext);

  /// A libsodium sealed box of [plaintext] for [publicKey], in base64.
  static String seal(List<int> publicKey, String plaintext) => base64Encode(
      SealedBox(PublicKey(Uint8List.fromList(publicKey)))
          .encrypt(Uint8List.fromList(utf8.encode(plaintext))));

  /// The tag byte of a push key: XSalsa20-Poly1305 (libsodium's secretbox).
  static const pushKeyTagSecretbox = 0x31;

  /// A new push key: the tag byte, then 32 random bytes.
  static Uint8List newPushKey() {
    final random = Random.secure();
    return Uint8List.fromList(
        [pushKeyTagSecretbox, for (var i = 0; i < 32; i++) random.nextInt(256)]);
  }

  /// A new push key ID: a random unsigned 32-bit number.
  static int newPushKeyId() => Random.secure().nextInt(1 << 32);

  /// Opens a notification the server encrypted with [pushKey]: base64 of
  /// the 24-byte nonce followed by the secretbox ciphertext.
  static Map<String, dynamic> decryptNotification(Uint8List pushKey, String encryptedData) {
    if (pushKey.length != 33 || pushKey[0] != pushKeyTagSecretbox) {
      throw ArgumentError('Bad push key');
    }
    final box = SecretBox(Uint8List.sublistView(pushKey, 1));
    final plain = box.decrypt(EncryptedMessage.fromList(base64Decode(encryptedData)));
    return jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
  }
}
