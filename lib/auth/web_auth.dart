import 'dart:math';

/// Zulip's mobile web-login flow: the app opens the server's login page
/// with a one-time pad, and the server sends the API key back, XORed with
/// that pad, to `zulip://login?...`.
class WebAuthPayload {
  const WebAuthPayload({
    required this.realm,
    required this.email,
    required this.userId,
    required this.apiKey,
  });

  final Uri realm;
  final String email;
  final int userId;
  final String apiKey;

  /// Parses the redirect [url] and decodes the API key with [otp].
  factory WebAuthPayload.parse(Uri url, {required String scheme, required String otp}) {
    final q = url.queryParameters;
    final realm = Uri.tryParse(q['realm'] ?? '');
    final email = q['email'];
    final userId = int.tryParse(q['user_id'] ?? '');
    final encrypted = q['otp_encrypted_api_key'] ?? '';
    if (url.scheme != scheme.toLowerCase() ||
        url.host != 'login' ||
        realm == null ||
        email == null ||
        userId == null ||
        !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(encrypted)) {
      throw const FormatException('Bad login redirect');
    }
    final pad = _hexDecode(otp);
    final key = _hexDecode(encrypted);
    return WebAuthPayload(
      realm: realm,
      email: email,
      userId: userId,
      apiKey: String.fromCharCodes([for (var i = 0; i < key.length; i++) key[i] ^ pad[i]]),
    );
  }
}

/// A new 32-byte one-time pad, as 64 hex digits.
String generateOtp() {
  final random = Random.secure();
  return [for (var i = 0; i < 32; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')]
      .join();
}

List<int> _hexDecode(String hex) =>
    [for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)];
