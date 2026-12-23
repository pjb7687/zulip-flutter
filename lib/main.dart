import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'config/notification_sound.dart';
import 'desktop/desktop_window.dart';
import 'licenses/extra_licenses.dart';
import 'notifications/desktop_notifications.dart';
import 'notifications/notifications.dart';
import 'ui/theme.dart' show emojiFontFamily;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) {
    // A widget that fails to build takes no room, where Flutter's own gray
    // box would be as tall as a screen and hide a list's other items.
    ErrorWidget.builder = (details) => const SizedBox.shrink();
    // And the error goes to the device log in full (adb logcat).
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      debugPrint('${details.exception}\n${details.stack}');
    };
  }
  registerExtraLicenses();
  await _loadLinuxEmoji();
  await initializeDateFormatting();
  await Notifications.init();
  await AppNotificationSound.instance.load();
  await DesktopNotifications.init();
  await DesktopWindow.instance.load();
  // Draw behind the status and navigation bars; the theme makes them transparent.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const ZulipApp());
}

/// On Linux, the color emoji font the app brings (data/fonts, beside the
/// executable), since many systems have none: their emoji come out black
/// and white, or some of them from DejaVu Sans.
Future<void> _loadLinuxEmoji() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) return;
  final file = File('${File(Platform.resolvedExecutable).parent.path}/data/fonts/NotoColorEmoji.ttf');
  try {
    final bytes = await file.readAsBytes();
    await (FontLoader(emojiFontFamily)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  } on Object catch (e) {
    debugPrint('emoji font: $e');
  }
}
