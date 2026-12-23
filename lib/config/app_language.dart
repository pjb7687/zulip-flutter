import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// The app's language, picked in the More tab: Korean, English, or (null)
/// the phone's.  Kept on the device, apart from any account.
class AppLanguage extends ChangeNotifier {
  AppLanguage._();

  static final instance = AppLanguage._();

  Locale? get locale => _locale;
  Locale? _locale;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/language.txt');

  Future<void> load() async {
    try {
      final code = (await (await _file()).readAsString()).trim();
      _locale = code.isEmpty ? null : Locale(code);
    } on Object {
      _locale = null;
    }
    notifyListeners();
  }

  Future<void> set(Locale? locale) async {
    _locale = locale;
    notifyListeners();
    try {
      await (await _file()).writeAsString(locale?.languageCode ?? '');
    } on Object {
      // It still applies until the app restarts.
    }
  }
}
