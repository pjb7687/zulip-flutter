import 'dart:io';

import 'package:cronet_http/cronet_http.dart';
import 'package:cupertino_http/cupertino_http.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../config/app_config.g.dart';

/// Zulip servers tell clients apart by this (`ZulipFlutter`, the Flutter app's).
final userAgent = 'ZulipFlutter/${appConfig.version}';

/// The one HTTP client the whole app shares: API calls, the event poll
/// and images all go through it.
///
/// It uses the platform's network stack, which speaks HTTP/2,
/// so every request to the server shares a single connection.
/// Some campus firewalls block hosts that open many connections at once,
/// which is what dart:io's HTTP/1.1 client does.
final http.Client sharedHttpClient = _createClient();

http.Client _createClient() {
  if (!kIsWeb && Platform.isAndroid) {
    try {
      return CronetClient.fromCronetEngine(
        CronetEngine.build(
          cacheMode: CacheMode.disabled,
          enableHttp2: true,
          enableQuic: true,
          enableBrotli: true,
          userAgent: userAgent,
        ),
        closeEngine: true,
      );
    } catch (e) {
      // No Cronet provider on this device (e.g. no Play Services).
      debugPrint('Cronet unavailable, falling back to dart:io: $e');
    }
  }
  if (!kIsWeb && (Platform.isIOS || Platform.isMacOS)) {
    final config = URLSessionConfiguration.ephemeralSessionConfiguration()
      ..httpMaximumConnectionsPerHost = 2
      ..httpAdditionalHeaders = {'User-Agent': userAgent};
    return CupertinoClient.fromSessionConfiguration(config);
  }
  return IOClient(HttpClient()
    ..userAgent = userAgent
    ..maxConnectionsPerHost = 2
    ..idleTimeout = const Duration(seconds: 90));
}
