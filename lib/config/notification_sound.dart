import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../desktop/desktop_window.dart';

/// The app's own notification sounds (tool/sounds/make_sounds.py and
/// install_sounds.sh): on Android `res/raw/<resource>.ogg` (kept in
/// `res/raw/keep.xml`), on Windows and Linux the runner's
/// `resources/<resource>.wav` (named in `Runner.rc`), on macOS
/// `assets/sounds/<resource>.wav`.  The order is the picker's.
enum NotificationSound {
  bell('zulip_bell', '벨', 'Bell'),
  softBell('zulip_soft_bell', '부드러운 벨', 'Soft bell'),
  lowBell('zulip_low_bell', '낮은 벨', 'Low bell'),
  chime('zulip_chime', '차임', 'Chime'),
  piano('zulip_piano', '피아노', 'Piano'),
  kalimba('zulip_kalimba', '칼림바', 'Kalimba'),
  marimba('zulip_marimba', '마림바', 'Marimba'),
  vibraphone('zulip_vibraphone', '비브라폰', 'Vibraphone'),
  harp('zulip_harp', '하프', 'Harp'),
  guitar('zulip_guitar', '기타', 'Guitar'),
  flute('zulip_flute', '플루트', 'Flute'),
  chord('zulip_chord', '화음', 'Chord'),
  bowl('zulip_bowl', '싱잉볼', 'Singing bowl'),
  steelDrum('zulip_steel_drum', '스틸 드럼', 'Steel drum'),
  woodblock('zulip_woodblock', '우드블록', 'Wood block'),
  knock('zulip_knock', '노크', 'Knock'),
  drop('zulip_drop', '물방울', 'Water drop'),
  pop('zulip_pop', '팝', 'Pop'),
  tap('zulip_tap', '톡', 'Tap'),
  bright('zulip_bright', '맑은 소리', 'Bright'),
  none(null, '없음', 'None');

  const NotificationSound(this.resource, this.ko, this.en);

  /// The sound's file name without its extension; none for silence.
  final String? resource;
  final String ko;
  final String en;
}

/// The sound of this device's notifications, picked in the notification
/// settings.  Kept on the device, apart from any account.
class AppNotificationSound extends ChangeNotifier {
  AppNotificationSound._();

  static final instance = AppNotificationSound._();

  NotificationSound get sound => _sound;
  NotificationSound _sound = NotificationSound.bell;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/notification_sound.txt');

  /// Also in the isolate that shows a phone's notifications in the
  /// background, which reads it again for each.
  Future<void> load() async {
    try {
      final name = (await (await _file()).readAsString()).trim();
      _sound = NotificationSound.values.firstWhere((s) => s.name == name, orElse: () => NotificationSound.bell);
    } on Object {
      // The bell, then.
    }
    notifyListeners();
  }

  Future<void> set(NotificationSound sound) async {
    _sound = sound;
    notifyListeners();
    try {
      await (await _file()).writeAsString(sound.name);
    } on Object {
      // It still applies until the app restarts.
    }
  }
}

/// Plays [sound] once, as its notification would, for the picker: on a
/// phone through Android's notification sounds (MainActivity), on a
/// computer through the runner.  None stops one still playing on a phone.
Future<void> previewNotificationSound(NotificationSound sound) async {
  if (!kIsWeb && Platform.isAndroid) {
    try {
      await const MethodChannel('zulip/sound').invokeMethod<void>('play', sound.resource);
    } on Object {
      // No sound, then.
    }
    return;
  }
  await DesktopWindow.playSound(sound);
}
