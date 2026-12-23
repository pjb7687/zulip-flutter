import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zulip/notifications/push_crypto.dart';
import 'package:pinenacl/x25519.dart' show PrivateKey, SealedBox;

/// Vectors made with Go's golang.org/x/crypto/nacl, which the bouncer uses
/// and which matches libsodium/PyNaCl (the Zulip server).
void main() {
  // Test key pair: private key bytes 1..32.
  final privateKey = Uint8List.fromList([for (var i = 1; i <= 32; i++) i]);
  const publicKey = 'B6N8vBQgk8i3VdwbEOhstCY3StFqqFPtC9/AsrhtHHw=';

  test('token ID is the bouncer\'s', () {
    // Zulip's token ID (SHA-256, first 8 bytes).
    expect(PushCrypto.tokenId('t'), '47mKTaMaEn0=');
  });

  // A box sealed here also opened with Go's box.OpenAnonymous (checked by
  // hand, 2026-12-19); this keeps the format from drifting.
  test('sealed box opens with the private key', () {
    final sealed = PushCrypto.seal(base64Decode(publicKey), '{"token":"abc"}');
    final opened = SealedBox(PrivateKey(privateKey)).decrypt(base64Decode(sealed));
    expect(utf8.decode(opened), '{"token":"abc"}');
  });

  test('decrypts a secretbox notification', () {
    final key = Uint8List.fromList([0x31, for (var i = 0; i < 32; i++) 100 + i]);
    const data =
        'GC5Gsp6KgOXjPdBK5OnPZ06iOHj7gXwxQoKlvX/hMzmuhN8eG6oYlMI+ecVTotju4NlxCIPQ9gPOO011ay2VDW1KCQ==';
    expect(PushCrypto.decryptNotification(key, data), {'type': 'test', 'user_id': 7});
  });

  test('push keys are tagged secretbox keys', () {
    final key = PushCrypto.newPushKey();
    expect(key.length, 33);
    expect(key[0], 0x31);
    expect(() => PushCrypto.decryptNotification(Uint8List(33), ''), throwsArgumentError);
  });
}
