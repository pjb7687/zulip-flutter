// Makes the project build one organization's app.
//
//   dart run tool/select_app.dart <key>
//
// reads apps/<key>/app.json (and apps/<key>/icon.png, if there is one) and
// writes the generated files listed in README.md.  Run it before building,
// and again after switching to another app.

import 'dart:convert';
import 'dart:io';

/// Lowercase letters and digits in dot-separated parts, each starting with a
/// letter: valid as an Android application ID, an iOS bundle ID and a URL
/// scheme all at once.
final _idPattern = RegExp(r'^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)+$');
final _colorPattern = RegExp(r'^#[0-9a-fA-F]{6}$');

Never fail(String message) {
  stderr.writeln('select_app: $message');
  exit(1);
}

String dartString(String s) => jsonEncode(s).replaceAll(r'$', r'\$');

String xmlText(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll("'", r"\'")
    .replaceAll('"', r'\"');

void write(String path, String content) {
  File(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  stdout.writeln('  wrote $path');
}

Future<void> main(List<String> args) async {
  if (args.length != 1) fail('usage: dart run tool/select_app.dart <key>');
  final key = args.single;
  final file = File('apps/$key/app.json');
  if (!file.existsSync()) fail('no ${file.path}; run this from the project root');

  final Map<String, dynamic> json;
  try {
    json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  } on Object catch (e) {
    fail('${file.path}: $e');
  }

  final id = json['id'];
  if (id is! String || !_idPattern.hasMatch(id)) {
    fail('"id" must look like kr.example.chat (lowercase letters, digits, dots)');
  }
  final launcherName = json['launcherName'];
  if (launcherName is! String || launcherName.isEmpty || launcherName.contains('//')) {
    fail('"launcherName" must be a non-empty string without "//"');
  }
  final names = json['names'];
  if (names is! Map || names['en'] is! String || names.values.any((v) => v is! String)) {
    fail('"names" must map language codes to strings, including "en"');
  }
  final server = json['server'];
  if (server is! String ||
      (server.isNotEmpty &&
          (!server.startsWith('https://') || server.endsWith('/') || Uri.tryParse(server) == null))) {
    fail('"server" must be like https://chat.example.com (no trailing slash), or empty');
  }
  final color = json['color'];
  if (color is! String || !_colorPattern.hasMatch(color)) fail('"color" must be like #1D5FA8');
  final generic = json['generic'] ?? false;
  if (generic is! bool) fail('"generic" must be true or false');
  if (generic && server.isNotEmpty) fail('a "generic" app has no "server"');
  // Zulip servers send the mobile login flow back to zulip://login (see
  // AppConfig.loginScheme).
  const loginScheme = 'zulip';

  stdout.writeln('Selecting $key ($id)');

  // Firebase, for push notifications: the Android client for this app ID in
  // the google-services.json from Firebase's console, if there is one.
  var firebase = 'null';
  final googleServices = File('apps/$key/google-services.json');
  if (googleServices.existsSync()) {
    try {
      final gs = jsonDecode(googleServices.readAsStringSync()) as Map<String, dynamic>;
      final project = gs['project_info'] as Map<String, dynamic>;
      final client = (gs['client'] as List).cast<Map<String, dynamic>>().firstWhere(
          (c) => (c['client_info'] as Map)['android_client_info']?['package_name'] == id,
          orElse: () => fail('${googleServices.path} has no Android app $id'));
      firebase = '''FirebaseConfig(
    apiKey: ${dartString((client['api_key'] as List).first['current_key'] as String)},
    appId: ${dartString((client['client_info'] as Map)['mobilesdk_app_id'] as String)},
    messagingSenderId: ${dartString(project['project_number'] as String)},
    projectId: ${dartString(project['project_id'] as String)},
  )''';
    } on Object catch (e) {
      fail('${googleServices.path}: $e');
    }
  } else {
    stdout.writeln('  no apps/$key/google-services.json; the app gets no push notifications');
  }

  // The organization's logo, if it has one: apps/<key>/logo/logo_<language>.png
  // with a logo_<language>_dark.png beside it, copied into assets/app/.
  final logoLanguages = <String>[];
  final appAssets = Directory('assets/app');
  for (final f in appAssets.listSync()) {
    if (f is File && f.path.endsWith('.png')) f.deleteSync();
  }
  final logoDir = Directory('apps/$key/logo');
  if (logoDir.existsSync()) {
    final pattern = RegExp(r'^logo_([a-z]{2})\.png$');
    for (final f in logoDir.listSync().whereType<File>()) {
      final language = pattern.firstMatch(f.uri.pathSegments.last)?.group(1);
      if (language == null) continue;
      final dark = File('apps/$key/logo/logo_${language}_dark.png');
      if (!dark.existsSync()) fail('${f.path} has no ${dark.path} beside it');
      f.copySync('assets/app/logo_$language.png');
      dark.copySync('assets/app/logo_${language}_dark.png');
      logoLanguages.add(language);
    }
    logoLanguages.sort();
    stdout.writeln('  copied logos for ${logoLanguages.join(', ')} into assets/app/');
  }

  // The organization's mascot, if it has one: apps/<key>/mascot/<pose>.png,
  // copied into assets/app/mascot_<pose>.png.  See Mascot in lib/ui/common.dart.
  const poses = {'hello', 'puzzled'};
  final mascot = <String>[];
  final mascotDir = Directory('apps/$key/mascot');
  if (mascotDir.existsSync()) {
    for (final f in mascotDir.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!name.endsWith('.png')) continue;
      final pose = name.substring(0, name.length - 4);
      if (!poses.contains(pose)) fail('${f.path}: the poses are ${poses.join(', ')}');
      f.copySync('assets/app/mascot_$pose.png');
      mascot.add(pose);
    }
    mascot.sort();
    stdout.writeln('  copied the mascot (${mascot.join(', ')}) into assets/app/');
  }

  // The launcher icon, also shown in the app (AppMark).
  final hasIcon = File('apps/$key/icon.png').existsSync();
  if (hasIcon) File('apps/$key/icon.png').copySync('assets/app/icon.png');

  // The version, for the app's About (pubspec.yaml's `version: 1.2.3+4`).
  final pubspecVersion =
      RegExp(r'^version:\s*([^+\s]+)\+(\d+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync());
  if (pubspecVersion == null) fail('pubspec.yaml has no version like 1.2.3+4');

  final nameEntries =
      names.entries.map((e) => '    ${dartString(e.key as String)}: ${dartString(e.value as String)},').join('\n');
  write('lib/config/app_config.g.dart', '''
// GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit.

import 'app_config.dart';

const appConfig = AppConfig(
  key: ${dartString(key)},
  id: ${dartString(id)},
  names: {
$nameEntries
  },
  server: ${dartString(server)},
  color: 0xFF${color.substring(1).toUpperCase()},
  firebase: $firebase,
  logoLanguages: [${logoLanguages.map(dartString).join(', ')}],
  mascot: [${mascot.map(dartString).join(', ')}],
  hasIcon: $hasIcon,
  generic: $generic,
  version: ${dartString(pubspecVersion.group(1)!)},
  build: ${pubspecVersion.group(2)},
);
''');

  write('android/app.properties', '''
# GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit.
appId=$id
loginScheme=$loginScheme
''');

  write('android/app/src/main/res/values/app_name.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<!-- GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit. -->
<resources>
    <string name="app_name">${xmlText(launcherName)}</string>
</resources>
''');

  write('ios/Flutter/App.xcconfig', '''
// GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit.
APP_BUNDLE_ID = $id
APP_DISPLAY_NAME = $launcherName
''');

  // Windows: the window's title and the executable's name and details.
  final exeName = launcherName.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (exeName.isEmpty) fail('"launcherName" needs a Latin letter or digit for the Windows executable');
  String cString(String s) => jsonEncode(s);
  write('windows/runner/app_name.h', '''
// GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit.
#pragma once
#define APP_NAME ${cString(launcherName)}
#define APP_NAME_W L${cString(launcherName)}
#define APP_ID "$id"
#define APP_ID_W L"$id"
#define APP_EXE "$exeName.exe"
''');
  final cmake = File('windows/CMakeLists.txt');
  cmake.writeAsStringSync(cmake
      .readAsStringSync()
      .replaceFirst(RegExp(r'set\(BINARY_NAME "[^"]*"\)'), 'set(BINARY_NAME "$exeName")'));
  stdout.writeln('  wrote windows/CMakeLists.txt (BINARY_NAME $exeName)');

  // macOS: the app's name (the bundle's, Zulip.app) and identifier.
  write('macos/Runner/Configs/AppInfo.xcconfig', '''
// GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit.
PRODUCT_NAME = $launcherName
PRODUCT_BUNDLE_IDENTIFIER = $id
PRODUCT_COPYRIGHT = Copyright © ${DateTime.now().year} Kandra Labs, Inc. and contributors
''');

  // Linux: the executable (zulip), the GTK application's ID (the
  // .desktop file's name and the links' scheme), and the window's title.
  final linuxName = launcherName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  if (linuxName.isEmpty) fail('"launcherName" needs a Latin letter or digit for the Linux executable');
  write('linux/runner/app_name.h', '''
// GENERATED by tool/select_app.dart from apps/$key/app.json.  Do not edit.
#pragma once
#define APP_NAME ${cString(launcherName)}
#define APP_ID "$id"
#define APP_LOGIN_SCHEME ${cString(loginScheme)}
#define APP_BINARY "$linuxName"
''');
  final linuxCmake = File('linux/CMakeLists.txt');
  linuxCmake.writeAsStringSync(linuxCmake
      .readAsStringSync()
      .replaceFirst(RegExp(r'set\(BINARY_NAME "[^"]*"\)'), 'set(BINARY_NAME "$linuxName")')
      .replaceFirst(RegExp(r'set\(APPLICATION_ID "[^"]*"\)'), 'set(APPLICATION_ID "$id")'));
  stdout.writeln('  wrote linux/CMakeLists.txt (BINARY_NAME $linuxName, APPLICATION_ID $id)');

  final icon = File('apps/$key/icon.png');
  if (!icon.existsSync()) {
    stdout.writeln('  no apps/$key/icon.png; keeping the current launcher icon');
    return;
  }
  // Android's adaptive icon, from two layers, if the app has them.
  final foreground = File('apps/$key/icon_foreground.png');
  final background = File('apps/$key/icon_background.png');
  final adaptive = foreground.existsSync() && background.existsSync()
      ? '''
  adaptive_icon_foreground: "apps/$key/icon_foreground.png"
  adaptive_icon_background: "apps/$key/icon_background.png"
'''
      : '';
  // Windows shows the icon as is, on any background: a transparent one, if
  // the app has it, else the launcher icon.
  final windowsIcon = File('apps/$key/icon_windows.png').existsSync()
      ? 'apps/$key/icon_windows.png'
      : 'apps/$key/icon.png';
  const iconConfig = '.dart_tool/select_app/launcher_icons.yaml';
  write(iconConfig, '''
flutter_launcher_icons:
  image_path: "apps/$key/icon.png"
  android: true
  ios: true
  remove_alpha_ios: true
  windows:
    generate: true
    image_path: "$windowsIcon"
    icon_size: 256
  macos:
    generate: true
    image_path: "apps/$key/icon.png"
$adaptive''');
  // Linux: the icons the packages put in the icon theme, under the app's ID
  // (apps/<key>/linux: <size>.png, transparent, and tray-<size>.png, the
  // tray's), else the launcher icon.
  final linuxIcons = Directory('linux/packaging/icons');
  if (linuxIcons.existsSync()) linuxIcons.deleteSync(recursive: true);
  linuxIcons.createSync(recursive: true);
  final linuxSource = Directory('apps/$key/linux');
  if (linuxSource.existsSync()) {
    for (final f in linuxSource.listSync().whereType<File>()) {
      f.copySync('${linuxIcons.path}/${f.uri.pathSegments.last}');
    }
  } else {
    File('apps/$key/icon.png').copySync('${linuxIcons.path}/512.png');
  }
  final result = await Process.run(
    Platform.resolvedExecutable,
    ['run', 'flutter_launcher_icons', '-f', iconConfig],
  );
  stdout.write(result.stdout);
  if (result.exitCode != 0) {
    stderr.write(result.stderr);
    fail('generating launcher icons failed');
  }
  // Windows: an .ico drawn for each size, if the app has one, in place of the
  // generated one, which only scales the icon down (blurred at 16 px).
  final windowsIco = File('apps/$key/icon_windows.ico');
  if (windowsIco.existsSync()) {
    windowsIco.copySync('windows/runner/resources/app_icon.ico');
    stdout.writeln('  copied apps/$key/icon_windows.ico to the Windows runner');
  }
}
