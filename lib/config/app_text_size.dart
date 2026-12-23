import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// How large the app's text is, picked in the More tab, on top of the
/// phone's own font size.  Kept on the device, apart from any account.
class AppTextSize extends ChangeNotifier {
  AppTextSize._();

  static final instance = AppTextSize._();

  /// The sizes to pick from, as factors of the system's size: the
  /// smallest is the app's size before there was a choice.
  static const steps = [1.0, 1.1, 1.2, 1.3, 1.45];

  /// The size before one is picked.
  static const standard = 1.0;

  double get factor => _factor;
  double _factor = standard;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/text_size.txt');

  Future<void> load() async {
    try {
      final value = double.tryParse((await (await _file()).readAsString()).trim());
      if (value != null && steps.contains(value)) _factor = value;
    } on Object {
      // The default, then.
    }
    notifyListeners();
  }

  Future<void> set(double factor) async {
    _factor = factor;
    notifyListeners();
    try {
      await (await _file()).writeAsString('$factor');
    } on Object {
      // It still applies until the app restarts.
    }
  }

  /// The phone's text scaling, times ours.
  TextScaler apply(TextScaler system) =>
      _factor == 1.0 ? system : TextScaler.linear(system.scale(16) / 16 * _factor);
}
